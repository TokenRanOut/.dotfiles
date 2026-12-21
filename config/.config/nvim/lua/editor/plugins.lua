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

local function git(dir, ...)
  local result = vim.system({ "git", ... }, {
    cwd = dir, text = true, env = { GIT_TERMINAL_PROMPT = "0" },
  }):wait(900000)
  assert(result.code == 0 and result.signal == 0, dir .. ": git " .. (...) .. " failed: " .. result.stderr)
  return vim.trim(result.stdout)
end

local function checkout(dir, commit)
  if git(dir, "rev-parse", "--disambiguate=" .. commit) == "" then
    git(dir, "fetch", "origin", commit)
  end
  git(dir, "checkout", "--detach", "--no-overwrite-ignore", commit)
  assert(git(dir, "rev-parse", "HEAD") == commit, "Wrong commit: " .. dir)
end

local function build(dir)
  vim.opt.runtimepath:prepend(dir)
  assert(require("nvim-treesitter").update():wait(900000), "TSUpdate failed")
  vim.opt.runtimepath:remove(dir)
end

local function clone(plugin)
  vim.fn.mkdir(root, "p")
  local tmp = assert(vim.uv.fs_mkdtemp(root .. "/.install-XXXXXX"))
  local ok, err = pcall(function()
    git(tmp, "clone", "--filter=blob:none", "--no-checkout", "https://github.com/" .. plugin.repo .. ".git", ".")
    checkout(tmp, plugin.commit)
    if plugin.build then build(tmp) end
    assert(vim.uv.fs_rename(tmp, plugin.dir))
  end)
  if not ok then
    vim.fn.delete(tmp, "rf")
    error(plugin.repo .. ": " .. err)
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

-- Keep lazy.setup out of -l: it starts the editor and can rewrite the lockfile.
function M.bootstrap(mode)
  assert(mode == "install" or mode == "sync", "Expected install or sync")
  local plugins = locked_plugins(M.features())
  for _, plugin in ipairs(plugins) do
    local dir = plugin.dir
    local stat = vim.uv.fs_lstat(dir)
    if stat then
      assert(stat.type == "directory" and vim.uv.fs_stat(dir .. "/.git"), "Invalid plugin directory: " .. dir)
      local head = git(dir, "rev-parse", "HEAD")
      if mode == "sync" and (head ~= plugin.commit or plugin.build) then
        assert(git(dir, "status", "--porcelain", "--untracked-files=all") == "", "Local changes: " .. dir)
        plugin.update = head ~= plugin.commit
      end
    else
      plugin.missing = true
    end
  end
  for _, plugin in ipairs(plugins) do
    local dir = plugin.dir
    if plugin.missing then
      clone(plugin)
    elseif mode == "sync" then
      if plugin.update then checkout(dir, plugin.commit) end
      if plugin.build then build(dir) end
    end
  end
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
    install = { missing = true, colorscheme = { "graphite" } }, ui = { border = "rounded" },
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
