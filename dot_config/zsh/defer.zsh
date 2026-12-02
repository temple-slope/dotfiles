#!/bin/zsh
# fzf キーバインド (Ctrl+R: 履歴検索のみ。Ctrl+T / Alt+C は空コマンド指定で登録させない)
FZF_CTRL_T_COMMAND= FZF_ALT_C_COMMAND=
zsh-defer source /opt/homebrew/opt/fzf/shell/key-bindings.zsh
