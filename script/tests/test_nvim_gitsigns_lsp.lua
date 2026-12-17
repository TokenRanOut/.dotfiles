-- Invoke with --headless -i NONE, -u NONE or the existing init.lua, and
-- -c 'lua dofile("script/tests/test_nvim_gitsigns_lsp.lua")'.
-- GITSIGNS_TEST_DIR and XDG_STATE_HOME must point inside the approved temp root.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local approved = vim.fn.resolve(assert(vim.env.TMPDIR)):gsub("/+$", "") .. "/opencode/"
local dir = assert(vim.env.GITSIGNS_TEST_DIR)
assert(dir:sub(1, #approved) == approved, "Test logs must use the approved temp directory")
assert((vim.env.XDG_STATE_HOME or ""):sub(1, #approved) == approved)
vim.fn.mkdir(dir, "p")
vim.opt.swapfile = false
vim.opt.undofile = false
vim.lsp.log.set_level("OFF")
local mode = vim.env.GITSIGNS_TEST_MODE or "minimal"
local log = dir .. "/events.jsonl"
local server_log = dir .. "/rpc.jsonl"
local source_path = root .. "/config/.config/nvim/lua/plugins/ui.lua"
local source, client, case
local failures = {}

local function record(event)
  event.case = case
  event.mode = mode
  local line = vim.json.encode(event)
  local write = function() vim.fn.writefile({ line }, log, "a") end
  if vim.in_fast_event() then vim.schedule(write) else write() end
end

local function check(condition, message)
  if not condition then
    failures[#failures + 1] = tostring(case) .. ": " .. message
    record({ event = "FAIL", message = message })
  end
end

local function rpc_events()
  local result = {}
  if vim.fn.filereadable(server_log) == 1 then
    for _, line in ipairs(vim.fn.readfile(server_log)) do
      result[#result + 1] = vim.json.decode(line)
    end
  end
  return result
end

local function client_names(buf)
  local names = {}
  for _, item in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    names[#names + 1] = item.name
  end
  return names
end

local function snapshot(label)
  local windows = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    windows[#windows + 1] = {
      win = win, buf = buf, uri = vim.uri_from_bufnr(buf),
      diff = vim.wo[win].diff, clients = client_names(buf),
    }
  end
  record({
    event = "snapshot", label = label,
    win = vim.api.nvim_get_current_win(), buf = vim.api.nvim_get_current_buf(),
    uri = vim.uri_from_bufnr(0), current_clients = client_names(0),
    source = source, source_uri = vim.uri_from_bufnr(source),
    source_loaded = vim.api.nvim_buf_is_loaded(source),
    source_attached = vim.lsp.buf_is_attached(source, client.id),
    source_clients = client_names(source), client_stopped = client:is_stopped(),
    current_gd = vim.fn.maparg("gd", "n", false, true).desc,
    hidden = vim.o.hidden, source_bufhidden = vim.bo[source].bufhidden,
    windows = windows,
  })
end

local function definition(label)
  local params = {
    textDocument = { uri = vim.uri_from_bufnr(source) },
    position = { line = 0, character = 0 },
  }
  local response, err = client:request_sync("textDocument/definition", params, 5000, source)
  local valid = response and not response.err and response.result
    and response.result[1] and response.result[1].uri == params.textDocument.uri
  record({ event = "definition", label = label, success = not not valid,
    response = response, error = err })
  check(valid, label .. ": source definition failed")
end

local function gd()
  local map = vim.fn.maparg("gd", "n", false, true)
  record({ event = "gd_mapping", buffer = map.buffer, desc = map.desc,
    callback = type(map.callback), rhs = map.rhs })
  check(map.buffer == 1 and type(map.callback) == "function", "source gd mapping missing")
  local count = #rpc_events()
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  -- Execute the actual buffer-local mapping callback, including fzf-lua's real
  -- single-result jump. No provider, client, or plugin implementation is replaced.
  map.callback()
  local completed = vim.wait(5000, function()
    local events = rpc_events()
    for i = count + 1, #events do
      if events[i].method == "textDocument/definition" then return true end
    end
    return false
  end, 20)
  check(completed, "gd did not issue a real definition request")
  check(vim.wait(5000, function()
    return vim.api.nvim_get_current_buf() == source
      and vim.api.nvim_win_get_cursor(0)[1] == 1
  end, 20), "gd did not jump to fixture definition")
end

local function main()
  if mode == "minimal" then
    vim.cmd("filetype on")
    vim.opt.rtp:prepend(root .. "/config/.config/nvim")
    for _, plugin in ipairs({ "gitsigns.nvim", "fzf-lua" }) do
      vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/" .. plugin)
    end
    require("config.lsp")
    require("gitsigns").setup({})
    require("fzf-lua").setup(require("plugins.fzf-lua")[1].opts())
  end
  vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
    callback = function(event)
      record({ event = event.event, buf = event.buf, data = event.data,
        uri = vim.uri_from_bufnr(event.buf) })
    end,
  })
  vim.cmd.edit(vim.fn.fnameescape(source_path))
  source = vim.api.nvim_get_current_buf()
  check(vim.bo.filetype == "lua", "test must open Lua, never Java/Kotlin")
  local gs = require("gitsigns")
  assert(vim.wait(10000, function()
    local hunks = gs.get_hunks(source)
    return hunks and #hunks > 0
  end, 20), "existing modified tracked Lua source has no gitsigns hunks")
  local id = assert(vim.lsp.start({
    name = "strict-gitsigns-fixture",
    cmd = { "python3", root .. "/script/tests/gitsigns_lsp_fixture.py", server_log },
    root_dir = root,
    on_exit = function(code, signal, client_id)
      record({ event = "client_exit", code = code, signal = signal, client_id = client_id })
    end,
  }))
  client = assert(vim.lsp.get_client_by_id(id))
  assert(vim.wait(10000, function()
    return client.initialized and vim.fn.maparg("gd", "n", false, true).callback ~= nil
  end, 20), "LSP fixture initialization or LspAttach mapping timed out")
  local srcwin = vim.api.nvim_get_current_win()
  for _, name in ipairs({ "direct_q", "close_index", "preexisting_split", "only", "diffoff" }) do
    case = name
    vim.api.nvim_set_current_win(srcwin)
    vim.cmd("only")
    vim.cmd("diffoff!")
    if name == "preexisting_split" then
      vim.cmd("vsplit " .. vim.fn.fnameescape(root .. "/config/.config/nvim/init.lua"))
      vim.lsp.buf_attach_client(0, id)
      vim.api.nvim_set_current_win(srcwin)
    end
    snapshot("before_diff")
    definition("before_diff")
    local before = #vim.api.nvim_tabpage_list_wins(0)
    vim.cmd("Gitsigns diffthis")
    assert(vim.wait(5000, function()
      return #vim.api.nvim_tabpage_list_wins(0) == before + 1
    end, 20), "diff split did not open")
    snapshot("after_diff")
    check(vim.api.nvim_get_current_buf() == source, "diffthis did not retain source focus")
    if name == "close_index" then
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(win) ~= source then
          vim.api.nvim_set_current_win(win)
          break
        end
      end
      vim.cmd("q")
    elseif name == "only" then
      vim.cmd("only")
    elseif name == "diffoff" then
      vim.cmd("diffoff!")
    else
      vim.cmd("q")
    end
    snapshot("after_exit")
    definition("after_exit_explicit_source_request")
    check(vim.api.nvim_buf_is_loaded(source), "source unloaded")
    check(vim.lsp.buf_is_attached(source, id), "source LSP detached")
    check(not client:is_stopped(), "client stopped")
    -- Return to the original buffer explicitly; never mistake the Git buffer's
    -- lack of an LSP client for a source/client failure.
    vim.cmd("buffer " .. source)
    srcwin = vim.api.nvim_get_current_win()
    snapshot("returned_to_source")
    gd()
    definition("after_gd")
    snapshot("after_gd")
  end
  for _, event in ipairs(rpc_events()) do
    check(event.violation == vim.NIL or event.violation == nil, "fixture protocol violation")
    check(not (event.method == "textDocument/didClose"
      and event.uri == vim.uri_from_bufnr(source)), "source didClose before cleanup")
  end
  check(not package.loaded["intellij-server"], "IntelliJ plugin unexpectedly loaded")
  record({ event = "verification_complete", failures = failures,
    intellij_loaded = not not package.loaded["intellij-server"] })
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  failures[#failures + 1] = err
  record({ event = "fatal", message = err })
end
if client then
  case = "cleanup"
  client:stop()
  vim.wait(3000, function() return client:is_stopped() end, 20)
  vim.wait(100, function() return false end, 20)
end
print(vim.json.encode({ mode = mode, failures = failures, logs = dir }))
if #failures > 0 then vim.cmd("cquit 1") else vim.cmd("qa!") end
