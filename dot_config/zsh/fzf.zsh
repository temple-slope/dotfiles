#!/bin/zsh
# VSCode 風の fzf 検索ウィジェット（WezTerm が Cmd+P / F / O を Ctrl+Alt+P / F / O として送る）
#   Cmd+P: ファイル名検索 / Cmd+F: ファイル内検索 / Cmd+O: ディレクトリ移動
# 範囲の切り替えは fzf を --expect で一度終了させ、同じ検索語で起動し直して実現する
# （fzf の reload / preview は別プロセスで動き zsh 関数を呼べないため）

_FZF_SEARCH_HISTORY_DIR="$HOME/.local/state/fzf"
command mkdir -p -- "$_FZF_SEARCH_HISTORY_DIR"

# Shift+↑ / ↓（Karabiner が Ctrl+Shift+K / J から変換）で検索語の履歴、Ctrl+P / N は候補の移動のまま
_FZF_SEARCH_BIND='shift-up:prev-history,shift-down:next-history,ctrl-p:up,ctrl-n:down'
_FZF_SEARCH_HEADER_SCOPE=$'Tab: パスをコマンドラインに挿入\nCtrl+G: 検索範囲を切り替え\nCtrl+D: 別のディレクトリを検索範囲にする\nCtrl+Shift+K / J: 前 / 次の検索語'

# 初期の検索範囲: git リポジトリのルート（リポジトリ外は現在のディレクトリ）
_fzf_search_initial_scope() {
  local root
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  print -r -- "${root:-$PWD}"
}

# 次の検索範囲: リポジトリのルート → ~/Documents/Development → 現在のディレクトリ（重複は飛ばす）
_fzf_search_next_scope() {
  local cur=${1:A} root i
  local -aU scopes
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  [[ -n $root ]] && scopes+=("${root:A}")
  [[ -d $HOME/Documents/Development ]] && scopes+=("${HOME:A}/Documents/Development")
  scopes+=("${PWD:A}")
  i=${scopes[(Ie)$cur]}
  print -r -- "${scopes[i % $#scopes + 1]}"
}

# 優先ファイル（現在のディレクトリからの相対パス）。"g<TAB>パス" = git の変更、"n<TAB>パス" = nvim の最近のファイル
_fzf_search_priority() {
  local dir=${PWD:A} shada=$HOME/.local/state/nvim/shada/main.shada f n=0
  local -a files

  # git の変更ファイル（存在するものだけ、更新が新しい順）
  if git rev-parse --is-inside-work-tree &>/dev/null; then
    for f in ${(f)"$({ git diff --name-only --relative HEAD; git ls-files --others --exclude-standard; } 2>/dev/null)"}; do
      [[ -f $f ]] && files+=("$f")
    done
    (( $#files )) && command stat -f $'%m\t%N' -- $files | command sort -rn | command sed $'s/^[0-9]*\t/g\t/'
  fi

  # nvim の最近のファイル（範囲内・存在するもの・最大 30 件）。shada は読むだけで書き戻さない
  if [[ -r $shada ]] && (( $+commands[nvim] )); then
    for f in ${(f)"$(nvim -u NONE -i "$shada" --headless \
      -c 'lua io.stdout:write(table.concat(vim.v.oldfiles, "\n") .. "\n")' -c 'set shada=' -c 'qa' 2>/dev/null)"}; do
      f="${f:h:A}/${f:t}"
      [[ $f == $dir/* && -f $f ]] || continue
      print -r -- "n"$'\t'"${f#$dir/}"
      (( ++n >= 30 )) && break
    done
  fi
}

# Cmd+P の候補: 優先ファイル（git: 黄色 / nvim: 水色）→ その他。後から来る同じパスは捨てる
_fzf_search_file_list() {
  {
    _fzf_search_priority
    fd --type f --hidden --exclude .git --strip-cwd-prefix | command sed $'s/^/f\t/'
  } 2>/dev/null | command awk -F'\t' '
    { p = substr($0, 3) }
    !seen[p]++ {
      if ($1 == "g") printf "\033[33m%s\033[0m\n", p
      else if ($1 == "n") printf "\033[36m%s\033[0m\n", p
      else print p
    }'
}

# autojump の「よく行く場所」（点数の高い順、存在するものだけ、$HOME は ~ に縮める）
_fzf_search_jump_list() {
  local db=$HOME/Library/autojump/autojump.txt score d
  [[ -r $db ]] || return 0
  command sort -t $'\t' -k1,1 -rn -- "$db" | while IFS=$'\t' read -r score d; do
    [[ -d $d ]] || continue
    [[ $d == $HOME || $d == $HOME/* ]] && d="~${d#$HOME}"
    print -r -- "$d"
  done
}

# ディレクトリ候補のプレビュー（~ 始まりを展開して ls）
_FZF_SEARCH_DIR_PREVIEW='d={}; case "$d" in "~"*) d="$HOME${d#?}" ;; esac; ls -A -- "$d"'

# ~ 始まりの表示用パスを絶対パスに戻す
_fzf_search_expand() {
  if [[ $1 == '~' || $1 == '~/'* ]]; then
    print -r -- "$HOME${1#\~}"
  else
    print -r -- "$1"
  fi
}

# Ctrl+D: よく行く場所から検索範囲を選ぶ（キャンセルなら何も出力しない）
_fzf_search_pick_scope() {
  local sel
  sel=$(_fzf_search_jump_list | fzf --height=80% --tiebreak=index \
    --header='Enter: 選んだディレクトリを検索範囲にする' --preview="$_FZF_SEARCH_DIR_PREVIEW") || return 0
  [[ -n $sel ]] && _fzf_search_expand "$sel"
}

# 絶対パスを、現在のディレクトリ配下なら相対パスにしてクォートする
_fzf_search_quote() {
  local p=$1 base
  for base in "$PWD" "${PWD:A}"; do
    if [[ $p == $base/* ]]; then
      p=${p#$base/}
      break
    fi
  done
  print -r -- "${(q)p}"
}

# コマンドを実行する（入力途中の内容は push-line で退避して次のプロンプトに戻す）
_fzf_search_accept() {
  [[ -n $BUFFER ]] && zle push-line
  BUFFER=$1
  zle accept-line
}

# Cmd+P: ファイル名検索
fzf-search-files-widget() {
  local dir query out key sel picked ret
  local -a lines
  dir=$(_fzf_search_initial_scope)
  while true; do
    out=$(cd -q -- "$dir" && _fzf_search_file_list | fzf --ansi --scheme=path --height=80% \
      --print-query --expect=tab,ctrl-g,ctrl-d --query="$query" \
      --history="$_FZF_SEARCH_HISTORY_DIR/files" --bind="$_FZF_SEARCH_BIND" \
      --header="範囲: ${dir/#$HOME/~}"$'\nEnter: nvim で開く\n'"$_FZF_SEARCH_HEADER_SCOPE" \
      --preview='bat --color=always --style=numbers --line-range=:300 -- {}')
    ret=$?
    (( ret > 1 )) && break
    lines=("${(@f)out}")
    query=${lines[1]} key=${lines[2]} sel=${lines[3]}
    case $key in
      ctrl-g) dir=$(_fzf_search_next_scope "$dir") ;;
      ctrl-d) picked=$(_fzf_search_pick_scope); [[ -n $picked ]] && dir=$picked ;;
      tab)
        [[ -n $sel ]] && LBUFFER+="$(_fzf_search_quote "${dir:A}/$sel") "
        break ;;
      *)
        if [[ -n $sel ]]; then
          _fzf_search_accept "nvim -- $(_fzf_search_quote "${dir:A}/$sel")"
          ret=$?
          zle reset-prompt
          return $ret
        fi
        break ;;
    esac
  done
  zle reset-prompt
}

# Cmd+F: ファイル内検索。「検索語 @ 絞り込み」で左を rg の正規表現、右を fzf の書式としてファイルを絞る
# reload は sh 互換。優先ファイルを先に検索し、続けて全体を検索して重複行を捨てる
_FZF_SEARCH_GREP_RELOAD='q={q}
case "$q" in *" @ "*) pat=${q%% @ *} filt=${q#* @ } ;; *) pat=$q filt= ;; esac
[ -n "$pat" ] || exit 0
{
  printf "%s\n" "$FZF_SEARCH_PRIORITY" | awk length |
    { if [ -n "$filt" ]; then fzf --scheme=path --filter="$filt"; else cat; fi; } |
    tr "\n" "\0" |
    xargs -0 rg --column --line-number --no-heading --with-filename --color=always --smart-case --hidden --glob "!.git" -e "$pat" --
  fd --type f --hidden --exclude .git --strip-cwd-prefix --print0 |
    { if [ -n "$filt" ]; then fzf --read0 --print0 --scheme=path --filter="$filt"; else cat; fi; } |
    xargs -0 rg --column --line-number --no-heading --with-filename --color=always --smart-case --hidden --glob "!.git" -e "$pat" --
} 2>/dev/null | awk "!seen[\$0]++"'

fzf-search-grep-widget() {
  local dir query out key sel file line prio picked ret
  local -a lines
  dir=$(_fzf_search_initial_scope)
  while true; do
    prio=$(cd -q -- "$dir" && _fzf_search_priority | command cut -f2-)
    out=$(cd -q -- "$dir" && : | FZF_SEARCH_PRIORITY=$prio fzf --disabled --ansi --delimiter=: --height=80% \
      --print-query --expect=tab,ctrl-g,ctrl-d --query="$query" \
      --history="$_FZF_SEARCH_HISTORY_DIR/grep" --bind="$_FZF_SEARCH_BIND" \
      --bind="start:reload:$_FZF_SEARCH_GREP_RELOAD" --bind="change:reload:$_FZF_SEARCH_GREP_RELOAD" \
      --header="範囲: ${dir/#$HOME/~}"$'\n検索語 @ ファイル名: 対象ファイルを絞る\nEnter: nvim で該当行を開く\n'"$_FZF_SEARCH_HEADER_SCOPE" \
      --preview='bat --color=always --style=numbers --highlight-line {2} -- {1}' --preview-window='+{2}/2')
    ret=$?
    (( ret > 1 )) && break
    lines=("${(@f)out}")
    query=${lines[1]} key=${lines[2]} sel=${lines[3]}
    file=${sel%%:*}
    line=${${sel#*:}%%:*}
    case $key in
      ctrl-g) dir=$(_fzf_search_next_scope "$dir") ;;
      ctrl-d) picked=$(_fzf_search_pick_scope); [[ -n $picked ]] && dir=$picked ;;
      tab)
        [[ -n $sel ]] && LBUFFER+="$(_fzf_search_quote "${dir:A}/$file") "
        break ;;
      *)
        if [[ -n $sel ]]; then
          _fzf_search_accept "nvim +$line -- $(_fzf_search_quote "${dir:A}/$file")"
          ret=$?
          zle reset-prompt
          return $ret
        fi
        break ;;
    esac
  done
  zle reset-prompt
}

# Cmd+O: ディレクトリ移動。Ctrl+G で「よく行く場所」と「現在のディレクトリ配下」を切り替える
fzf-search-dirs-widget() {
  local mode=jump query out key sel dir ret
  local -a lines opts
  while true; do
    if [[ $mode == jump ]]; then
      opts=(--tiebreak=index --header=$'範囲: よく行く場所（autojump）')
    else
      opts=(--scheme=path --header="範囲: ${PWD/#$HOME/~} 配下")
    fi
    opts[-1]+=$'\nEnter: そのディレクトリへ cd\nTab: パスをコマンドラインに挿入\nCtrl+G: よく行く場所 / 現在のディレクトリ配下を切り替え\nCtrl+Shift+K / J: 前 / 次の検索語'
    if [[ $mode == jump ]]; then
      out=$(_fzf_search_jump_list | fzf $opts --height=80% \
        --print-query --expect=tab,ctrl-g --query="$query" \
        --history="$_FZF_SEARCH_HISTORY_DIR/dirs" --bind="$_FZF_SEARCH_BIND" --preview="$_FZF_SEARCH_DIR_PREVIEW")
    else
      out=$(fd --type d --hidden --exclude .git --strip-cwd-prefix 2>/dev/null | fzf $opts --height=80% \
        --print-query --expect=tab,ctrl-g --query="$query" \
        --history="$_FZF_SEARCH_HISTORY_DIR/dirs" --bind="$_FZF_SEARCH_BIND" --preview="$_FZF_SEARCH_DIR_PREVIEW")
    fi
    ret=$?
    (( ret > 1 )) && break
    lines=("${(@f)out}")
    query=${lines[1]} key=${lines[2]} sel=${lines[3]}
    [[ $key == ctrl-g ]] && { [[ $mode == jump ]] && mode=sub || mode=jump; continue }
    [[ -n $sel ]] || break
    if [[ $mode == jump ]]; then
      dir=$(_fzf_search_expand "$sel")
    else
      dir=$PWD/${sel%/}
    fi
    if [[ $key == tab ]]; then
      LBUFFER+="$(_fzf_search_quote "$dir") "
      break
    fi
    _fzf_search_accept "cd -- $(_fzf_search_quote "$dir")"
    ret=$?
    zle reset-prompt
    return $ret
  done
  zle reset-prompt
}

zle -N fzf-search-files-widget
zle -N fzf-search-grep-widget
zle -N fzf-search-dirs-widget
bindkey '^[^P' fzf-search-files-widget
bindkey '^[^F' fzf-search-grep-widget
bindkey '^[^O' fzf-search-dirs-widget
