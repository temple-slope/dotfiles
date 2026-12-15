# RTK - Rust Token Killer

- Bash コマンドはフックが自動で `rtk <cmd>` に書き換え、出力を圧縮する（例: `git status` → `rtk git status`）。自分で `rtk` を前置する必要はない
- 圧縮で必要な情報が落ちている疑いがあるときは `rtk proxy <cmd>` で生の出力を取得する
