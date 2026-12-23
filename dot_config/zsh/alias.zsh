#!/bin/zsh
alias ..="cd .."
alias ...="cd ../.."
alias ....="cd ../../.."

alias c="clear"
alias h="history"
alias mv="mv -i"
alias cp="cp -i"

alias v='nvim'
alias vi='nvim'
alias vim='nvim'
alias t="tmux"
alias hr="herdr"
alias hcd="herdr-cd"
# hrr <ssh先>: SSH 先の herdr に手元から入る（リモートにも herdr が必要）
alias hrr="herdr --remote"
alias :q="exit"

alias g="git"
alias lg="lazygit"
alias d="docker"
alias dc="docker compose"
alias lzd="lazydocker"
alias cz="chezmoi"
alias cz-sync='chezmoi re-add'
# claude: Claude in Chrome を常に有効にして起動する（claude-skip 系もこのエイリアス経由で --chrome が付く）
alias claude='claude --chrome'
alias claude-skip='claude --dangerously-skip-permissions'
alias codex-skip='codex --dangerously-bypass-approvals-and-sandbox'
alias claude-skip-discord='claude --dangerously-skip-permissions --channels plugin:discord@claude-plugins-official'
# brew-dump: 現在の環境を chezmoi 管理の Brewfile に直接ダンプ
alias brew-dump='brew bundle dump --file="$(chezmoi source-path)/Brewfile" --force'
# brew-install: chezmoi 管理の Brewfile からパッケージを一括インストール
alias brew-install='brew bundle install --file="$(chezmoi source-path)/Brewfile"'
# brew-sync: Brewfile から install 後に既存パッケージを upgrade
alias brew-sync='brew-install && brew upgrade'


alias ls='lsd'
alias ll='lsd -la'
alias lt='lsd --tree'

alias cat='bat'
alias grep='rg'
alias find='fd'
alias top='htop'

alias cddev='cd ~/Documents/Development'
# GOOGLE_DRIVE_ACCOUNT は local.zsh で定義する（メールアドレスを公開リポジトリに置かないため）
alias cd-drive='cd ~/Library/CloudStorage/GoogleDrive-"$GOOGLE_DRIVE_ACCOUNT"/マイドライブ'
alias cd-tax='cd ~/Library/CloudStorage/GoogleDrive-"$GOOGLE_DRIVE_ACCOUNT"/マイドライブ/税金関係'

# gws (Google Workspace CLI) のアカウント切替
# default `gws` は ~/.config/gws/ を使う (= 主アカウント)
# `~/.gws-profiles/<name>/` を作ると `gws-<name>` エイリアスが自動生成される
# プロファイル追加は functions.zsh の `gws-new <name>` を使う
if [[ -d "$HOME/.gws-profiles" ]]; then
  for _gws_profile_dir in "$HOME/.gws-profiles"/*/; do
    [[ -d "$_gws_profile_dir" ]] || continue
    _gws_profile_name="${${_gws_profile_dir%/}:t}"
    alias "gws-${_gws_profile_name}"="GOOGLE_WORKSPACE_CLI_CONFIG_DIR=$HOME/.gws-profiles/${_gws_profile_name} gws"
  done
  unset _gws_profile_dir _gws_profile_name
fi
