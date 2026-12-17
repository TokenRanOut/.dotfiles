local M = {}
local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "editor", "language-servers")
local saved = {}

local function path(lang, root)
  assert(lang:match("^[%w_+-]+$"), "Invalid language identifier")
  local scope = root and vim.fn.sha256(vim.uv.fs_realpath(root) or vim.fs.normalize(root)) or "global"
  return vim.fs.joinpath(dir, scope, lang)
end

local function read(lang, root)
  local key = path(lang, root)
  if saved[key] == nil then
    local ok, lines = pcall(vim.fn.readfile, key, "", 1)
    saved[key] = ok and lines[1] or false
  end
  return saved[key]
end

local function resolve(local_name, global_name)
  if local_name then return local_name, "worktree" end
  if global_name then return global_name, "global" end
  return "auto", "auto"
end

function M.get(lang, root)
  return resolve(root and read(lang, root), read(lang))
end

function M.preview(lang, root, scope, name)
  if scope == "worktree" then return resolve(name ~= "inherit" and name, read(lang)) end
  return resolve(root and read(lang, root), name)
end

function M.set(lang, root, scope, name)
  assert(scope == "global" or scope == "worktree" and root, "Expected a global or worktree scope")
  local file = path(lang, scope == "worktree" and root or nil)
  local tmp = file .. "." .. vim.fn.getpid()
  local ok, err = pcall(function()
    if name == "inherit" then
      if vim.uv.fs_stat(file) then assert(vim.uv.fs_unlink(file)) end
    else
      vim.fn.mkdir(vim.fs.dirname(file), "p")
      assert(vim.fn.writefile({ name }, tmp) == 0)
      assert(vim.uv.fs_rename(tmp, file))
    end
  end)
  if not ok then vim.uv.fs_unlink(tmp); return false, tostring(err) end
  saved[file] = name ~= "inherit" and name
  return true
end

return M
