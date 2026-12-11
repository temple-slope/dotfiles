return {
  "folke/snacks.nvim",
  opts = {
    -- Markdown 内の画像・Mermaid（mmdc）・数式を表示する。変換に ImageMagick と mermaid-cli が必要
    image = { enabled = true },
    picker = {
      win = {
        input = {
          keys = {
            ["<C-j>"] = { "list_down", mode = { "i", "n" } },
            ["<C-k>"] = { "list_up", mode = { "i", "n" } },
            ["jj"] = { "close", mode = "i" },
          },
        },
      },
    },
  },
}
