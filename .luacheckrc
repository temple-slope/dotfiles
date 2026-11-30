-- CI (.github/workflows/luacheck.yml) 用。chezmoi は "." 始まりのファイルを無視するため配布されない
read_globals = {
  "Snacks", -- snacks.nvim が定義するグローバル
}
