-- nvim -u NONE -i NONE -n -l tests/backend_preparation.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local config = vim.fs.dirname(vim.fs.dirname(script))
if not arg[1] then
  local base = vim.env.TMPDIR or "/tmp"
  if vim.uv.fs_stat(base .. "/opencode") then base = base .. "/opencode" end
  local box = assert(vim.uv.fs_mkdtemp(base .. "/backend-preparation-XXXXXX"))
  local result = vim.system({ vim.v.progpath, "-u", "NONE", "-i", "NONE", "-n", "-l", script, box }, {
    text = true, env = {
      HOME = box, XDG_STATE_HOME = box .. "/state", XDG_CONFIG_HOME = box .. "/config",
      XDG_DATA_HOME = box .. "/data", XDG_CACHE_HOME = box .. "/cache", NVIM_APPNAME = "backend-preparation",
      GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = "/dev/null",
    },
  }):wait(45000)
  assert(vim.fn.delete(box, "rf") == 0)
  assert(result.code == 0, (result.stderr or "") .. (result.stdout or ""))
  print("backend_preparation: preparation visibility, late-client retirement, shared demands and marker ownership passed")
  return
end

local box = assert(vim.uv.fs_realpath(arg[1]))
vim.opt.runtimepath:prepend(config)
package.loaded["blink.cmp"] = { get_lsp_capabilities = function() return {} end }
local root = box .. "/project"
vim.fn.mkdir(root, "p")
assert(vim.system({ "git", "init", "-q", root }):wait().code == 0)
local function file(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  assert(vim.fn.writefile(lines or {}, path) == 0)
  return path
end
local function open(path, ft)
  file(path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].filetype = ft
  return buf
end
local readme = open(root .. "/README.md", "markdown")

local catalog = require("editor.language.catalog")
local adapter = require("editor.language.adapter")
local backends = require("editor.language.backends")
local prefs = require("editor.language.preferences")
local shared = "intellij-server"
local launches, probes, roots = {}, {}, {}
local calls, initialize_requests = 0, 0
local stall_initialization = false
local function transport()
  return function(dispatch)
    local request, closed = 0, false
    local function close()
      if closed then return end
      closed = true
      vim.schedule(function() dispatch.on_exit(0, 0) end)
    end
    return {
      request = function(method, _, receive, ack)
        request = request + 1
        local id = request
        vim.schedule(function()
          if ack then ack(id) end
          if method == "initialize" then
            initialize_requests = initialize_requests + 1
            if stall_initialization then return end
            receive(nil, { capabilities = { workspaceSymbolProvider = true } }, id)
          else
            calls = calls + 1
            receive(nil, {}, id)
          end
        end)
        return true, id
      end,
      notify = function(method) if method == "exit" then close() end; return true end,
      terminate = close, is_closing = function() return closed end,
    }
  end
end
for name, definition in pairs(catalog.definitions) do
  definition.binary = function()
    if name == shared or name == "jdtls" or name == "kotlin_lsp" or name == "lua_ls" or name == "rust_analyzer" then
      return "/usr/bin/true"
    end
  end
  if definition.lifecycle == "managed" then
    definition.prepare = function(_, _, dir) return { name = name, root_dir = dir, cmd = transport() } end
    definition.start = function(_, prepared, buf, attach)
      vim.fn.bufload(buf)
      if vim.api.nvim_buf_get_name(buf):match("%.kt$") then vim.bo[buf].filetype = "kotlin" end
      if name == shared then
        launches[#launches + 1] = { config = prepared, buf = buf, attach = attach }
        return
      end
      return vim.lsp.start(prepared, { bufnr = buf, attach = attach })
    end
  end
end
catalog.get("rust_analyzer").probe = function(_, _, ready) probes[#probes + 1] = ready end
vim.lsp.config("lua_ls", {
  cmd = transport(), filetypes = { "lua" },
  root_dir = function(buf, ready) roots[#roots + 1] = { buf = buf, ready = ready } end,
})
vim.lsp.config("rust_analyzer", { cmd = transport(), filetypes = { "rust" }, root_dir = root })
adapter.setup()
assert(prefs.set("java", root, "worktree", shared))
assert(prefs.set("kotlin", root, "worktree", shared))

local function client(name, dir)
  for _, c in ipairs(vim.lsp.get_clients({ name = name, _uninitialized = true })) do
    if c.config.root_dir == dir and not c:is_stopped() then return c end
  end
end
local function initialized(name, dir)
  assert(vim.wait(3000, function() local c = client(name, dir); return c and c.initialized end), name .. " initialization")
  return client(name, dir)
end
local function stop(c)
  c:stop(true)
  assert(vim.wait(3000, function() return c:is_stopped() end))
end
local function release(dir)
  for i, launch in ipairs(launches) do
    if launch.config.root_dir == dir then
      table.remove(launches, i)
      return assert(vim.lsp.start(launch.config, { bufnr = launch.buf, attach = launch.attach }))
    end
  end
  error("Expected a delayed launch: " .. dir)
end
local function sync(entries) backends.sync({ worktree = root, roots = entries }) end

local function query(buf, workspace)
  local operation = require("editor.analysis.operation").start({}, { buf = buf }, {
    ensure = function() end,
    valid = function() return true end,
    services = function()
      local ready, pending = {}, backends.preparing(buf, workspace)
      local list = vim.lsp.get_clients({ bufnr = not workspace and buf or nil, _uninitialized = true })
      for _, c in ipairs(list) do
        if not c:is_stopped() and (not workspace or backends.includes(c, root, vim.bo[buf].filetype)) then
          if c.initialized then ready[#ready + 1] = c else pending = true end
        end
      end
      return ready, pending
    end,
  }, function(work)
    work:request("workspace/symbol", { query = "fixture" }, function(err)
      assert(err == nil)
      work:mark("queried", true)
    end)
  end)
  vim.wait(150, function() return operation:snapshot().phase == "completed" end)
  assert(operation:snapshot().phase == "preparing", "query retains the preparation phase before client registration")
  return operation
end
local function completed(operation, queried)
  assert(vim.wait(3000, function() return operation:snapshot().phase == "completed" end))
  assert((operation:snapshot().facts.queried == true) == queried)
end

local module = root .. "/module"
file(module .. "/pom.xml")
local marker = file(module .. "/Warm.kt")
local java_root = { kind = "jvm", root = module, path = marker }
local kotlin_root = { kind = "kotlin", root = module, path = marker }

sync({ kotlin_root })
assert(backends.preparing(readme, true), "managed workspace preparation precedes client creation")
local abandoned = query(readme, true)
sync({})
assert(not backends.preparing(readme, true), "an expired demand leaves the pending snapshot")
local late = assert(vim.lsp.get_client_by_id(release(module)))
assert(vim.wait(3000, function() return late:is_stopped() end), "an expired warm launch retires its late client")
completed(abandoned, false)

sync({ java_root, kotlin_root })
assert(#launches == 1, "shared languages coalesce a pending managed launch")
sync({ kotlin_root })
release(module)
local retained = initialized(shared, module)
sync({ kotlin_root })
assert(not retained:is_stopped(), "the remaining language retains the shared launch")
sync({})
assert(vim.wait(3000, function() return retained:is_stopped() end))

sync({ kotlin_root })
local source = open(module .. "/Kept.kt", "kotlin")
backends.attach(source)
assert(backends.preparing(source, false), "document preparation precedes a shared client")
local source_query = query(source, false)
sync({})
release(module)
local kept = initialized(shared, module)
completed(source_query, true)
assert(backends.current(source).id == kept.id, "a valid unlisted document retains the late shared client")
vim.api.nvim_buf_delete(source, { force = true })
stop(kept)

local java_source = open(module .. "/Late.java", "java")
local kotlin_source = open(module .. "/Late.kt", "kotlin")
backends.attach(java_source)
backends.attach(kotlin_source)
assert(#launches == 1 and launches[1].buf == java_source and launches[1].attach, "Java owns the original shared launch")
local handed_over
backends.switch("java", "jdtls", "worktree", root, function(ok, reason)
  assert(ok, reason)
  handed_over = true
end)
assert(vim.wait(3000, function() return handed_over end))
local jdt = initialized("jdtls", module)
release(module)
local shared_client = initialized(shared, module)
assert(vim.wait(3000, function() return backends.current(kotlin_source) ~= nil end))
assert(vim.lsp.buf_is_attached(kotlin_source, shared_client.id), "Kotlin retains the delayed shared client")
assert(vim.wait(3000, function()
  return vim.lsp.buf_is_attached(java_source, jdt.id) and not vim.lsp.buf_is_attached(java_source, shared_client.id)
end),
  "the delayed shared launch keeps Java attached only to JDT: " .. vim.inspect({
    selected = backends.selection(java_source), jdt = jdt.attached_buffers, shared = shared_client.attached_buffers,
  }))
vim.lsp.buf_attach_client(java_source, shared_client.id)
assert(vim.wait(3000, function() return not vim.lsp.buf_is_attached(java_source, shared_client.id) end),
  "a completed launch also filters a stale router attachment")
vim.api.nvim_buf_delete(java_source, { force = true })
vim.api.nvim_buf_delete(kotlin_source, { force = true })
stop(jdt)
stop(shared_client)
assert(prefs.set("java", root, "worktree", shared))

local changes, switched
backends.switch("kotlin", "kotlin_lsp", "worktree", root, function(ok, reason, affected)
  assert(ok, reason)
  switched, changes = true, affected
end)
assert(vim.wait(3000, function() return switched end))
assert(#changes == 0 and client("kotlin_lsp", module) == nil, "an expired warm marker stays outside document projects")
local marker_buf = vim.fn.bufadd(marker)
vim.bo[marker_buf].buflisted = true
switched = false
backends.switch("kotlin", shared, "worktree", root, function(ok, reason, affected)
  assert(ok, reason)
  switched, changes = true, affected
end)
assert(vim.wait(3000, function() return #launches == 1 end))
release(module)
assert(vim.wait(3000, function() return switched end))
assert(vim.deep_equal(changes, { { repo = root, root = module, language = "kotlin", before = "kotlin_lsp", after = shared } }))
assert(backends.current(marker_buf), "opening the warm marker promotes it to a user document")
vim.api.nvim_buf_delete(marker_buf, { force = true })
stop(assert(client(shared, module)))

java_root.path = file(module .. "/pom.xml")
for _, demand in ipairs({ "exclusive", "shared", "document" }) do
  assert(prefs.set("java", root, "worktree", "jdtls"))
  sync({ java_root })
  initialized("jdtls", module)
  switched = false
  backends.switch("java", shared, "worktree", root, function(ok, reason, affected)
    assert(ok, reason)
    switched, changes = true, affected
  end)
  assert(vim.wait(3000, function() return #launches == 1 end))
  sync({})
  assert(vim.wait(3000, function() return switched end))
  assert(#changes == 0, "a vanished stage reports an empty handover")
  local source
  if demand == "shared" then sync({ kotlin_root })
  elseif demand == "document" then
    source = open(module .. "/Retained.kt", "kotlin")
    backends.attach(source)
  end
  late = assert(vim.lsp.get_client_by_id(release(module)))
  if demand == "exclusive" then
    assert(vim.wait(3000, function() return late:is_stopped() end), "an expired stage retires its late client")
  else
    initialized(shared, module)
    assert(not late:is_stopped(), demand .. " retains the late staged client")
    if source then vim.api.nvim_buf_delete(source, { force = true }) end
    sync({})
    stop(late)
  end
end

local lua_source = open(root .. "/main.lua", "lua")
backends.attach(lua_source)
assert(backends.preparing(lua_source, false), "native document root resolution is pending")
local lua_query = query(lua_source, false)
assert(#roots > 0)
for _, entry in ipairs(roots) do entry.ready(root) end
roots = {}
local lua = initialized("lua_ls", root)
completed(lua_query, true)
vim.api.nvim_buf_delete(lua_source, { force = true })
stop(lua)

local lua_root = { kind = "lua_ls", root = root, path = file(root .. "/.luarc.json") }
sync({ lua_root })
assert(backends.preparing(readme, true), "native workspace root resolution is pending")
local warm_query = query(readme, true)
for _, entry in ipairs(roots) do entry.ready(root) end
roots = {}
lua = initialized("lua_ls", root)
completed(warm_query, true)
local other = { kind = "lua_ls", root = module, path = file(module .. "/.luarc.json") }
sync({ lua_root, other })
for _, entry in ipairs(roots) do entry.ready(root) end
roots = {}
sync({ lua_root, other })
assert(#roots == 2)
roots[1].ready(module)
local replacement = initialized("lua_ls", module)
assert(not lua:is_stopped(), "another lease still requires the original root")
roots[2].ready(module)
roots = {}
assert(vim.wait(3000, function() return lua:is_stopped() end), "same-key remaps retire the last unused client")
sync({})
assert(vim.wait(3000, function() return replacement:is_stopped() end))

sync({ lua_root })
assert(#roots > 0, "warm root resolution remains deferred")
local warm_roots = roots
roots = {}
local early_document = open(root .. "/Early.lua", "lua")
backends.attach(early_document)
assert(vim.wait(3000, function() return #roots > 0 end))
for _, entry in ipairs(roots) do entry.ready(root) end
roots = {}
local early = initialized("lua_ls", root)
assert(vim.wait(3000, function() return vim.lsp.buf_is_attached(early_document, early.id) end))
assert(not backends.preparing(readme, true), "document attachment fulfills the same-root preparation")
for _, entry in ipairs(warm_roots) do entry.ready(root) end
vim.api.nvim_buf_delete(early_document, { force = true })
sync({})
assert(vim.wait(3000, function() return early:is_stopped() end), "LspAttach records the warm lease before its root callback")

local rust_source = open(root .. "/main.rs", "rust")
backends.attach(rust_source)
assert(backends.preparing(rust_source, false), "document readiness probe is pending")
local rust_query = query(rust_source, false)
assert(#probes == 1)
table.remove(probes, 1)(true)
local rust = initialized("rust_analyzer", root)
completed(rust_query, true)
vim.api.nvim_buf_delete(rust_source, { force = true })
stop(rust)
sync({ { kind = "rust_analyzer", root = root, path = file(root .. "/Cargo.toml") } })
assert(backends.preparing(readme, true), "workspace readiness probe is pending")
local rust_warm = query(readme, true)
table.remove(probes, 1)(true)
rust = initialized("rust_analyzer", root)
completed(rust_warm, true)
sync({})
assert(vim.wait(3000, function() return rust:is_stopped() end))
local rust_root = { kind = "rust_analyzer", root = root, path = root .. "/Cargo.toml" }
sync({ rust_root })
local cancelled_probe = query(readme, true)
sync({})
table.remove(probes, 1)(true)
completed(cancelled_probe, false)
assert(client("rust_analyzer", root) == nil, "an expired probe creates an empty warm lease")
sync({ rust_root })
local failed_probe = query(readme, true)
table.remove(probes, 1)(false, "Fixture readiness failure")
completed(failed_probe, false)
assert(not backends.preparing(readme, true), "failed readiness terminates preparation")
sync({})
assert(calls > 0)

-- Drive the backend monitor through its deadline while LSP initialize stays unanswered.
vim.wait(50, function() return false end)
local real_now, real_defer = vim.uv.now, vim.defer_fn
local clock, scheduled = real_now(), {}
vim.uv.now = function() return clock end
vim.defer_fn = function(callback, delay)
  if delay == 25 then scheduled[#scheduled + 1] = callback; return end
  return real_defer(callback, delay)
end
local ok, reason = xpcall(function()
  stall_initialization = true
  for _, kind in ipairs({ "jvm", "rust_analyzer" }) do
    local name = kind == "jvm" and "jdtls" or "rust_analyzer"
    assert(prefs.set("java", root, "worktree", "jdtls"))
    local received = initialize_requests
    sync({ { kind = kind, root = module, path = java_root.path } })
    if kind == "rust_analyzer" then table.remove(probes, 1)(true) end
    local directory = kind == "jvm" and module or root
    local stalled = assert(client(name, directory))
    assert(vim.wait(3000, function() return initialize_requests > received end))
    assert(not stalled.initialized and not stalled:is_stopped(), "fixture stays alive during initialize")
    assert(backends.preparing(readme, true) and #scheduled == 1, "initialization owns one active monitor")
    clock = clock + 120001
    table.remove(scheduled, 1)()
    assert(not backends.preparing(readme, true), "initialization timeout clears pending")
    assert(stalled:is_stopped(), "initialization timeout terminates the stalled client")
    assert(#scheduled == 0, "initialization timeout releases the periodic monitor")
    assert(require("editor.language.status").get(name, directory):find("timed out", 1, true), "timeout reports its actual root")
    sync({})
    clock = real_now()
  end
end, debug.traceback)
vim.uv.now, vim.defer_fn = real_now, real_defer
stall_initialization = false
assert(ok, reason)
