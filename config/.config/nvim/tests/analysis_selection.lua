local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local analysis = require("editor.analysis")
local backends = require("editor.language.backends")
local discovery = require("editor.project.discovery")
local box = vim.fn.tempname()
vim.fn.mkdir(box, "p")
box = assert(vim.uv.fs_realpath(box))
local shared, overridden = box .. "/shared", box .. "/overridden"
local clients, buffers, operations = {}, {}, {}
local originals = {
  clients = vim.lsp.get_clients, attach = backends.attach, switch = backends.switch,
  selection = backends.selection, candidates = backends.candidates,
  ensure = discovery.ensure, scanning = discovery.scanning,
}

local function source(root, language)
  vim.fn.mkdir(root .. "/.git", "p")
  local path = root .. "/" .. language .. ".txt"
  vim.fn.writefile({ "Symbol" }, path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].filetype = language
  buffers[#buffers + 1] = buf
  local client = {
    id = #clients + 1, name = "fixture-" .. language, initialized = true, offset_encoding = "utf-16",
    config = { root_dir = root }, attached_buffers = { [buf] = true }, requests = {}, cancelled = {},
  }
  function client:supports_method() return true end
  function client:request(method, params, reply)
    self.requests[#self.requests + 1] = { method = method, params = params, reply = reply }
    return true, #self.requests
  end
  function client:cancel_request(id) self.cancelled[id] = true end
  clients[#clients + 1] = client
  return { buf = buf, session_directory = root, worktree = root, build_root = root, cursor = { 1, 0 } }
end

local function query(kind, ctx)
  local operation = analysis.query({ kind = kind, context = ctx })
  operations[#operations + 1] = operation
  return operation
end

local ok, err = xpcall(function()
  local java, python, inherited = source(shared, "java"), source(shared, "python"), source(overridden, "java")
  backends.attach, discovery.ensure = function() end, function() end
  discovery.scanning = function() return false end
  backends.candidates = function() return {} end
  backends.selection = function(buf)
    return { language = vim.bo[buf].filetype, repo = require("editor.project.context").worktree(buf),
      preferred = "auto", source = "auto" }
  end
  vim.lsp.get_clients = function(opts)
    opts = opts or {}
    return vim.tbl_filter(function(client)
      return not opts.bufnr or client.attached_buffers[opts.bufnr]
    end, clients)
  end

  local java_query = query("definitions", java)
  local python_query = query("definitions", python)
  local inherited_query = query("definitions", inherited)
  local workspace_query = query("workspace_symbols", java)
  local inherited_workspace = query("workspace_symbols", inherited)
  assert(vim.wait(2000, function()
    for _, operation in ipairs(operations) do
      if operation:snapshot().phase ~= "running" then return false end
    end
    return true
  end))

  local changes = { { repo = shared, root = shared, language = "java", before = "first", after = "second" } }
  backends.switch = function(_, _, _, _, done) done(true, nil, changes) end
  analysis.select_backend({ language = "java", name = "second", scope = "global" })
  assert(java_query:snapshot().phase == "cancelled" and workspace_query:snapshot().phase == "cancelled")
  assert(python_query:snapshot().phase == "running", "another language keeps its query")
  assert(inherited_query:snapshot().phase == "running" and inherited_workspace:snapshot().phase == "running",
    "worktree overrides keep their active analysis")

  changes = {}
  analysis.select_backend({ language = "java", name = "auto", scope = "global" })
  assert(inherited_query:snapshot().phase == "running" and python_query:snapshot().phase == "running",
    "an unchanged effective backend preserves active operations")

  changes = { { repo = overridden, root = overridden, language = "java", before = "first", after = "second" } }
  analysis.select_backend({ language = "java", name = "second", scope = "worktree", worktree = overridden })
  assert(inherited_query:snapshot().phase == "cancelled" and inherited_workspace:snapshot().phase == "cancelled")
  assert(python_query:snapshot().phase == "running", "worktree switch preserves independent queries")
end, debug.traceback)
for _, operation in ipairs(operations) do operation:cancel() end
vim.lsp.get_clients = originals.clients
backends.attach, backends.switch = originals.attach, originals.switch
backends.selection, backends.candidates = originals.selection, originals.candidates
discovery.ensure, discovery.scanning = originals.ensure, originals.scanning
for _, buf in ipairs(buffers) do api.nvim_buf_delete(buf, { force = true }) end
vim.fn.delete(box, "rf")
assert(ok, err)
print("analysis_selection: affected projects, language isolation and retained overrides passed")
