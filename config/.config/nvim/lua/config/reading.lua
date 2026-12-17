local M = {}

local function reading_highlights()
  vim.api.nvim_set_hl(0, "FoldColumn", { link = "LineNr" })

  local bottom = vim.api.nvim_get_hl(0, { name = "TreesitterContextBottom", link = false })
  local separator = vim.api.nvim_get_hl(0, { name = "WinSeparator", link = false })
  if not next(bottom) and separator.fg then
    vim.api.nvim_set_hl(0, "TreesitterContextBottom", { underline = true, sp = separator.fg })
  end
end

function M.setup()
  vim.opt.cursorline = true
  vim.opt.cursorlineopt = "screenline,number"
  vim.opt.wrap = false
  vim.opt.linebreak = true
  vim.opt.breakindent = true
  vim.opt.showbreak = "↳ "
  vim.opt.list = true
  vim.opt.foldcolumn = "1"

  local document_filetypes = { "markdown", "text", "rst", "asciidoc", "org", "norg", "gitcommit" }
  local group = vim.api.nvim_create_augroup("Reading", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = reading_highlights })
  reading_highlights()
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function(event)
      if vim.bo[event.buf].buftype ~= "" or vim.api.nvim_win_get_config(0).relative ~= "" then
        return
      end
      vim.wo.wrap = vim.tbl_contains(document_filetypes, event.match)
    end,
  })

  vim.keymap.set("n", "<Esc>", function()
    if vim.t.git_diff then
      vim.cmd("tabclose")
    else
      vim.cmd("nohlsearch")
    end
  end, { desc = "Close Git diff or clear search highlights" })
end

return M
