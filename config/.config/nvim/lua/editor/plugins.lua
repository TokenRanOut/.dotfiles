local M = {}
local root = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy")
local path = vim.fs.joinpath(root, "lazy.nvim")
local loaded = false

function M.features()
  local list = {}
  for _, name in ipairs({ "reading", "language", "workspace", "git", "tools" }) do
    list[#list + 1] = require("editor.features." .. name)
  end
  return list
end

local function lockfile()
  local source = assert(vim.api.nvim_get_runtime_file("lua/editor/plugins.lua", false)[1])
  return vim.fs.joinpath(vim.fn.fnamemodify(source, ":h:h:h"), "editor-lock.json")
end

local function transient(message)
  local lower = message:lower()
  for _, reason in ipairs({
    "curl 56 ", "curl 18 ", "curl 28 ", "curl 52 ", "curl 92 ", "gnutls recv error",
    "unexpected disconnect", "early eof", "connection reset", "connection timed out",
    "could not resolve host", "failed to connect", "http 429", "http 502", "http 503", "http 504",
    "returned error: 429", "returned error: 502", "returned error: 503", "returned error: 504",
  }) do
    if lower:find(reason, 1, true) then return true end
  end
end

local function progress(message)
  if #vim.api.nvim_list_uis() > 0 then return print(message) end
  io.stdout:write(message, "\n")
  io.stdout:flush()
end

local function git(dir, action, ...)
  -- Existing partial clones may still fetch missing objects during checkout.
  local network = action == "fetch" or action == "checkout"
  for attempt = 0, 3 do
    local cmd = { "git" }
    if attempt > 0 then vim.list_extend(cmd, { "-c", "http.version=HTTP/1.1" }) end
    vim.list_extend(cmd, { action, ... })
    local result = vim.system(cmd, {
      cwd = dir, text = true, env = { GIT_TERMINAL_PROMPT = "0", LC_ALL = "C" },
    }):wait(900000)
    if result.code == 0 and result.signal == 0 then return vim.trim(result.stdout) end
    local message = vim.trim(result.stderr or "")
    if message == "" then message = "exit " .. result.code end
    local reason = message:match("[^\n]*[Ee]rror:[^\n]*") or message:match("[^\n]*fatal:[^\n]*") or message
    if attempt == 3 or not network or not (transient(message) or result.code == 124) then
      error("git " .. action .. ": " .. reason, 0)
    end
    progress(("  Retry %d/3 (HTTP/1.1): %s"):format(attempt + 1, reason))
    vim.wait(1000 * 2 ^ attempt)
  end
end

local function checkout(dir, commit)
  if git(dir, "rev-parse", "--disambiguate=" .. commit) == "" then
    git(dir, "fetch", "--depth=1", "origin", commit)
  end
  git(dir, "checkout", "--detach", "--no-overwrite-ignore", commit)
  assert(git(dir, "rev-parse", "HEAD") == commit, "Wrong commit: " .. dir)
end

local function build(dir)
  vim.opt.runtimepath:prepend(dir)
  local ok, err = pcall(function()
    assert(require("nvim-treesitter").update():wait(900000), "TSUpdate failed")
  end)
  vim.opt.runtimepath:remove(dir)
  if not ok then error(err, 0) end
end

local function clone(plugin)
  vim.fn.mkdir(root, "p")
  local tmp = assert(vim.uv.fs_mkdtemp(root .. "/.install-XXXXXX"))
  local ok, err = pcall(function()
    git(tmp, "init", "--quiet")
    git(tmp, "remote", "add", "origin", "https://github.com/" .. plugin.repo .. ".git")
    checkout(tmp, plugin.commit)
    if plugin.build then build(tmp) end
    assert(vim.uv.fs_rename(tmp, plugin.dir))
  end)
  if not ok then
    vim.fn.delete(tmp, "rf")
    error(err, 0)
  end
end

local function locked_plugins(features)
  local lock = vim.json.decode(table.concat(vim.fn.readfile(lockfile()), "\n"))
  local plugins, seen = {}, {}
  local function add(spec)
    if type(spec) == "string" then spec = { spec } end
    local repo = spec[1]
    local name = spec.name or vim.fs.basename(repo)
    local commit = (lock[name] or {}).commit
    assert(type(commit) == "string" and #commit == 40 and commit:match("^%x+$"),
      "Missing or invalid commit in editor-lock.json: " .. name)
    if not seen[name] then
      seen[name] = { repo = repo, dir = vim.fs.joinpath(root, name), commit = commit:lower() }
      plugins[#plugins + 1] = seen[name]
    end
    assert(seen[name].repo == repo, "Conflicting plugin: " .. name)
    if spec.build then
      assert(spec.build == ":TSUpdate", "Unsupported build: " .. name)
      seen[name].build = spec.build
    end
    for _, dep in ipairs(spec.dependencies or {}) do add(dep) end
  end
  add("folke/lazy.nvim")
  for _, feature in ipairs(features) do
    for _, spec in ipairs(feature.plugins) do add(spec) end
  end
  return plugins, seen["lazy.nvim"]
end

local function apply(plugin, mode)
  local dir = plugin.dir
  local stat = vim.uv.fs_lstat(dir)
  if not stat then
    clone(plugin)
    return "Installed"
  end
  if stat.type ~= "directory" or not vim.uv.fs_stat(dir .. "/.git") then
    error("Invalid plugin directory: " .. dir, 0)
  end
  local update = git(dir, "rev-parse", "HEAD") ~= plugin.commit
  if mode == "install" or not (update or plugin.build) then return "Skipped" end
  if git(dir, "status", "--porcelain", "--untracked-files=all") ~= "" then
    error("Local changes: " .. dir, 0)
  end
  if update then checkout(dir, plugin.commit) end
  if plugin.build then build(dir) end
  return "Synced"
end

-- Keep lazy.setup out of -l: it starts the editor and can rewrite the lockfile.
function M.bootstrap(mode)
  assert(mode == "install" or mode == "sync", "Expected install or sync")
  local plugins = locked_plugins(M.features())
  local counts, failures = { Installed = 0, Synced = 0, Skipped = 0 }, {}
  for index, plugin in ipairs(plugins) do
    local label = ("[%02d/%d] %s"):format(index, #plugins, plugin.repo)
    progress(label)
    local ok, status = pcall(apply, plugin, mode)
    if ok then
      counts[status] = counts[status] + 1
      progress("  " .. status)
    else
      failures[#failures + 1] = plugin.repo .. ": " .. tostring(status)
      progress("  Failed: " .. tostring(status))
    end
  end
  progress(("Installed: %d  Synced: %d  Skipped: %d  Failed: %d"):format(
    counts.Installed, counts.Synced, counts.Skipped, #failures))
  if #failures > 0 then error(table.concat(failures, "\n"), 0) end
end

function M.available()
  return vim.uv.fs_stat(path .. "/lua/lazy/init.lua") ~= nil
end

function M.load(features)
  if loaded then return true end
  if not M.available() then return false end
  vim.opt.runtimepath:prepend(path)
  local specs = {}
  for _, feature in ipairs(features) do vim.list_extend(specs, feature.plugins) end
  require("lazy").setup({
    spec = specs, local_spec = false, concurrency = 5, git = { timeout = 900 },
    lockfile = lockfile(),
    checker = { enabled = false }, change_detection = { enabled = false }, rocks = { enabled = false },
    install = { missing = vim.g.editor_doctor ~= true, colorscheme = { "graphite" } }, ui = { border = "rounded" },
    performance = { rtp = { reset = false } },
  })
  loaded = true
  return true
end

function M.install(wait)
  local features = M.features()
  if not M.available() then
    local _, lazy = locked_plugins(features)
    local ok, err = pcall(clone, lazy)
    if not ok then vim.notify(err, vim.log.levels.ERROR); return end
  end
  M.load(features)
  require("lazy").install({ wait = wait, show = not wait, lockfile = true })
end

return M
