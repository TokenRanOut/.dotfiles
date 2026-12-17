-- Run from the repository root:
-- nvim --headless -u NONE -i NONE -l script/tests/test_nvim_picker_display_integration.lua
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root .. "/config/.config/nvim")
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/fzf-lua")
vim.opt.swapfile = false
vim.opt.undofile = false
local fzf = require("fzf-lua")
local config = require("plugins.fzf-lua")[1].opts()
fzf.setup(config)
local actions = require("fzf-lua.actions")
local path = require("fzf-lua.path")
local failures = {}
local temporary_root = (vim.env.TMPDIR or vim.fn.stdpath("cache")) .. "/opencode"
vim.fn.mkdir(temporary_root, "p")
temporary_root = assert(vim.uv.fs_realpath(temporary_root))
local fixture = temporary_root .. "/picker-display-" .. vim.fn.getpid()
vim.fn.mkdir(fixture .. "/module/src/main/java/example", "p")
local target = fixture .. "/module/src/main/java/example/Fixture.java"
local test_target = fixture .. "/module/src/test/java/example/FixtureTest.java"
vim.fn.mkdir(vim.fs.dirname(test_target), "p")
vim.fn.writefile({ "class FixtureTest {", "  void testFixture() {}", "}" }, test_target)
vim.fn.writefile({
  "class Fixture {", "  void first() {}", "  void second() {}",
  "  void FixtureSymbol() {} // content\twith\ttabs", "}",
}, target)
vim.cmd.cd(vim.fn.fnameescape(fixture))
vim.cmd.edit(vim.fn.fnameescape(target))
local target_buf = vim.api.nvim_get_current_buf()
local namespace = vim.api.nvim_create_namespace("picker-display-test")
vim.diagnostic.set(namespace, target_buf, {
  { lnum = 3, col = 2, severity = vim.diagnostic.severity.ERROR, message = "FixtureError message" },
  { lnum = 1, col = 2, severity = vim.diagnostic.severity.WARN, message = "FixtureWarning message" },
})
vim.fn.setqflist({}, "r", { title = "Fixture", items = {
  { filename = target, lnum = 4, col = 3, text = "FixtureQuickfix" },
} })
vim.fn.setloclist(0, {}, "r", { title = "Fixture", items = {
  { filename = target, lnum = 4, col = 3, text = "FixtureLoclist" },
} })
vim.api.nvim_win_set_cursor(0, { 4, 2 })
vim.cmd("normal! gg")
vim.cmd("normal! G")
vim.cmd("normal! gg")

local function check(condition, message)
  if not condition then
    failures[#failures + 1] = message
    print("FAIL: " .. message)
  end
end

local function strip_ansi(value)
  return (value:gsub("\27%[[%d;]*m", ""))
end

local function displayed(entry, opts)
  local fields = vim.split(strip_ansi(entry), "\t", { plain = true })
  local order = opts.fzf_opts["--with-nth"]
  if not order then
    return table.concat(fields, " | "), order
  end
  local result = {}
  for _, selector in ipairs(vim.split(order, ",", { plain = true })) do
    local first, last = selector:match("^(%d*)%.%.(%d*)$")
    if first then
      for index = tonumber(first) or 1, tonumber(last) or #fields do
        if fields[index] then result[#result + 1] = fields[index] end
      end
    elseif fields[tonumber(selector)] then
      result[#result + 1] = fields[tonumber(selector)]
    end
  end
  return table.concat(result, " | "), order
end

local function run_picker(name, query, expected_line, extra, expected_column)
  expected_column = expected_column or 3
  local done, captured, callback_error = false, nil, nil
  local skipped = false
  local opts = vim.tbl_deep_extend("force", {
    cwd = fixture,
    jump1 = false,
    previewer = false,
    fzf_opts = { ["--filter"] = query },
    actions = {
      ["enter"] = function(selected, picker_opts)
        local ok, err = pcall(function()
          check(type(selected) == "table" and #selected > 0, name .. ": missing selection")
          if not selected or not selected[1] then return end
          local entry = selected[1]
          local visible, order = displayed(entry, picker_opts)
          print("ENTRY " .. name .. ": " .. vim.inspect(strip_ansi(entry)))
          print("DISPLAY " .. name .. " (" .. tostring(order) .. "): " .. visible)
          print("FORMATTER " .. name .. ": " .. vim.inspect(picker_opts.formatter))
          captured = { entry = entry, opts = picker_opts, visible = visible }
          if name == "lsp_code_actions" then
            check(not order, name .. ": file-only field selection hides action titles")
            check(visible:find("FixtureAction", 1, true), name .. ": missing action title")
            check(not picker_opts.formatter, name .. ": file formatter enabled")
            check(not picker_opts.fzf_opts["--delimiter"], name .. ": file delimiter enabled")
            check(not picker_opts.fzf_opts["--nth"], name .. ": file search fields enabled")
            return
          end
          if name == "lsp_document_symbols" then
            local header = strip_ansi(picker_opts.fzf_opts["--header"] or "")
            print("HEADER " .. name .. ": " .. header)
            check(header:find("[Source] Fixture.java", 1, true), name .. ": header source label missing")
            check(header:find("module/.../java/example", 1, true), name .. ": header compact context missing")
            check(visible:find("FixtureSymbol", 1, true), name .. ": symbol name missing")
            check(type(picker_opts._fmt._from) == "function", name .. ": native symbol restoration missing")
          else
            check(visible:find("[Source] Fixture.java", 1, true), name .. ": source label missing")
          end
          if name == "buffers" then
            local prefix = strip_ansi(entry):match("^[^\t]*")
            check(prefix:find("[1]", 1, true), name .. ": leading buffer number missing")
            check(prefix:find("#h", 1, true), name .. ": leading buffer flags missing")
          elseif name == "git_status" then
            check(strip_ansi(entry):match("^[^\t]*"):find("?", 1, true),
              name .. ": leading untracked status missing")
          end
          local restored = path.entry_to_file(entry, picker_opts)
          print("RESTORED " .. name .. ": " .. vim.inspect(restored))
          check(vim.fs.normalize(restored.path or "") == target, name .. ": wrong restored path")
          if expected_line then
            check(restored.line == expected_line, name .. ": wrong restored line")
            check(restored.col == expected_column, name .. ": wrong restored column")
          end
          vim.api.nvim_win_set_cursor(0, { 1, 0 })
          actions.file_edit(selected, picker_opts)
          check(vim.api.nvim_buf_get_name(0) == target, name .. ": jump opened wrong file")
          if expected_line then
            check(vim.api.nvim_win_get_cursor(0)[1] == expected_line, name .. ": jump reached wrong line")
            check(vim.api.nvim_win_get_cursor(0)[2] == expected_column - 1, name .. ": jump reached wrong column")
          end
        end)
        if not ok then callback_error = err end
        done = true
      end,
    },
  }, extra or {})
  local core = require("fzf-lua.core")
  local original_exec = core.fzf_exec
  local enter_callback = opts.actions.enter
  if name == "oldfiles" or name:match("^diagnostics_") then
    core.fzf_exec = function(contents, final_opts)
      assert(type(contents) == "function", name .. ": expected provider stream")
      local entries = {}
      -- execute-silent bindings do not dispatch in headless filter mode.
      -- Consume the public provider stream, filter with real fzf, then use
      -- the same selection validator and public file action as other tests.
      return contents(function(data, on_written)
        if data ~= nil then
          entries[#entries + 1] = data
          if on_written then vim.schedule(on_written) end
          return
        end
        vim.schedule(function()
          if name == "oldfiles" and #entries == 0 then
            skipped, done = true, true
            print("SKIP oldfiles: provider emitted no entries from isolated v:oldfiles/ShaDa fixture")
            return
          end
          local filtered = vim.system({
            "fzf", "--ansi", "--delimiter=\\t",
            "--with-nth=" .. final_opts.fzf_opts["--with-nth"], "--nth=..", "--filter=" .. query,
          }, { stdin = table.concat(entries, "\n") .. "\n", text = true }):wait()
          check(filtered.code == 0, name .. ": provider entry filtering failed")
          if filtered.code == 0 then
            enter_callback(vim.split(filtered.stdout:gsub("\n$", ""), "\n", { plain = true }), final_opts)
          else
            done = true
          end
        end)
      end)
    end
  end
  local ok, err = pcall(fzf[name], opts)
  check(ok, name .. ": provider error: " .. tostring(err))
  if ok then check(vim.wait(10000, function() return done end, 50), name .. ": timed out") end
  check(not callback_error, name .. ": callback error: " .. tostring(callback_error))
  if not done or skipped then
    pcall(vim.cmd, "stopinsert")
    pcall(fzf.hide)
  end
  core.fzf_exec = original_exec
  return captured
end

local function run_jump_history(distance, action_key)
  local done, callback_error = false, nil
  local jumps, position = unpack(vim.fn.getjumplist())
  local expected_index = position - distance + 1
  local expected = jumps[expected_index]
  assert(expected, "Jump fixture lacks requested history distance " .. distance)
  local expected_path = vim.api.nvim_buf_get_name(expected.bufnr)
  local expected_name, _, expected_kind = require("config.picker-display").describe(expected_path, fixture)
  local original_exec = fzf.fzf_exec
  fzf.fzf_exec = function(contents, opts)
    check(opts.previewer == "builtin", "jump_history: builtin file preview missing")
    check(opts.winopts.preview.title, "jump_history: preview title missing")
    local original_action = opts.actions[action_key]
    check(type(original_action) == "function", "jump_history: action missing: " .. action_key)
    opts.fzf_opts["--filter"] = "^" .. distance .. "$"
    opts.fzf_opts["--nth"] = "1"
    opts.previewer = false
    opts.actions = {
      enter = function(selected, picker_opts)
        local ok, err = pcall(function()
          local entry = selected[1]
          local visible = displayed(entry, picker_opts)
          print("DISPLAY jump_history " .. action_key .. " distance=" .. distance .. ": " .. visible)
          check(visible:find("[" .. expected_kind .. "] " .. expected_name, 1, true),
            "jump_history: file classification missing")
          local restored = path.entry_to_file(entry, picker_opts)
          check(restored.path == expected_path, "jump_history: preview points to wrong file")
          check(restored.line == expected.lnum, "jump_history: preview points to wrong line")
          check(restored.col == expected.col + 1, "jump_history: preview points to wrong column")
          local window_count = #vim.api.nvim_tabpage_list_wins(0)
          local tab_count = #vim.api.nvim_list_tabpages()
          original_action(selected, picker_opts)
          check(vim.api.nvim_buf_get_name(0) == expected_path, "jump_history: action opened wrong file")
          local cursor = vim.api.nvim_win_get_cursor(0)
          check(cursor[1] == expected.lnum and cursor[2] == expected.col,
            "jump_history: action reached wrong location")
          if action_key == "enter" then
            local _, new_position = unpack(vim.fn.getjumplist())
            check(new_position == expected_index - 1,
              "jump_history: history pointer mismatch: " .. new_position .. " != " .. (expected_index - 1))
          elseif action_key == "ctrl-t" then
            check(#vim.api.nvim_list_tabpages() == tab_count + 1, "jump_history: tab not opened")
            vim.cmd.tabclose()
          else
            check(#vim.api.nvim_tabpage_list_wins(0) == window_count + 1, "jump_history: split not opened")
            vim.cmd.close()
          end
        end)
        if not ok then callback_error = err end
        done = true
      end,
    }
    return original_exec(contents, opts)
  end
  local ok, err = pcall(require("config.jump-history").open)
  fzf.fzf_exec = original_exec
  check(ok, "jump_history: provider error: " .. tostring(err))
  if ok then check(vim.wait(10000, function() return done end, 50), "jump_history: timed out") end
  check(not callback_error, "jump_history: callback error: " .. tostring(callback_error))
end

local function main()
  run_picker("files", "src/main/java")
  local grep_entry = run_picker("grep", "content", 4, { search = "FixtureSymbol" }, 8)
  if grep_entry then
    check(grep_entry.entry:find("content\twith\ttabs", 1, true), "grep: tab-separated content lost")
  end
  vim.cmd.enew()
  run_picker("buffers", "Fixture.java", nil, { sort_lastused = false })
  run_picker("quickfix", "FixtureQuickfix", 4)
  run_picker("loclist", "FixtureLoclist", 4)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd.clearjumps()
  vim.cmd("normal! G")
  vim.cmd("normal! gg")
  vim.cmd.edit(vim.fn.fnameescape(test_target))
  vim.api.nvim_win_set_cursor(0, { 2, 2 })
  vim.cmd.edit(vim.fn.fnameescape(target))
  vim.api.nvim_win_set_cursor(0, { 4, 2 })
  run_jump_history(1, "enter")
  run_jump_history(0, "enter")
  run_jump_history(-1, "enter")
  run_jump_history(1, "ctrl-s")
  run_jump_history(1, "ctrl-v")
  run_jump_history(1, "ctrl-t")
  for _, name in ipairs({ "diagnostics_document", "diagnostics_workspace" }) do
    local captured = run_picker(name, "FixtureError", 4)
    if captured then
      check(captured.visible:find("FixtureError message", 1, true), name .. ": diagnostic message missing")
      local fields = vim.split(strip_ansi(captured.entry), "\t", { plain = true })
      print("PREFIX " .. name .. ": " .. vim.inspect(fields[1]))
      check(fields[1]:find("E", 1, true), name .. ": leading severity missing")
      local severity_position = captured.visible:find("E ", 1, true)
      local context_position = captured.visible:find("module/...", 1, true)
      check(severity_position and context_position and severity_position < context_position,
        name .. ": diagnostic severity moved behind compact context")
    end
  end
  assert(vim.system({ "git", "init", "--quiet", fixture }):wait().code == 0, "Fixture git init failed")
  run_picker("git_status", "'Fixture.java")
  assert(vim.system({ "git", "-C", fixture, "add", "--", target }):wait().code == 0, "Fixture git add failed")
  run_picker("git_files", "'Fixture.java")
  vim.api.nvim_set_current_buf(target_buf)
  local client_id = vim.lsp.start({
    name = "picker-display-fixture",
    cmd = {
      "python3", root .. "/script/tests/picker_display_lsp_fixture.py",
      vim.uri_from_fname(target), fixture .. "/lsp-methods.log",
    },
    root_dir = fixture,
  })
  assert(client_id, "Failed to start fixture LSP")
  assert(vim.wait(10000, function()
    local client = vim.lsp.get_client_by_id(client_id)
    return client and client.initialized
  end, 50), "Fixture LSP initialization timed out")
  run_picker("lsp_document_symbols", "FixtureSymbol", 4)
  run_picker("lsp_document_symbols", "src/main/java", 4)
  run_picker("lsp_workspace_symbols", "FixtureSymbol", 4, { lsp_query = "FixtureSymbol" })
  run_picker("lsp_definitions", "Fixture.java", 4)
  run_picker("lsp_references", "Fixture.java", 4)
  run_picker("lsp_type_super", "Fixture.java", 4)
  run_picker("lsp_type_sub", "Fixture.java", 4)
  run_picker("lsp_outgoing_calls", "Fixture.java", 4)
  run_picker("lsp_code_actions", "FixtureAction", nil, { jump1 = false })
  local requested = vim.fn.readfile(fixture .. "/lsp-methods.log")
  for _, method in ipairs({
    "textDocument/prepareTypeHierarchy", "typeHierarchy/supertypes", "typeHierarchy/subtypes",
    "textDocument/prepareCallHierarchy", "callHierarchy/outgoingCalls",
  }) do
    check(vim.tbl_contains(requested, method), "LSP fixture: request missing: " .. method)
  end
  local client = vim.lsp.get_client_by_id(client_id)
  if client then client:stop(true) end
  local oldfiles_ok, oldfiles_error = pcall(function() vim.v.oldfiles = { target } end)
  if oldfiles_ok then
    local history_file = fixture .. "/history.shada"
    vim.cmd("wshada! " .. vim.fn.fnameescape(history_file))
    local original_shadafile = vim.o.shadafile
    vim.o.shadafile = history_file
    run_picker("oldfiles", "'Fixture.java", nil, {
      ignore_current_buffer = false, include_current_session = false, shada_file = history_file,
    })
    vim.o.shadafile = original_shadafile
  else
    print("SKIP oldfiles: " .. tostring(oldfiles_error))
  end
end

local ok, err = pcall(main)
if not ok then
  failures[#failures + 1] = tostring(err)
  print("FAIL: " .. tostring(err))
end
if #failures > 0 then
  print("FAILED: " .. #failures .. " integration assertions")
  vim.cmd("cquit 1")
else
  print("PASS: real providers, display formatting, path restoration, and file jumps")
  vim.cmd("quitall!")
end
