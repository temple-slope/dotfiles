#!/bin/bash
# 未 push のコミットを GitHub へ push する（launchd の com.kazumaterasaka.git-autopush が定期実行）。
# 対象: $GIT_AUTOPUSH_ROOT（既定 ~/Documents/Development）直下で、origin が GitHub、
#       いまのブランチが origin の同名ブランチを追跡していて、先行コミットがあるリポジトリ。
# 除外: リポジトリで `git config autopush.skip true` を設定する。
# 強制 push はしない（履歴が分岐していれば失敗してログに残るだけ）。

set -u

export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export GIT_TERMINAL_PROMPT=0

root="${GIT_AUTOPUSH_ROOT:-$HOME/Documents/Development}"

log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }

# SSH 鍵は 1Password が持っていて、裏で動かすと毎回承認を求められる。
# グローバル設定（https を ssh に書き換える insteadOf）を外し、gh のトークンで https から push する。
push() {
  GIT_CONFIG_GLOBAL=/dev/null git \
    -c credential.helper= \
    -c credential.helper='!gh auth git-credential' \
    -c url.https://github.com/.insteadOf=git@github.com: \
    push origin "$1" 2>&1
}

for dir in "$root"/*/; do
  repo="${dir%/}"
  [ -d "$repo/.git" ] || continue
  cd "$repo" || continue

  [ "$(git config --bool autopush.skip 2>/dev/null)" = "true" ] && continue

  url="$(GIT_CONFIG_GLOBAL=/dev/null git remote get-url origin 2>/dev/null)" || continue
  case "$url" in
    git@github.com:* | https://github.com/*) ;;
    *) continue ;;
  esac

  branch="$(git symbolic-ref -q --short HEAD)" || continue
  upstream="$(git rev-parse -q --abbrev-ref '@{u}' 2>/dev/null)" || continue
  [ "$upstream" = "origin/$branch" ] || continue

  ahead="$(git rev-list --count '@{u}..HEAD' 2>/dev/null)" || continue
  [ "$ahead" -gt 0 ] || continue

  if out="$(push "$branch")"; then
    log "pushed ${repo##*/} $branch ($ahead commits)"
  else
    log "FAILED ${repo##*/} $branch: $(printf '%s' "$out" | tr '\n' ' ')"
  fi
done
