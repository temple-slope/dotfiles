#!/usr/bin/env python3
"""PreToolUse(Bash) フック: 復元できない削除を実行前に検知して確認に回す。"""
import glob
import json
import os
import re
import shlex
import subprocess
import sys

TMP_ROOTS = ["/tmp", "/private/tmp", "/var/folders", "/private/var/folders"]
REGEN_NAMES = {
    "node_modules", "dist", "build", ".next", ".nuxt", ".turbo", ".cache",
    "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".venv",
    "venv", "target", "coverage", ".DS_Store",
}
RM_CMDS = {"rm", "unlink", "rmdir"}
FAST_RE = re.compile(r"\b(rm|find|git|unlink|rmdir)\b")
SPLIT_RE = re.compile(r"&&|\|\||;|\||\n")
ASSIGN_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")


def run_git(args, cwd):
    return subprocess.run(
        ["git"] + args, cwd=cwd, capture_output=True, text=True, timeout=3
    )


def under(path, root):
    return path == root or path.startswith(root.rstrip("/") + "/")


def recoverable(path):
    """パス1つが復元可能（または不要）なら True。"""
    real = os.path.realpath(path)
    if not os.environ.get("GUARD_DELETE_NO_TMP"):  # テスト用スイッチ
        roots = list(TMP_ROOTS)
        if os.environ.get("TMPDIR"):
            roots.append(os.path.realpath(os.environ["TMPDIR"]))
        roots += [os.path.realpath(r) for r in TMP_ROOTS]
        if any(under(real, r) for r in roots):
            return True
    is_dir = os.path.isdir(path) and not os.path.islink(path)
    if is_dir and not os.listdir(path):
        return True
    d = path if is_dir else os.path.dirname(os.path.abspath(path))
    top = run_git(["rev-parse", "--show-toplevel"], d)
    in_repo = top.returncode == 0
    # 再生成可能な名前はリポジトリ内の相対パスだけで見る（リポジトリの親が build/ 等でも素通りさせない）
    if in_repo:
        parts = os.path.relpath(real, os.path.realpath(top.stdout.strip())).split(os.sep)
    else:
        parts = [os.path.basename(os.path.abspath(path))]
    if any(p in REGEN_NAMES for p in parts):
        return True
    if not in_repo:
        return False
    st = run_git(["status", "--porcelain", "--ignored", "--", path], d)
    return st.returncode == 0 and not st.stdout.strip()


def resolve(p, base):
    p = os.path.expanduser(p)
    return p if os.path.isabs(p) else os.path.join(base, p)


def strip_prefix(tokens):
    i = 0
    while i < len(tokens):
        t = tokens[i]
        if t in ("sudo", "command", "rtk", "env") or ASSIGN_RE.match(t):
            i += 1
        elif t == "proxy" and i > 0 and tokens[i - 1] == "rtk":
            i += 1
        else:
            break
    return tokens[i:]


def check_paths(paths, reasons, label):
    bad = [p for p in paths if not recoverable(p)]
    if bad:
        reasons.append(f"{label}: 復元できない可能性がある削除対象 " + ", ".join(bad[:5]))


def analyze_rm(args, base, reasons):
    targets, rest = [], False
    for a in args:
        if not rest and a == "--":
            rest = True
        elif rest or not a.startswith("-"):
            targets.append(a)
    if any("$" in a or "`" in a for a in targets):
        reasons.append("変数展開を含むため削除対象を確認できない")
        return
    paths = []
    for a in targets:
        paths += glob.glob(resolve(a, base))
    check_paths(paths, reasons, "rm")


def analyze_find(args, base, reasons):
    exec_rm = any(
        a in ("-exec", "-execdir") and i + 1 < len(args)
        and os.path.basename(args[i + 1]) == "rm"
        for i, a in enumerate(args)
    )
    if "-delete" not in args and not exec_rm:
        return
    starts = []
    for a in args:
        if a.startswith("-"):
            break
        starts.append(a)
    paths = [resolve(s, base) for s in starts] or [base]
    check_paths([p for p in paths if os.path.lexists(p)], reasons, "find")


def analyze_git(args, base, reasons):
    i = 0
    while i < len(args) and args[i].startswith("-"):
        if args[i] == "-C" and i + 1 < len(args):
            base = resolve(args[i + 1], base)
            i += 2
        elif args[i] == "-c":
            i += 2
        else:
            i += 1
    if i >= len(args):
        return
    sub, rest = args[i], args[i + 1:]

    def shorts(a):
        return a.startswith("-") and not a.startswith("--")

    def dirty():
        st = run_git(["status", "--porcelain", "--untracked-files=no"], base)
        return st.returncode == 0 and st.stdout.strip()

    if sub == "clean":
        force = any(a == "--force" or (shorts(a) and "f" in a) for a in rest)
        dry = any(a == "--dry-run" or (shorts(a) and "n" in a) for a in rest)
        if force and not dry:
            out = run_git(["clean", "-n"] + rest, base)
            if out.returncode == 0 and out.stdout.strip():
                reasons.append("git clean: 未追跡ファイルが削除される " + out.stdout.strip().replace("\n", ", ")[:200])
    elif sub == "reset" and "--hard" in rest:
        if dirty():
            reasons.append("git reset --hard: 未コミットの変更が失われる")
    elif sub == "checkout" and ("--" in rest or "." in rest):
        if dirty():
            reasons.append("git checkout: 未コミットの変更が失われる")
    elif sub == "restore":
        if "--staged" in rest and "--worktree" not in rest and "-W" not in rest:
            return
        if dirty():
            reasons.append("git restore: 未コミットの変更が失われる")
    elif sub == "stash" and rest and rest[0] in ("drop", "clear"):
        reasons.append(f"git stash {rest[0]}: stash は復元できない")


def analyze(command, cwd):
    reasons = []
    base = cwd or os.getcwd()
    for seg in SPLIT_RE.split(command):
        seg = seg.strip().lstrip("( ").strip()
        if not seg:
            continue
        try:
            tokens = shlex.split(seg)
        except ValueError:
            if re.search(r"\brm\b", seg):
                reasons.append("解析不能な rm を含む")
            continue
        tokens = strip_prefix(tokens)
        if not tokens:
            continue
        cmd, args = os.path.basename(tokens[0]), tokens[1:]
        if cmd == "cd":
            if args and "$" not in args[0] and args[0] != "-":
                base = resolve(args[0], base)
            elif not args:
                base = os.path.expanduser("~")
        elif cmd in RM_CMDS:
            analyze_rm(args, base, reasons)
        elif cmd == "find":
            analyze_find(args, base, reasons)
        elif cmd == "git":
            analyze_git(args, base, reasons)
    return reasons


def main():
    try:
        data = json.load(sys.stdin)
        command = data["tool_input"]["command"]
        if not isinstance(command, str) or not FAST_RE.search(command):
            return
        reasons = analyze(command, data.get("cwd"))
        if reasons:
            print(json.dumps({"hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "ask",
                "permissionDecisionReason": "復元できない削除の可能性: " + " / ".join(reasons),
            }}, ensure_ascii=False))
    except Exception:
        pass  # fail-open


if __name__ == "__main__":
    main()
    sys.exit(0)
