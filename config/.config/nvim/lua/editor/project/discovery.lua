local M = {}
local api = vim.api
local context = require("editor.project.context")
local repositories = {}
local publish
local markers = {
  ["pom.xml"] = "jvm", ["settings.gradle"] = "jvm", ["settings.gradle.kts"] = "jvm",
  ["build.gradle"] = "jvm", ["build.gradle.kts"] = "jvm",
  ["go.work"] = "gopls", ["go.mod"] = "gopls", ["Cargo.toml"] = "rust_analyzer",
  ["tsconfig.json"] = "ts_ls", ["jsconfig.json"] = "ts_ls", ["package.json"] = "ts_ls",
  ["compile_commands.json"] = "clangd", ["compile_flags.txt"] = "clangd", ["CMakeLists.txt"] = "clangd",
  [".luarc.json"] = "lua_ls", [".luarc.jsonc"] = "lua_ls", ["build.zig"] = "zls",
}

for _, name in ipairs(context.python_markers) do markers[name] = "python" end

local function collect(repo, output)
  local roots, seen, kinds = {}, {}, {}
  local function add(kind, root, path)
    local key = kind .. "\0" .. root
    if seen[key] then return end
    seen[key], kinds[kind] = true, true
    roots[#roots + 1] = { kind = kind, root = root, path = path }
  end
  local files = vim.split(output, "\0", { trimempty = true })
  table.sort(files)
  for _, rel in ipairs(files) do
    local path = vim.fs.joinpath(repo, rel)
    local dir, name = vim.fs.dirname(path), vim.fs.basename(path)
    if vim.fn.filereadable(path) == 1 and context.worktree_at(dir) == repo then
      local kind = markers[name]
      if kind then
        local root = kind == "jvm" and (context.jvm_build(dir, repo) or dir) or dir
        if kind == "gopls" then
          local workspace
          context.ancestors(dir, repo, function(parent)
            if not workspace and vim.fn.filereadable(vim.fs.joinpath(parent, "go.work")) == 1 then workspace = parent end
          end)
          root = workspace or dir
        end
        add(kind, root, path)
        if kind == "jvm" then
          local build = table.concat(vim.fn.readfile(path), "\n")
          if build:find("org.jetbrains.kotlin", 1, true) or build:find("kotlin%-maven%-plugin")
              or build:find("kotlin%s*%(") or build:find("['\"]kotlin[%w%-]*['\"]") then
            add("kotlin", root, path)
          end
        end
      elseif name:match("%.kts?$") and not name:match("%.gradle%.kts$") then
        add("kotlin", context.jvm_build(dir, repo) or repo, path)
      end
    end
  end
  return { worktree = repo, roots = roots, kinds = vim.fn.sort(vim.tbl_keys(kinds)) }
end

function M.snapshot(repo)
  local state = repositories[repo]
  return state and state.snapshot and vim.deepcopy(state.snapshot)
end

function M.kinds(repo)
  local snapshot = M.snapshot(repo)
  return snapshot and snapshot.kinds or {}
end

function M.scanning(scope, repo)
  for root, state in pairs(repositories) do
    if state.scanning and (scope == "global" or root == repo) then return true end
  end
  return false
end

function M.invalidate(repo)
  repo = repo or context.worktree(0)
  if not repo then return end
  repo = context.normalize(repo)
  local state = repositories[repo]
  if state then
    state.dirty = true
    if state.scanning then state.pending = true end
  end
end

function M.refresh(repo)
  repo = repo or context.worktree(0)
  if not repo then return end
  repo = context.normalize(repo)
  local state = repositories[repo] or { revision = 0 }
  repositories[repo] = state
  if state.scanning then state.pending = true; return end
  state.scanning, state.dirty = true, false
  local cmd = { "git", "-C", repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--" }
  for name in vim.spairs(markers) do cmd[#cmd + 1] = ":(glob)**/" .. name end
  vim.list_extend(cmd, { ":(glob)**/*.kt", ":(glob)**/*.kts" })
  local function complete(result)
    if repositories[repo] ~= state then return end
    state.scanning = false
    if state.pending then
      state.pending = false
      M.refresh(repo)
      return
    end
    if result.code ~= 0 then state.dirty = true; return end
    local ok, snapshot = pcall(collect, repo, result.stdout or "")
    if not ok then state.dirty = true; return end
    state.revision = state.revision + 1
    snapshot.revision = state.revision
    state.snapshot = snapshot
    if publish then
      local delivered, err = pcall(publish, vim.deepcopy(snapshot))
      if not delivered then
        state.dirty = true
        vim.notify(tostring(err), vim.log.levels.ERROR)
      end
    end
  end
  local ok = pcall(vim.system, cmd, {}, vim.schedule_wrap(complete))
  if not ok then state.scanning, state.dirty = false, true end
end

function M.ensure(repo)
  local state = repo and repositories[repo]
  if repo and (not state or state.dirty) and not (state and state.scanning) then M.refresh(repo) end
end

function M.setup(on_snapshot)
  repositories, publish = {}, on_snapshot
  local renamed = {}
  local function enter() M.ensure(context.worktree(0)) end
  local function relevant(path)
    local name = vim.fs.basename(path)
    return markers[name] or name:match("%.kts?$")
  end
  local group = api.nvim_create_augroup("EditorGitWorkspace", { clear = true })
  api.nvim_create_autocmd({ "VimEnter", "BufEnter" }, { group = group, callback = enter })
  api.nvim_create_autocmd("DirChanged", { group = group, callback = function(ev)
    local repo = context.worktree_at(ev.file)
    if repo then M.invalidate(repo); M.refresh(repo) end
  end })
  api.nvim_create_autocmd("BufFilePre", { group = group, callback = function(ev)
    if relevant(api.nvim_buf_get_name(ev.buf)) then renamed[ev.buf] = context.worktree(ev.buf) end
  end })
  api.nvim_create_autocmd({ "BufWritePost", "BufFilePost" }, { group = group, callback = function(ev)
    local roots = {}
    if ev.event == "BufFilePost" then
      local previous = renamed[ev.buf]
      renamed[ev.buf] = nil
      if previous then roots[previous] = true end
    end
    if relevant(ev.file) then
      local repo = context.worktree(ev.buf)
      if repo then roots[repo] = true end
    end
    for repo in pairs(roots) do M.invalidate(repo); M.refresh(repo) end
  end })
  api.nvim_create_autocmd("BufWipeout", { group = group, callback = function(ev) renamed[ev.buf] = nil end })
  vim.schedule(enter)
end

return M
