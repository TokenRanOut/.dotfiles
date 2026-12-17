-- Run with: nvim -u NONE -i NONE -n -l tests/project_discovery.lua
local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local context = require("editor.project.context")
local discovery = require("editor.project.discovery")
local box, cwd = vim.fn.tempname(), vim.fn.getcwd()
vim.fn.mkdir(box, "p")
box = context.normalize(box)
assert(vim.system({ "git", "init", "-q", box }):wait().code == 0)
local snapshots = {}
local system = vim.system
local function await(count)
  assert(vim.wait(3000, function() return #snapshots >= count and not discovery.scanning("global") end),
    "完成项目发现")
  return snapshots[#snapshots]
end
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(box .. "/" .. path), "p")
  vim.fn.writefile(lines, box .. "/" .. path)
end
local ok, err = xpcall(function()
  api.nvim_set_current_dir(box)
  write("pom.xml", {
    "<modules><module>app</module>",
    "<!-- <module>standalone</module> -->",
    "<!--",
    "<module>standalone</module>",
    "--></modules>",
  })
  write("app/pom.xml", { "<project/>" })
  write("standalone/pom.xml", { "<project/>" })
  discovery.setup(function(snapshot) snapshots[#snapshots + 1] = snapshot end)
  local snapshot = await(1)
  assert(#snapshot.roots == 2, "聚合模块与独立构建各有根")
  local roots = {}
  for _, entry in ipairs(snapshot.roots) do roots[entry.root] = true end
  assert(roots[box] and roots[box .. "/standalone"], "发现快照仅按实际模块聚合构建根")
  local buf = vim.fn.bufadd(box .. "/app/Main.java")
  assert(context.build_root(buf) == box, "构建根遵循 Maven 模块关系")
  write("python/pyproject.toml", { "[project]" })
  api.nvim_exec_autocmds("BufWritePost", { buffer = vim.fn.bufadd(box .. "/python/pyproject.toml") })
  snapshot = await(2)
  assert(#snapshot.roots == 3 and vim.list_contains(snapshot.kinds, "python"), "构建文件保存触发动态发现")
  vim.fn.delete(box .. "/standalone/pom.xml")
  discovery.refresh(box)
  snapshot = await(3)
  assert(#snapshot.roots == 2, "完整快照移除已删除根")
  vim.system = function(_, _, callback)
    vim.schedule(function() callback({ code = 1, stdout = "" }) end)
  end
  discovery.refresh(box)
  assert(vim.wait(1000, function() return not discovery.scanning("global") end))
  assert(#snapshots == 3, "扫描失败保留上次成功快照")
  vim.system = system
  api.nvim_exec_autocmds("BufEnter", { buffer = 0 })
  await(4)
  local attempts = 0
  discovery.setup(function(snapshot)
    attempts = attempts + 1
    if attempts == 1 then error("retry fixture") end
    snapshots[#snapshots + 1] = snapshot
  end)
  local notify = vim.notify
  vim.notify = function() end
  assert(vim.wait(3000, function() return attempts == 1 and not discovery.scanning("global") end))
  api.nvim_exec_autocmds("BufEnter", { buffer = 0 })
  await(5)
  vim.notify = notify
  assert(attempts == 2, "运行时回调失败后可重试")
  write("go/go.mod", { "module example.test/project" })
  package.loaded["auto-session"] = {
    auto_save_session = function() end,
    session_exists_for_cwd = function() return false end,
    restore_session = function() return false end,
  }
  local scans = 0
  vim.system = function(cmd, ...)
    if cmd[4] == "ls-files" then scans = scans + 1 end
    return system(cmd, ...)
  end
  assert(require("editor.workspace").open(box .. "/go"))
  snapshot = await(6)
  vim.system = system
  assert(scans == 1, "打开项目由 DirChanged 触发一次扫描")
  assert(vim.list_contains(snapshot.kinds, "gopls"), "进入目录重新发现外部新增构建")
  write("renamed/pom.xml", { "<project/>" })
  discovery.refresh(box)
  snapshot = await(7)
  local before_rename = #snapshot.roots
  local renamed = vim.fn.bufadd(box .. "/renamed/pom.xml")
  vim.fn.bufload(renamed)
  assert(vim.uv.fs_rename(box .. "/renamed/pom.xml", box .. "/renamed/pom.backup"))
  api.nvim_buf_set_name(renamed, box .. "/renamed/pom.backup")
  snapshot = await(8)
  assert(#snapshot.roots == before_rename - 1, "构建标记改名后按原身份刷新并释放根")
end, debug.traceback)
vim.system = system
api.nvim_del_augroup_by_name("EditorGitWorkspace")
api.nvim_set_current_dir(cwd)
vim.fn.delete(box, "rf")
assert(ok, err)
print("project_discovery: build roots, refresh, removal and retries passed")
