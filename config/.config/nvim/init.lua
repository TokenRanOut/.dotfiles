if vim.fn.has("nvim-0.12") == 0 then
  vim.notify("The reading editor requires Neovim 0.12 or newer.", vim.log.levels.WARN)
  return
end

require("editor").setup()
