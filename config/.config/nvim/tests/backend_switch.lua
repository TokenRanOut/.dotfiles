-- Run with: nvim -u NONE -i NONE -n -l tests/backend_switch.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local config = vim.fs.dirname(vim.fs.dirname(script))
local shared = "intellij-server"

local function run(argv, opts)
  local result = vim.system(argv, opts):wait(45000)
  assert(result.code == 0, table.concat(argv, " ") .. "\n" .. (result.stderr or "") .. (result.stdout or ""))
end

local function suite(box)
  local main, linked = box .. "/main tree", box .. "/linked tree"
  assert(vim.fn.mkdir(main, "p") == 1)
  local env = {
    HOME = box, XDG_STATE_HOME = box .. "/state", XDG_CONFIG_HOME = box .. "/config",
    XDG_DATA_HOME = box .. "/data", XDG_CACHE_HOME = box .. "/cache", NVIM_APPNAME = "backend-test",
    GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = "/dev/null",
  }
  local opts = { cwd = main, env = env, text = true }
  for name, lines in pairs({
    ["pom.xml"] = { "<project/>" }, ["One.java"] = { "class One {}" },
    ["Two.java"] = { "class Two {}" }, ["One.kt"] = { "class KotlinOne" }, ["README.md"] = { "# Fixture" },
  }) do
    assert(vim.fn.writefile(lines, main .. "/" .. name) == 0)
  end
  run({ "git", "init", "-q" }, opts)
  run({ "git", "add", "." }, opts)
  run({ "git", "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid", "commit", "-qm", "fixture" }, opts)
  run({ "git", "worktree", "add", "-q", "--detach", linked, "HEAD" }, opts)
  for _, phase in ipairs({ "write", "reopen", "verify" }) do
    run({ vim.v.progpath, "-u", "NONE", "-i", "NONE", "-n", "-l", script, phase, box }, opts)
  end
end

if not arg[1] then
  local box = vim.fn.tempname()
  assert(vim.fn.mkdir(box, "p") == 1)
  local ok, err = xpcall(function() suite(assert(vim.uv.fs_realpath(box))) end, debug.traceback)
  assert(vim.fn.delete(box, "rf") == 0)
  assert(ok, err)
  print("backend_switch: persistence, worktree scope, rollback and JVM handover passed")
  return
end

local phase, box = arg[1], assert(arg[2])
assert(vim.env.XDG_STATE_HOME == box .. "/state" and vim.env.HOME == box, "expected sandbox")
vim.opt.runtimepath:prepend(config)
local main, linked = box .. "/main tree", box .. "/linked tree"
local prefs = require("editor.language.preferences")

local function equal(label, actual, expected)
  assert(vim.deep_equal(expected, actual),
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local function preference(lang, root, name, scope)
  equal(lang .. " preference in " .. root, { prefs.get(lang, root) }, { name, scope })
end

local function open(root, name, filetype)
  local buf = vim.fn.bufadd(root .. "/" .. name)
  vim.fn.bufload(buf)
  vim.bo[buf].filetype = filetype
  return buf
end

local function client_names(clients)
  local names = vim.tbl_map(function(c) return c.name end, clients)
  table.sort(names)
  return names
end

local function attached(buf, ...)
  equal(vim.api.nvim_buf_get_name(buf), client_names(vim.lsp.get_clients({ bufnr = buf })), { ... })
end

local queries = {}
local hold_initialization, initializing = nil, {}
local function transport(name, root)
  return function(dispatch)
    local id, closed = 0, false
    local function close()
      if closed then return end
      closed = true
      vim.schedule(function() dispatch.on_exit(0, 0) end)
    end
    return {
      request = function(method, params, receive, ack)
        id = id + 1
        local request = id
        vim.schedule(function()
          if ack then ack(request) end
          local result
          if method == "initialize" then result = { capabilities = { workspaceSymbolProvider = true } }
          elseif method == "workspace/symbol" then
            queries[#queries + 1] = { name, root, params.query }
            result = {}
          end
          if method == "initialize" and hold_initialization == name then
            initializing[#initializing + 1] = function()
              if not closed then receive(nil, result, request) end
            end
          else
            receive(nil, result, request)
          end
        end)
        return true, request
      end,
      notify = function(method)
        if method == "exit" then close() end
        return true
      end,
      terminate = close,
      is_closing = function() return closed end,
    }
  end
end

local function switch(lang, name, scope, root, expected)
  local calls, outcome, reason, changes = 0
  require("editor.language.backends").switch(lang, name, scope, root, function(ok, message, affected)
    calls, outcome, reason, changes = calls + 1, ok, message, affected
  end)
  local label = ("%s -> %s (%s)"):format(lang, name, scope)
  assert(vim.wait(10000, function() return calls > 0 end), "timeout: " .. label)
  equal(label .. ": callbacks", calls, 1)
  equal(label .. ": " .. tostring(reason), outcome, expected)
  if not expected then equal(label .. ": failed handover changes", changes or {}, {}) end
  return changes
end

-- Exercise the analysis capability from a README buffer and a source buffer.
local function project_query(root, expected, buf)
  buf = buf or open(root, "README.md", "markdown")
  queries = {}
  local operation = require("editor.analysis").query({ kind = "workspace_symbols", buf = buf, text = "fixture" })
  assert(vim.wait(3000, function() return operation:snapshot().phase == "completed" end), "symbol query timeout")
  equal("project query failures", operation:snapshot().errors, {})
  local names = {}
  for _, q in ipairs(queries) do
    equal("worktree receiving workspace/symbol", q[2], root)
    equal("symbol query", q[3], "fixture")
    names[#names + 1] = q[1]
  end
  table.sort(names)
  equal("project query recipients: " .. root, names, expected)
end

local function start(name, buf, root, attach)
  return assert(vim.lsp.start({ name = name, root_dir = root, cmd = transport(name, root) },
    { bufnr = buf, attach = attach }))
end

local failed_starts, asynchronous_starts = 0, 0
local asynchronous_launch = false
local function scenarios()
  if phase == "verify" then
    preference("java", main, shared, "global")
    preference("java", linked, shared, "global")
    preference("kotlin", main, shared, "global")
    return
  end
  local java = open(main, "One.java", "java")
  local another = open(main, "Two.java", "java")
  local kotlin = open(main, "One.kt", "kotlin")
  local other = open(linked, "One.java", "java")
  if phase == "write" then
    preference("java", main, "auto", "auto")
    asynchronous_launch = true
    equal("same effective selection reports an empty handover", switch("java", shared, "global", main, true), {})
    asynchronous_launch = false
    equal("asynchronous definitions initialize both worktrees", asynchronous_starts, 2)
    switch("kotlin", shared, "global", main, true)
    attached(java, shared)
    attached(another, shared)
    attached(other, shared)
    attached(kotlin, shared)
    local owner = vim.lsp.get_clients({ bufnr = kotlin })[1].id
    equal("Java and Kotlin share a client", vim.lsp.get_clients({ bufnr = java })[1].id, owner)
    hold_initialization = "jdtls"
    local completed, success
    require("editor.language.backends").switch("java", "jdtls", "worktree", main, function(ok)
      completed, success = true, ok
    end)
    assert(vim.wait(3000, function() return #initializing > 0 end))
    assert(not completed, "handover waits for initialization")
    attached(java, shared)
    preference("java", main, shared, "global")
    hold_initialization = nil
    for _, ready in ipairs(initializing) do ready() end
    initializing = {}
    assert(vim.wait(3000, function() return completed end) and success, "initialized candidate commits handover")
    attached(java, "jdtls")
    attached(another, "jdtls")
    attached(other, shared)
    attached(kotlin, shared)
    equal("Kotlin retained its original client", vim.lsp.get_clients({ bufnr = kotlin })[1].id, owner)
    -- A stale, yet responsive client in the same worktree must also be filtered.
    local stale = start("kotlin_lsp", kotlin, main, false)
    assert(vim.wait(3000, function() return vim.lsp.get_client_by_id(stale).initialized end))
    project_query(main, { shared, "jdtls" })
    project_query(linked, { shared })
    project_query(main, { "jdtls" }, java)
    -- Changing the global default must leave the explicit worktree choice intact.
    equal("global changes include the inherited worktree", switch("java", "jdtls", "global", linked, true), {
      { repo = linked, root = linked, language = "java", before = shared, after = "jdtls" },
    })
    attached(other, "jdtls")
    switch("java", shared, "global", linked, true)
    attached(java, "jdtls")
    attached(another, "jdtls")
    attached(other, shared)
    preference("java", main, "jdtls", "worktree")
    return
  end
  assert(phase == "reopen")
  preference("java", main, "jdtls", "worktree")
  preference("java", linked, shared, "global")
  preference("kotlin", main, shared, "global")
  for _, buf in ipairs({ java, another, kotlin, other }) do
    require("editor.language.backends").attach(buf)
    assert(vim.wait(3000, function() return #vim.lsp.get_clients({ bufnr = buf }) == 1 end))
  end
  attached(java, "jdtls")
  attached(another, "jdtls")
  attached(other, shared)
  attached(kotlin, shared)
  local owner = vim.lsp.get_clients({ bufnr = kotlin })[1].id
  switch("kotlin", "kotlin_language_server", "worktree", main, false)
  switch("kotlin", "kotlin_lsp", "worktree", main, false)
  equal("failed candidate reached LSP startup", failed_starts, 1)
  preference("kotlin", main, shared, "global")
  attached(kotlin, shared)
  equal("failed switch preserved original client", vim.lsp.get_clients({ bufnr = kotlin })[1].id, owner)
  switch("java", "inherit", "worktree", main, true)
  preference("java", main, shared, "global")
  attached(java, shared)
  attached(another, shared)
  attached(kotlin, shared)
  attached(other, shared)
  project_query(main, { shared })

  local backends = require("editor.language.backends")
  local warm_root = main .. "/warm-module"
  vim.fn.mkdir(warm_root, "p")
  local marker = warm_root .. "/pom.xml"
  vim.fn.writefile({ "<project/>" }, marker)
  local function sync(roots)
    backends.sync({ worktree = main, roots = roots })
  end
  local java_root = { kind = "jvm", root = warm_root, path = marker }
  local kotlin_root = { kind = "kotlin", root = warm_root, path = marker }
  sync({ java_root, kotlin_root })
  local function warm_client()
    for _, c in ipairs(vim.lsp.get_clients({ name = shared, _uninitialized = true })) do
      if c.config.root_dir == warm_root then return c end
    end
  end
  assert(vim.wait(3000, function() local c = warm_client(); return c and c.initialized end))
  local warmed = warm_client()
  local marker_buf = vim.fn.bufadd(marker)
  vim.fn.bufload(marker_buf)
  vim.bo[marker_buf].filetype = "kotlin"
  assert(vim.lsp.buf_attach_client(marker_buf, warmed.id), "router-style attachment to a warm marker")
  sync({ kotlin_root })
  assert(not warmed:is_stopped(), "Kotlin retains the shared warm client")
  sync({})
  assert(vim.wait(3000, function() return warmed:is_stopped() end), "removed root releases warm client")
  sync({ java_root })
  assert(vim.wait(3000, function() local c = warm_client(); return c and c.initialized end))
  warmed = warm_client()
  warmed:stop(true)
  assert(vim.wait(3000, function() return warmed:is_stopped() end))
  sync({ java_root })
  assert(vim.wait(3000, function()
    local c = warm_client()
    return c and c.initialized and c.id ~= warmed.id
  end), "refresh retries an exited warm client")
  sync({})

  vim.lsp.config("lua_ls", { cmd = transport("lua_ls", warm_root), root_dir = warm_root, filetypes = { "lua" } })
  local function sync_single(roots)
    backends.sync({ worktree = main, roots = roots })
  end
  sync_single({ { kind = "lua_ls", root = warm_root, path = marker } })
  assert(vim.wait(3000, function() return #vim.lsp.get_clients({ name = "lua_ls" }) == 1 end))
  local single = vim.lsp.get_clients({ name = "lua_ls" })[1]
  sync_single({ { kind = "lua_ls", root = warm_root, path = marker } })
  equal("refresh reuses the single-server warm client", #vim.lsp.get_clients({ name = "lua_ls" }), 1)
  equal("single-server initialization uses its backend definition", vim.lsp.is_enabled("lua_ls"), true)
  sync_single({})
  assert(vim.wait(3000, function() return single:is_stopped() end), "removed single-server root releases its lease")

  local pending_root
  vim.lsp.config("lua_ls", { root_dir = function(_, ready) pending_root = ready end })
  sync_single({ { kind = "lua_ls", root = warm_root, path = marker } })
  assert(pending_root, "native roots use callback-based resolution")
  sync_single({})
  pending_root(warm_root)
  assert(vim.wait(3000, function() return #vim.lsp.get_clients({ name = "lua_ls", _uninitialized = true }) == 0 end))
  equal("expired native root callback preserves an empty lease set",
    #vim.lsp.get_clients({ name = "lua_ls", _uninitialized = true }), 0)

  vim.bo[marker_buf].filetype = "xml"
  for _, demand in ipairs({ "exclusive", "shared", "document" }) do
    switch("java", "jdtls", "global", main, true)
    sync({ java_root })
    hold_initialization = shared
    local completed, success
    backends.switch("java", shared, "global", main, function(ok) completed, success = true, ok end)
    assert(vim.wait(3000, function() return warm_client() ~= nil and #initializing > 0 end))
    local candidate = warm_client()
    assert(not candidate.initialized, "candidate remains in initialization")
    local document
    if demand == "document" then
      document = open(warm_root, "Kept.kt", "kotlin")
      vim.bo[document].buflisted = true
      assert(vim.lsp.buf_attach_client(document, candidate.id))
    end
    sync(demand == "shared" and { kotlin_root } or {})
    if demand == "exclusive" then
      assert(vim.wait(3000, function() return candidate:is_stopped() end),
        "deleted root releases its exclusive staged client before initialization")
    end
    hold_initialization = nil
    for _, ready in ipairs(initializing) do ready() end
    initializing = {}
    assert(vim.wait(3000, function() return completed end) and success, "switch completes after snapshot removal")
    if demand ~= "exclusive" then
      assert(not candidate:is_stopped(), demand .. " retains the staged client")
    end
    if document then vim.api.nvim_buf_delete(document, { force = true }) end
    sync({})
    candidate:stop(true)
  end
end

local function install_fixture()
  for name, definition in pairs(require("editor.language.catalog").definitions) do
    definition.binary = function()
      if name == shared or name == "jdtls" or name == "kotlin_lsp" or name == "lua_ls" then return "fixture:" .. name end
    end
    if definition.lifecycle == "managed" then
      definition.prepare = function(_, _, root)
        return { name = name, root_dir = root, cmd = transport(name, root) }
      end
      definition.start = function(_, prepared, buf, attach)
        if asynchronous_launch and definition.async_start then
          asynchronous_starts = asynchronous_starts + 1
          vim.defer_fn(function() vim.lsp.start(prepared, { bufnr = buf, attach = attach }) end, 20)
          return
        end
        if name == "kotlin_lsp" then
          -- Spawn a candidate that exits before completing LSP initialization.
          failed_starts = failed_starts + 1
          prepared.cmd = { "/bin/sh", "-c", "exit 1" }
        end
        return vim.lsp.start(prepared, { bufnr = buf, attach = attach })
      end
    end
  end
end

install_fixture()
scenarios()
