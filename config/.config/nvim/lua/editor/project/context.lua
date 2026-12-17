local M = {}
local api = vim.api
M.python_markers = { "pyproject.toml", "pyrightconfig.json", "setup.py", "setup.cfg", "requirements.txt", "Pipfile" }

function M.normalize(path)
  path = vim.fs.abspath(path)
  return vim.uv.fs_realpath(path) or vim.fs.normalize(path)
end

function M.session_directory()
  return M.normalize(vim.fn.getcwd(-1, -1))
end

function M.directory(buf)
  buf = buf or 0
  local name = api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" and not name:find("://", 1, true) then
    return M.normalize(vim.fn.isdirectory(name) == 1 and name or vim.fs.dirname(name))
  end
  return M.session_directory()
end

function M.worktree_at(dir)
  local root = vim.fs.root(dir, ".git")
  return root and M.normalize(root)
end

function M.worktree(buf)
  return M.worktree_at(M.directory(buf))
end

function M.root(buf)
  return M.worktree(buf) or M.session_directory()
end

local function readable(dir, name)
  return vim.fn.filereadable(vim.fs.joinpath(dir, name)) == 1
end

function M.ancestors(dir, repo, visit)
  while dir and vim.fs.relpath(repo, dir) do
    visit(dir)
    if dir == repo then break end
    dir = vim.fs.dirname(dir)
  end
end

function M.jvm_build(dir, repo)
  local maven, gradle, settings
  M.ancestors(dir, repo, function(parent)
    if readable(parent, "pom.xml") then
      if not maven then
        maven = parent
      else
        -- Promote only modules explicitly owned by the parent build.
        local pom = table.concat(vim.fn.readfile(vim.fs.joinpath(parent, "pom.xml")), "\n")
        pom = pom:gsub("<!%-%-.-%-%->", "")
        for module in pom:gmatch("<module>%s*(.-)%s*</module>") do
          if M.normalize(vim.fs.joinpath(parent, module)) == maven then maven = parent; break end
        end
      end
    end
    if not settings and (readable(parent, "settings.gradle") or readable(parent, "settings.gradle.kts")) then settings = parent end
    if not gradle and (readable(parent, "build.gradle") or readable(parent, "build.gradle.kts")) then gradle = parent end
  end)
  gradle = settings or gradle
  if gradle and (not maven or #gradle > #maven) then return gradle end
  return maven
end

function M.build_root(buf)
  local dir = M.directory(buf)
  local repo = M.worktree_at(dir)
  return repo and M.jvm_build(dir, repo)
end

function M.startup_directory()
  local arg = vim.fn.argv(0)
  if type(arg) ~= "string" or arg == "" or arg == "-" or arg:find("://", 1, true) then return end
  local path = M.normalize(arg)
  if vim.fn.isdirectory(path) == 1 then
    api.nvim_set_current_dir(path)
    local name = api.nvim_buf_get_name(0)
    if vim.fn.argc() == 1 and name ~= "" and M.normalize(name) == path and not vim.bo.modified then
      vim.cmd("1argdelete")
      api.nvim_buf_delete(0, {})
    end
    return
  end
  local parent = vim.fs.dirname(path)
  local root = M.worktree_at(parent) or vim.fs.root(parent, {
    "go.work", "go.mod", "pyproject.toml", "Cargo.toml", "package.json",
    "settings.gradle", "settings.gradle.kts", "pom.xml",
  }) or parent
  if vim.fn.isdirectory(root) == 1 then api.nvim_set_current_dir(root) end
end

return M
