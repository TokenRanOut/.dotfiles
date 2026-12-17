local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local analysis = require("editor.analysis")
local backends = require("editor.language.backends")
local discovery = require("editor.project.discovery")
local status = require("editor.language.status")
local context = require("editor.project.context")
local box = vim.fn.tempname()
vim.fn.mkdir(box, "p")
box = assert(vim.uv.fs_realpath(box))
local root, other = box .. "/project", box .. "/other"
local buffers, operations, clients = {}, {}, {}
local pending = false
local originals = {
  clients = vim.lsp.get_clients, notify = vim.notify, attach = backends.attach, preparing = backends.preparing,
  selection = backends.selection, candidates = backends.candidates, ensure = discovery.ensure,
}
local name = "basedpyright"

local function buffer(path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({ "symbol" }, path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].filetype = "python"
  buffers[#buffers + 1] = buf
  return buf
end

local function query(buf)
  local operation = analysis.query({
    kind = "definitions", context = { buf = buf, session_directory = root, cursor = { 1, 0 } },
  })
  operations[#operations + 1] = operation
  assert(vim.wait(2000, function() return operation:snapshot().revision > 0 end))
  return operation
end

local function completed(operation)
  assert(vim.wait(2000, function() return operation:snapshot().phase == "completed" end))
  return operation:snapshot()
end

local ok, err = xpcall(function()
  local source = buffer(root .. "/pkg/main.py")
  local unrelated = buffer(other .. "/pkg/main.py")
  local server = { id = 901, name = name, initialized = true, config = { root_dir = root },
    attached_buffers = { [source] = true } }
  function server:supports_method() return true end
  clients = { server }
  vim.notify = function() end
  vim.lsp.get_clients = function(filter)
    return vim.tbl_filter(function(client)
      return not filter or not filter.bufnr or client.attached_buffers[filter.bufnr]
    end, clients)
  end
  backends.attach, discovery.ensure = function() end, function() end
  backends.preparing = function() return pending end
  backends.selection = function(buf)
    return { language = "python", name = name, preferred = name, source = "global", repo = context.worktree(buf) }
  end
  backends.candidates = function() return { { name = name, available = true } } end

  status.query_error(server, "Standalone query failed")
  local selected = analysis.selection(source).candidates[1]
  assert(selected.running and selected.status == "Standalone query failed",
    "standalone candidates show faults recorded at the actual service root")
  assert(analysis.status(source).reason == selected.status)
  assert(status.get(name, root .. "/pkg") == nil, "explicit root lookup preserves exact project identity")
  assert(analysis.selection(unrelated).candidates[1].status == nil, "independent project status stays isolated")

  vim.fn.mkdir(root .. "/nested/.git", "p")
  local nested = buffer(root .. "/nested/pkg/main.py")
  assert(analysis.selection(nested).candidates[1].status == nil, "a nested worktree owns its status boundary")

  status.clear(name, root)
  clients, pending = {}, true
  local failed = query(source)
  assert(failed:snapshot().phase == "preparing")
  status.startup_error(name, "Probe failed after launch", root)
  pending = false
  local failure = completed(failed)
  assert(failure.unavailable and failure.reason == "Probe failed after launch",
    "an unavailable query reads the completed preparation's current failure")
  assert(analysis.selection(source).candidates[1].status == failure.reason,
    "standalone startup failures remain observable before a client exists")

  pending = true
  local recovered = query(source)
  assert(recovered:snapshot().phase == "preparing")
  status.clear_startup(name, root)
  pending = false
  local recovery = completed(recovered)
  assert(recovery.unavailable and recovery.reason == nil, "recovered preparation releases its earlier startup failure")
end, debug.traceback)

for _, operation in ipairs(operations) do operation:cancel() end
vim.lsp.get_clients, vim.notify = originals.clients, originals.notify
backends.attach, backends.preparing = originals.attach, originals.preparing
backends.selection, backends.candidates = originals.selection, originals.candidates
discovery.ensure = originals.ensure
status.clear(name, root)
for _, buf in ipairs(buffers) do api.nvim_buf_delete(buf, { force = true }) end
vim.fn.delete(box, "rf")
assert(ok, err)
print("analysis_status: asynchronous failures, standalone roots, recovery and project isolation passed")
