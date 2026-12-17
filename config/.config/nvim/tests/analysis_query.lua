local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local symbols = require("editor.analysis.symbols")
local status = require("editor.language.status")
local box = vim.fn.tempname()
vim.fn.mkdir(box .. "/vendor", "p")
vim.fn.writefile({ "文Target" }, box .. "/source.txt")
vim.fn.writefile({ "External" }, box .. "/vendor/dependency.txt")
local buf = vim.fn.bufadd(box .. "/source.txt")
vim.fn.bufload(buf)
local context = { buf = buf, session_directory = box }
local sequence, operations = 0, {}

local function client(answer)
  sequence = sequence + 1
  local server = { id = sequence, name = "query-" .. sequence, offset_encoding = "utf-16",
    config = { root_dir = box }, requests = {}, cancelled = {} }
  function server:supports_method() return true end
  function server:request(method, params, reply)
    local id = #self.requests + 1
    self.requests[id] = { method = method, params = params, reply = reply }
    if answer then answer(method, params, reply) end
    return true, id
  end
  function server:cancel_request(id) self.cancelled[id] = true end
  return server
end

local function symbol(name, path, unresolved)
  return { name = name, kind = vim.lsp.protocol.SymbolKind.Function, location = {
    uri = vim.uri_from_fname(path or box .. "/source.txt"),
    range = not unresolved and { start = { line = 0, character = 1 }, ["end"] = { line = 0, character = 7 } } or nil,
  } }
end

local function start(servers, opts, runtime)
  local request = vim.tbl_extend("force", { text = "Target" }, opts or {})
  local operation = symbols.start(request, context, runtime or {
    ensure = function() end, services = function() return servers, false end,
  })
  operations[#operations + 1] = operation
  return operation
end

local function wait_for(label, predicate)
  assert(vim.wait(2000, predicate, 5), label)
end

local function completed(operation)
  wait_for("query completes", function() return operation:snapshot().phase == "completed" end)
  return operation:snapshot()
end

local ok, err = xpcall(function()
  local slow = client()
  local cancelled = start({ slow })
  wait_for("request dispatched", function() return #slow.requests == 1 end)
  local observations = 0
  cancelled:subscribe(function() observations = observations + 1 end)
  cancelled:cancel()
  local before = observations
  slow.requests[1].reply(nil, { symbol("Old") })
  assert(slow.cancelled[1] and observations == before, "cancel owns transport and ignores late replies")
  assert(cancelled:snapshot().phase == "cancelled" and #cancelled:snapshot().items == 0)

  local first_pending, later_pending = client(), client()
  local reentrant = start({ first_pending, later_pending })
  reentrant:subscribe(function()
    if #first_pending.requests > 0 then reentrant:cancel() end
  end)
  wait_for("observer cancellation completes", function() return reentrant:snapshot().phase == "cancelled" end)
  assert(first_pending.cancelled[1] and #later_pending.requests == 0, "terminal operations close dispatch admission")

  local fast = client(function(_, _, reply) reply(nil, { symbol("Target") }) end)
  local failed = client(function(_, _, reply) reply({ message = "Index offline" }) end)
  local partial = completed(start({ fast, failed }))
  assert(#partial.items == 1 and partial.reason == "Index offline" and #partial.errors == 1, vim.inspect(partial))
  assert(partial.items[1].cursor[2] == 3, "UTF-16 positions become byte columns")
  assert(partial.items[1].target.resource.uri == vim.uri_from_fname(box .. "/source.txt"))

  local reply = { symbol("Target"), symbol("External", box .. "/vendor/dependency.txt") }
  local first = client(function(_, _, callback) callback(nil, reply) end)
  local second = client(function(_, _, callback) callback(nil, reply) end)
  local project = completed(start({ first, second }))
  assert(#project.items == 1 and project.items[1].source_rank == 1, "project scope and dedup share query ownership")
  local expanded = completed(start({ first, second }, { scope = "project_and_dependencies" }))
  assert(#expanded.items == 2 and expanded.items[2].source_rank == 3, "dependency scope keeps source identity")

  local deferred = client(function(method, _, callback)
    if method == "workspace/symbol" then callback(nil, { symbol("Resolved", nil, true) }) end
  end)
  local resolving = start({ deferred })
  wait_for("resolve dispatched", function() return #deferred.requests == 2 end)
  assert(resolving:snapshot().pending == 1 and resolving:snapshot().phase == "running")
  deferred.requests[2].reply(nil, symbol("Resolved"))
  assert(completed(resolving).items[1].name == "Resolved")

  local ranks = require("editor.analysis.source_rank")
  local original_rank, classifications = ranks.rank, 0
  ranks.rank = function(root, uri)
    classifications = classifications + 1
    return original_rank(root, uri)
  end
  local batch, unresolved = client(), {}
  for i = 1, 66 do unresolved[i] = symbol("Target" .. i, nil, true) end
  local many = start({ batch })
  local latest, copied = nil, 0
  many:subscribe(function(value)
    latest, copied = value, copied + #value.items
  end)
  wait_for("workspace request dispatched", function() return #batch.requests == 1 end)
  batch.requests[1].reply(nil, unresolved)
  for i = 1, 64 do batch.requests[i + 1].reply(nil, symbol("Target" .. i)) end
  wait_for("partial resolve batch published", function() return #latest.items == 64 end)
  assert(latest.phase == "running" and copied == 64, "resolve burst delivers one partial snapshot")
  latest.items[1].target.resource.uri = "changed"
  batch.requests[66].reply(nil, symbol("Moved", box .. "/vendor/dependency.txt"))
  batch.requests[67].reply({ message = "Resolve offline" })
  ranks.rank = original_rank
  assert(classifications == 2, "classify each distinct original or resolved URI once per query")
  assert(latest.phase == "completed" and #latest.items == 64 and latest.reason == "Resolve offline")
  assert(latest.items[1].target.resource.uri ~= "changed" and copied == 128, "final snapshot stays isolated")

  local mutable = resolving:snapshot()
  mutable.items[1].target.resource.uri = "changed"
  assert(resolving:snapshot().items[1].target.resource.uri ~= "changed", "snapshots protect operation state")
  local events = 0
  local awaiting = client()
  local observed = start({ awaiting })
  local unsubscribe = observed:subscribe(function() events = events + 1 end)
  unsubscribe()
  observed:cancel()
  assert(events == 1, "unsubscribe releases observer")

  local ready = false
  local preparing = start({}, {}, {
    ensure = function() ready = false end,
    services = function() return ready and { fast } or {}, not ready end,
  })
  wait_for("preparation starts", function() return preparing:snapshot().revision > 0 end)
  assert(preparing:snapshot().phase == "preparing")
  ready = true
  assert(#completed(preparing).items == 1, "query waits for service readiness")

  local offline = client()
  local timeout = completed(start({ offline }, { timeout_ms = 30 }))
  assert(timeout.reason and offline.cancelled[1] and timeout.pending == 0, "deadline closes transport")
  status.startup_error(first, "Startup retained")
  completed(start({ first }))
  assert(status.get(first.name, box) == "Startup retained", "query success preserves startup state")
end, debug.traceback)
for _, operation in ipairs(operations) do operation:cancel() end
vim.fn.delete(box, "rf")
assert(ok, err)
print("analysis_query: cancellation, partial results, encoding, scope, resolve, snapshots, readiness and timeout passed")
