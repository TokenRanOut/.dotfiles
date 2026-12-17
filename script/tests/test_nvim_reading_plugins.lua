-- Run with: nvim --headless -u NONE -i NONE -l script/tests/test_nvim_reading_plugins.lua
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))))
local config = root .. "/config/.config/nvim"
vim.opt.rtp:append(config)
local plugin_root = vim.fn.stdpath("data") .. "/lazy"
local repos = { "nvim-treesitter", "indent-blankline.nvim", "nvim-treesitter-context" }

for _, repo in ipairs(repos) do
  local path = plugin_root .. "/" .. repo
  assert(vim.uv.fs_stat(path), "Missing plugin: " .. repo)
  vim.opt.rtp:prepend(path)
  if vim.uv.fs_stat(path .. "/after") then
    vim.opt.rtp:append(path .. "/after")
  end
end
vim.opt.rtp:prepend(vim.fn.stdpath("data") .. "/site")

local specs = {}
for _, spec in ipairs(dofile(config .. "/lua/plugins/ui.lua")) do
  specs[spec[1]] = spec
end
local indent_spec = assert(specs["lukas-reineke/indent-blankline.nvim"])
local context_spec = assert(specs["nvim-treesitter/nvim-treesitter-context"])
indent_spec.opts = indent_spec.opts()
context_spec.opts = context_spec.opts()
indent_spec.opts.enabled = true
context_spec.opts.enable = true

for _, path in ipairs(vim.api.nvim_get_runtime_file("plugin/*", true)) do
  for _, repo in ipairs(repos) do
    if vim.startswith(path, plugin_root .. "/" .. repo .. "/") then
      vim.cmd.source(path)
    end
  end
end

local ibl = require("ibl")
local context = require("treesitter-context")
ibl.setup(indent_spec.opts)

local function check(condition, message)
  assert(condition, message)
  print("PASS: " .. message)
end

local function settle()
  vim.cmd.redraw()
  vim.wait(400, function() return false end, 20)
  vim.cmd.redraw()
end

local function context_windows()
  local windows = {}
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    for mapping in vim.wo[win].winhighlight:gmatch("[^,]+") do
      if mapping:match(":TreesitterContext$") then
        windows[#windows + 1] = win
      end
    end
  end
  return windows
end

local function guides(buf)
  local marks = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
    for _, chunk in ipairs(mark[4].virt_text or {}) do
      if chunk[1]:find("│", 1, true) then
        marks[#marks + 1] = mark
        break
      end
    end
  end
  return marks
end

local function code_lines(language)
  local lines
  if language == "java" then
    lines = { "class Example {", "  void run() {", "    if (true) {", "      for (int i = 0; i < 100; i++) {" }
    for _ = 1, 80 do lines[#lines + 1] = "        System.out.println(i);" end
    vim.list_extend(lines, { "      }", "    }", "  }", "}" })
  else
    lines = { "local function outer()", "  if true then", "    for i = 1, 100 do", "      do" }
    for _ = 1, 80 do lines[#lines + 1] = "        print(i)" end
    vim.list_extend(lines, { "      end", "    end", "  end", "end" })
  end
  return lines
end

local main_win = vim.api.nvim_get_current_win()
vim.o.scrolloff = 0
vim.wo.foldenable = false
vim.wo.number = true

local function open_buffer(filetype, buftype, floating)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(buf, vim.fn.tempname() .. "." .. filetype)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, code_lines(filetype == "java" and "java" or "lua"))
  vim.bo[buf].buftype = buftype or ""
  vim.bo[buf].filetype = filetype
  vim.bo[buf].shiftwidth = 2
  vim.bo[buf].tabstop = 2
  if floating then
    vim.api.nvim_open_win(buf, true, { relative = "editor", row = 2, col = 2, width = 70, height = 12 })
  else
    vim.api.nvim_set_current_win(main_win)
    vim.api.nvim_set_current_buf(buf)
  end
  return buf
end

local function scroll_to_body()
  vim.api.nvim_win_set_cursor(0, { 45, 8 })
  vim.cmd("normal! zz")
  vim.api.nvim_exec_autocmds("CursorMoved", {})
  vim.api.nvim_exec_autocmds("WinScrolled", { pattern = tostring(vim.api.nvim_get_current_win()) })
end

for _, language in ipairs({ "lua", "java" }) do
  local buf = open_buffer(language)
  vim.bo[buf].modified = false
  local parser = vim.treesitter.get_parser(buf, language)
  local tree = parser:parse()[1]
  check(not tree:root():has_error(), language .. " parser accepts fixture")
  vim.treesitter.start(buf, language)
  scroll_to_body()
  context.setup(context_spec.opts)
  ibl.refresh(buf)
  settle()
  check(#guides(buf) > 0, language .. " renders real indent extmarks")
  check(vim.wait(3000, function() return #context_windows() > 0 end, 20),
    language .. " creates a real context window")
  for _, win in ipairs(context_windows()) do
    local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
    check(#lines > 0 and #lines <= 3, language .. " context buffer contains at most three lines")
    check(vim.api.nvim_win_get_height(win) <= 3, language .. " context window is at most three lines")
    check(table.concat(lines, "\n"):match("for") ~= nil,
      language .. " context contains the enclosing loop")
  end

  vim.cmd("IBLToggle")
  settle()
  check(#guides(buf) == 0, language .. " IBLToggle removes guides")
  vim.cmd("IBLToggle")
  ibl.refresh(buf)
  settle()
  check(#guides(buf) > 0, language .. " IBLToggle restores guides")

  vim.cmd("TSContext toggle")
  settle()
  check(not context.enabled() and #context_windows() == 0, language .. " TSContext toggle disables context")
  vim.cmd("TSContext toggle")
  scroll_to_body()
  settle()
  check(context.enabled(), language .. " TSContext toggle enables context")
  check(#context_windows() > 0, language .. " TSContext toggle restores the context window")
end

for _, filetype in ipairs({ "markdown", "text", "rst", "org", "norg", "asciidoc", "gitcommit" }) do
  local buf = open_buffer(filetype)
  scroll_to_body()
  ibl.refresh(buf)
  settle()
  check(#guides(buf) == 0, filetype .. " excludes indent guides")
  check(not context_spec.opts.on_attach(buf) and #context_windows() == 0, filetype .. " excludes context")
end

for _, buftype in ipairs({ "nofile", "nowrite", "acwrite", "help", "prompt", "quickfix" }) do
  local buf = open_buffer("lua", buftype)
  scroll_to_body()
  ibl.refresh(buf)
  settle()
  check(#guides(buf) == 0, buftype .. " excludes indent guides")
  check(not context_spec.opts.on_attach(buf) and #context_windows() == 0, buftype .. " excludes context")
end

local preview = open_buffer("lua", "nofile", true)
scroll_to_body()
ibl.refresh(preview)
settle()
check(#guides(preview) == 0, "floating nofile preview excludes indent guides")
check(not context_spec.opts.on_attach(preview) and #context_windows() == 0, "floating nofile preview excludes context")
vim.api.nvim_win_close(vim.api.nvim_get_current_win(), true)

local ts = require("nvim-treesitter")
ts.setup()
local parser_fixtures = {
  kotlin = 'class Example { fun run() { println("ready") } }',
  markdown = "# Heading\n\nSome **bold** text.\n",
  markdown_inline = "Some **bold** text.",
}
for _, language in ipairs({ "kotlin", "markdown", "markdown_inline" }) do
  for _, kind in ipairs({ "parsers", "queries" }) do
    check(vim.tbl_contains(ts.get_installed(kind), language), language .. " installed " .. kind)
  end
  check(vim.treesitter.language.add(language), language .. " parser loads")
  local tree = vim.treesitter.get_string_parser(parser_fixtures[language], language):parse()[1]
  check(not tree:root():has_error(), language .. " parser accepts fixture")
  check(vim.treesitter.query.get(language, "highlights") ~= nil, language .. " highlight query loads")
end

check(#vim.lsp.get_clients() == 0, "no language clients started")
print("Reading plugin integration tests passed")
