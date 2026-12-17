-- Run from the repository root:
-- nvim --headless -u NONE -i NONE -l script/tests/test_nvim_reading.lua
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root .. "/config/.config/nvim")
vim.opt.swapfile = false
vim.opt.undofile = false
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99

local native_search = vim.api.nvim_get_hl(0, { name = "CurSearch", link = false })
local native_listchars = vim.o.listchars
require("config.reading").setup()
require("config.lsp")

assert(vim.deep_equal(vim.api.nvim_get_hl(0, { name = "CurSearch", link = false }), native_search))
assert(#vim.api.nvim_get_autocmds({ group = "Reading", event = "ColorScheme" }) == 0)
assert(vim.wo.cursorline and not vim.wo.cursorcolumn)
assert(vim.wo.cursorlineopt == "screenline,number")
assert(vim.wo.list and vim.o.listchars == native_listchars)
assert(vim.opt.listchars:get().tab and vim.opt.listchars:get().trail and vim.opt.listchars:get().nbsp)
assert(not vim.opt.listchars:get().space and not vim.opt.listchars:get().eol)
assert(vim.o.hlsearch and vim.o.incsearch)
assert(vim.o.foldlevel == 99 and vim.o.foldlevelstart == 99)
assert(vim.wo.foldcolumn == "1")

for _, filetype in ipairs({ "markdown", "text", "rst", "asciidoc", "org", "gitcommit" }) do
  vim.cmd.enew()
  vim.bo.filetype = filetype
  assert(vim.wo.wrap and vim.wo.linebreak and vim.wo.breakindent, filetype)
end
for _, filetype in ipairs({ "java", "kotlin", "lua", "python", "javascript", "json" }) do
  vim.cmd.enew()
  vim.bo.filetype = filetype
  assert(not vim.wo.wrap, filetype)
end
vim.cmd.enew()
vim.bo.buftype = "nofile"
vim.wo.wrap = false
vim.bo.filetype = "markdown"
assert(not vim.wo.wrap, "Special buffers should retain their window options")
vim.cmd.enew()

local lines = { "local function read()", "\tlocal value = 1  ", "  return value", "end" }
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
vim.bo.filetype = "lua"
vim.wo.foldmethod = "manual"
vim.cmd("1,4fold")
vim.cmd("normal! zR")
assert(vim.fn.foldclosed(1) == -1, "Folds should open with zR")
vim.cmd("normal! zM")
local summary = vim.fn.foldtextresult(1)
assert(vim.wo.foldtext == "foldtext()")
assert(summary:find("4 lines", 1, true), summary)
assert(summary:find("local function read()", 1, true), summary)
assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), lines))
vim.cmd("normal! zR")

local namespace = vim.api.nvim_create_namespace("reading-test")
vim.diagnostic.set(namespace, 0, {
  { lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = "Fixture diagnostic" },
})
local diagnostics = vim.diagnostic.config()
assert(diagnostics.virtual_text == false and diagnostics.underline)
local signs = 0
for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
  assert(not mark[4].virt_text, "Inline diagnostics should be disabled")
  if mark[4].sign_text then signs = signs + 1 end
end
assert(signs > 0, "Diagnostic signs should remain visible")
vim.api.nvim_win_set_cursor(0, { 1, 0 })
local float_buf, float_win = vim.diagnostic.open_float({ scope = "line", focus = false })
assert(float_win and vim.api.nvim_win_is_valid(float_win))
assert(table.concat(vim.api.nvim_buf_get_lines(float_buf, 0, -1, false), "\n"):find("Fixture diagnostic", 1, true))
vim.api.nvim_win_close(float_win, true)

vim.fn.setreg("/", "read")
vim.v.hlsearch = 1
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "xt", false)
assert(vim.v.hlsearch == 0, "Escape should clear search highlighting")

for _, plugin in ipairs({
  "tokyonight.nvim", "catppuccin", "gruvbox.nvim", "kanagawa.nvim", "onedark.nvim",
  "rose-pine", "vscode.nvim", "darcula-dark.nvim", "islands-dark.nvim", "code-2026",
}) do
  vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/" .. plugin)
end
local themes = require("plugins.themes")[1].opts.themes
for _, theme in ipairs(themes) do
  local colorscheme = type(theme) == "string" and theme or theme.colorscheme
  if type(theme) == "table" and theme.before then assert(loadstring(theme.before))() end
  vim.cmd.colorscheme(colorscheme)
  assert(not vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = "CurSearch", link = false })), colorscheme)
end

local preview = require("config.picker-display").window_options().preview.winopts
assert(preview.number and not preview.relativenumber and preview.statuscolumn == "")
assert(preview.foldcolumn == "0" and not preview.list and not preview.wrap)
print("PASS: reading options, filetype wrapping, folds, quiet diagnostics, search, themes and preview options")
vim.cmd("quitall!")
