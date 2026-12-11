-- CSV / TSV をスプレッドシート風に表示する（ファイル内容は変更しない仮想表示）
local function setup_buffer(buf)
  require("csvview").enable(buf)
  -- 長い行を折り返すと表が崩れるので、横スクロールで見る
  vim.api.nvim_buf_call(buf, function()
    vim.opt_local.wrap = false
    vim.opt_local.cursorline = true
  end)
end

return {
  "hat0uma/csvview.nvim",
  ft = { "csv", "tsv" },
  cmd = { "CsvViewEnable", "CsvViewDisable", "CsvViewToggle" },
  opts = {
    view = {
      display_mode = "border",
      header_lnum = 1,
      -- ヘッダー行と左端の列を固定（ウィンドウ枠の固定）
      sticky_header = { enabled = true },
      sticky_columns = { enabled = true, count = 1 },
    },
    keymaps = {
      textobject_field_inner = { "if", mode = { "o", "x" } },
      textobject_field_outer = { "af", mode = { "o", "x" } },
      -- Tab / S-Tab でセル移動、Enter / S-Enter で行移動
      jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
      jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
      jump_next_row = { "<Enter>", mode = { "n", "v" } },
      jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
    },
  },
  config = function(_, opts)
    require("csvview").setup(opts)
    vim.api.nvim_create_autocmd("FileType", {
      pattern = { "csv", "tsv" },
      callback = function(ev)
        setup_buffer(ev.buf)
      end,
    })
    -- ft による遅延ロードで、最初のバッファの FileType は autocmd 登録前に発火済み
    if vim.tbl_contains({ "csv", "tsv" }, vim.bo.filetype) then
      setup_buffer(vim.api.nvim_get_current_buf())
    end
  end,
}
