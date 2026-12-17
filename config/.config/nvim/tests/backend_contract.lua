-- nvim -u NONE -i NONE -n -l tests/backend_contract.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local config = vim.fs.dirname(vim.fs.dirname(script))
if not arg[1] then
  local base = vim.env.TMPDIR or "/tmp"
  if vim.uv.fs_stat(base .. "/opencode") then base = base .. "/opencode" end
  local box = assert(vim.uv.fs_mkdtemp(base .. "/backend-contract-XXXXXX"))
  local result = vim.system({ vim.v.progpath, "-u", "NONE", "-i", "NONE", "-n", "-l", script, box }, {
    text = true, env = {
      HOME = box, XDG_STATE_HOME = box .. "/state", XDG_CONFIG_HOME = box .. "/config",
      XDG_DATA_HOME = box .. "/data", XDG_CACHE_HOME = box .. "/cache", NVIM_APPNAME = "backend-contract",
    },
  }):wait(30000)
  assert(vim.fn.delete(box, "rf") == 0)
  assert(result.code == 0, (result.stderr or "") .. (result.stdout or ""))
  print("backend_contract: native initialization, warm reuse, document retention and Rust readiness passed")
  return
end

local box = arg[1]
vim.opt.runtimepath:prepend(config)
package.loaded["blink.cmp"] = {
  get_lsp_capabilities = function()
    return { textDocument = { completion = { completionItem = { snippetSupport = true } } } }
  end,
}

local function transport()
  return function(dispatch)
    local id, closed = 0, false
    local function close()
      if closed then return end
      closed = true
      vim.schedule(function() dispatch.on_exit(0, 0) end)
    end
    return {
      request = function(method, _, receive, ack)
        id = id + 1
        local request = id
        vim.schedule(function()
          if ack then ack(request) end
          receive(nil, method == "initialize" and { capabilities = { workspaceSymbolProvider = true } } or nil, request)
        end)
        return true, request
      end,
      notify = function(method) if method == "exit" then close() end; return true end,
      terminate = close, is_closing = function() return closed end,
    }
  end
end

local catalog = require("editor.language.catalog")
local adapter = require("editor.language.adapter")
local backends = require("editor.language.backends")
local status = require("editor.language.status")
local root, rust = box .. "/project", box .. "/rust-analyzer"
vim.fn.mkdir(root, "p")
vim.fn.writefile({ "{}" }, root .. "/.luarc.json")
vim.fn.writefile({ "return {}" }, root .. "/main.lua")
local proxy = box .. "/rustup"
vim.fn.writefile({
  "#!/bin/sh",
  'case "$0" in',
  '  */rust-analyzer) printf x >> "$0.calls"; test -f "$0.ready" ;;',
  '  *) printf "rustup fixture 1.0\\n" ;;',
  "esac",
}, proxy)
assert(vim.uv.fs_chmod(proxy, 493))
assert(vim.uv.fs_symlink(proxy, rust))
vim.env.PATH = box .. ":" .. vim.env.PATH

local binaries = { lua_ls = "/usr/bin/true", rust_analyzer = rust }
for name, definition in pairs(catalog.definitions) do definition.binary = function() return binaries[name] end end
catalog.get("rust_analyzer").binary = require("editor.language.providers.native").binary
assert(adapter.binary("rust_analyzer") == rust, "binary discovery preserves the rustup proxy entry point")
assert(vim.system({ proxy, "--version" }, { text = true }):wait().stdout:find("rustup fixture", 1, true),
  "the proxy target has a separate successful version command")
local initialized = 0
vim.lsp.config("lua_ls", {
  filetypes = { "lua" }, cmd = transport(),
  root_dir = function(_, ready) ready(root) end,
  on_init = function() initialized = initialized + 1 end,
})
vim.lsp.config("rust_analyzer", { filetypes = { "rust" }, cmd = transport(), root_dir = root })

local function sync(roots)
  backends.sync({ worktree = root, roots = roots })
end

local function client(name)
  for _, candidate in ipairs(vim.lsp.get_clients({ name = name, _uninitialized = true })) do
    if not candidate:is_stopped() then return candidate end
  end
end

local function ready(name)
  assert(vim.wait(3000, function() local c = client(name); return c and c.initialized end), name .. " initialization")
  return client(name)
end

adapter.setup()
assert(vim.lsp.is_enabled("lua_ls"), "native setup uses the backend definition")
assert(vim.fn.filereadable(rust .. ".calls") == 0, "deferred readiness starts on language demand")
status.startup_error("lua_ls", "Fixture startup failure", root)
local lua_root = { kind = "lua_ls", root = root, path = root .. "/.luarc.json" }
sync({ lua_root })
local lua = ready("lua_ls")
assert(initialized == 1, "existing initialization callback runs once")
assert(status.get("lua_ls", root) == nil, "warm initialization clears its startup status")
assert(lua.config.capabilities.textDocument.completion.completionItem.snippetSupport, "shared capabilities reach native startup")
status.startup_error(lua, "Failure after initialization")
sync({ lua_root })
assert(status.get("lua_ls", root) == "Failure after initialization", "reuse preserves later failures")
assert(client("lua_ls").id == lua.id and #vim.lsp.get_clients({ name = "lua_ls" }) == 1, "warm refresh reuses its client")
local child = root .. "/module"
vim.fn.mkdir(child, "p")
vim.fn.writefile({ "{}" }, child .. "/.luarc.json")
local child_root = { kind = "lua_ls", root = child, path = child .. "/.luarc.json" }
sync({ lua_root, child_root })
assert(#vim.lsp.get_clients({ name = "lua_ls" }) == 1, "native roots can share one resolved workspace")
sync({ child_root })
assert(client("lua_ls").id == lua.id, "a remaining native lease retains the shared client")

local document = vim.fn.bufadd(root .. "/main.lua")
vim.fn.bufload(document)
vim.bo[document].buflisted = true
vim.bo[document].filetype = "lua"
backends.attach(document)
assert(vim.wait(3000, function() return vim.lsp.buf_is_attached(document, lua.id) end), "native lifecycle attaches the warm client")
assert(backends.current(document).id == lua.id, "selection and runtime share the single backend")
assert(status.get("lua_ls", root) == "Failure after initialization", "attachment preserves later failures")
sync({})
assert(not lua:is_stopped(), "an open document retains its warm client")
vim.api.nvim_buf_delete(document, { force = true })
lua:stop()
assert(vim.wait(3000, function() return client("lua_ls") == nil end))

vim.lsp.config("lua_ls", {
  root_dir = function(_, resolved)
    vim.uv.fs_stat(root, function(err)
      assert(err == nil)
      resolved(root)
    end)
  end,
})
sync({ lua_root })
local asynchronous = ready("lua_ls")
sync({})
assert(vim.wait(3000, function() return asynchronous:is_stopped() end),
  "asynchronous root resolution uses the native lifecycle: " .. vim.inspect(asynchronous.attached_buffers))

local checks = {}
for _ = 1, 2 do adapter.enable("rust_analyzer", function(ok) checks[#checks + 1] = ok end) end
assert(vim.wait(3000, function() return #checks == 2 end))
assert(checks[1] == false and checks[2] == false, "proxy validation reports the missing component")
assert(vim.fn.readfile(rust .. ".calls")[1] == "x", "concurrent native demands share a readiness probe")
assert(not vim.lsp.is_enabled("rust_analyzer"), "native activation requires successful readiness")
local candidate = backends.candidates("rust")[1]
assert(candidate.available == false and candidate.reason:find("component", 1, true), "candidate display reports runtime readiness")
local launched, reason = pcall(adapter.start_backend, "rust_analyzer", vim.fn.bufadd(root .. "/main.rs"), root, false)
assert(not launched and tostring(reason):find("component", 1, true), "startup enforces the displayed readiness contract")

local rust_root = { kind = "rust_analyzer", root = root, path = root .. "/Cargo.toml" }
sync({ rust_root })
assert(vim.wait(3000, function() return status.get("rust_analyzer", root) ~= nil end))
assert(vim.fn.readfile(rust .. ".calls")[1] == "xx", "workspace refresh retries readiness")
local select, notify = vim.ui.select, vim.notify
local notices = {}
vim.bo.filetype = "rust"
vim.ui.select = function(rows, _, choose)
  assert(rows[1].name == "rust_analyzer")
  choose(rows[1])
end
vim.notify = function(message, level) notices[#notices + 1] = { message, level } end
local menu = require("editor.language.switcher")
menu.open()
assert(vim.wait(3000, function() return #notices == 1 end))
assert(notices[1][2] == vim.log.levels.WARN and notices[1][1]:find("component", 1, true))
vim.fn.writefile({}, rust .. ".ready")
menu.open()
assert(vim.wait(3000, function() return #notices == 2 end))
assert(notices[2][2] == vim.log.levels.INFO and vim.lsp.is_enabled("rust_analyzer"))
vim.ui.select, vim.notify = select, notify
vim.bo.filetype = ""
sync({ rust_root })
local analyzer = ready("rust_analyzer")
assert(vim.fn.readfile(rust .. ".calls")[1] == "xxxx", "menu retries readiness after each failed probe")
assert(status.get("rust_analyzer", root) == nil, "new client initialization clears the failed probe")
assert(backends.candidates("rust")[1].available, "successful readiness restores availability")
sync({})
assert(vim.wait(3000, function() return analyzer:is_stopped() end), "removed demand releases the native warm lease")
