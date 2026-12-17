-- Run after installing the configured parsers:
-- nvim --headless -u NONE -i NONE -l script/tests/test_nvim_reading_treesitter.lua
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root .. "/config/.config/nvim")
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/nvim-treesitter")
vim.opt.swapfile = false
vim.opt.undofile = false
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
require("config.reading").setup()

local treesitter = require("nvim-treesitter")
local install = treesitter.install
local requested
treesitter.install = function(languages) requested = languages end
require("plugins.treesitter")[1].config()
treesitter.install = install
for _, language in ipairs({ "kotlin", "markdown", "markdown_inline" }) do
  assert(vim.tbl_contains(requested, language), language)
  assert(vim.treesitter.language.add(language), language .. " parser is missing")
end

local samples = {
  {
    filetype = "lua",
    lines = { "local function read()", "  local value = 1", "  return value", "end" },
    capture = { 0, 0 },
  },
  {
    filetype = "java",
    lines = { "class Example {", "  public void read() {", "    work();", "  }", "}" },
    capture = { 0, 0 },
  },
  {
    filetype = "kotlin",
    lines = { "class Example {", "  fun read() {", "    work()", "  }", "}" },
    capture = { 0, 0 },
  },
  {
    filetype = "markdown",
    lines = { "# Reading", "", "A paragraph with **emphasis**.", "", "## Details", "", "More text." },
    capture = { 0, 2 },
  },
}
for _, sample in ipairs(samples) do
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, sample.lines)
  vim.bo.filetype = sample.filetype
  local language = vim.treesitter.language.get_lang(sample.filetype)
  local parser = vim.treesitter.get_parser(0, language)
  assert(parser and #parser:parse() > 0, sample.filetype)
  local captures = vim.treesitter.get_captures_at_pos(0, sample.capture[1], sample.capture[2])
  assert(#captures > 0, sample.filetype .. ": highlighting did not start")
  if vim.treesitter.query.get(language, "folds") then
    assert(vim.wo.foldmethod == "expr", sample.filetype)
    assert(vim.fn.foldlevel(1) > 0, sample.filetype .. ": no fold detected")
    assert(vim.fn.foldclosed(1) == -1, sample.filetype .. ": fold closed by default")
  end
  if sample.filetype == "java" or sample.filetype == "lua" then
    assert(vim.bo.indentexpr:find("nvim-treesitter", 1, true), sample.filetype)
  else
    assert(not vim.bo.indentexpr:find("nvim-treesitter", 1, true), sample.filetype)
  end
  assert(vim.wo.wrap == (sample.filetype == "markdown"), sample.filetype)
  vim.bo.modified = false
end

vim.cmd.enew()
vim.bo.filetype = "reading_test_unknown"
assert(not vim.wo.wrap)
assert(#vim.treesitter.get_captures_at_pos(0, 0, 0) == 0)
vim.cmd.enew()
vim.bo.buftype = "nofile"
vim.wo.foldmethod = "manual"
vim.bo.filetype = "lua"
assert(vim.wo.foldmethod == "manual", "Special buffers should retain fold options")
assert(#vim.treesitter.get_captures_at_pos(0, 0, 0) == 0)
print("PASS: cross-language highlighting, folding, wrapping, preserved indentation and parser fallback")
vim.cmd("quitall!")
