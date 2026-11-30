return {
  "MeanderingProgrammer/render-markdown.nvim",
  dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-mini/mini.icons" },
  ft = { "markdown" },
  opts = {
    -- Obsidian のライブプレビュー風: 全モードでレンダリングし、カーソル行だけ生の記法を見せる
    preset = "obsidian",
    heading = {
      width = "block",
      left_pad = 1,
      right_pad = 2,
      border = true,
    },
    code = {
      width = "block",
      left_pad = 2,
      right_pad = 2,
      border = "thick",
    },
    pipe_table = {
      preset = "round",
      cell = "padded",
    },
    -- latex パーサ/変換ツールは入れていないので無効化（checkhealth の警告対策）
    latex = { enabled = false },
  },
  keys = {
    -- 既定で ON。押すと生の Markdown 表示との切り替え
    { "<leader>mp", "<cmd>RenderMarkdown toggle<cr>", ft = "markdown", desc = "Toggle Render Markdown" },
  },
}
