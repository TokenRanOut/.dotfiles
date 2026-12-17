-- Run with: nvim -u NONE -i NONE -n -l tests/project_context.lua
local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local context = require("editor.project.context")
local cwd, box = vim.fn.getcwd(), vim.fn.tempname()
vim.fn.mkdir(box .. "/repo/app", "p")
box = context.normalize(box)
vim.fn.mkdir(box .. "/repo/.git")
local ok, err = xpcall(function()
  vim.cmd.args({ args = { box .. "/repo/app/source.lua" }, magic = { file = false } })
  context.startup_directory()
  assert(context.session_directory() == box .. "/repo", "显式文件启动选取 worktree")
  assert(vim.fn.argc() == 1, "显式文件保留参数列表")
  vim.cmd.args({ args = { box .. "/repo/app" }, magic = { file = false } })
  context.startup_directory()
  assert(context.session_directory() == box .. "/repo/app", "显式目录启动保留子目录会话")
  assert(vim.fn.argc() == 0 and vim.bo.buftype == "" and vim.fn.isdirectory(api.nvim_buf_get_name(0)) == 0,
    "单目录启动准备普通编辑窗口")
  local buf = vim.fn.bufadd(box .. "/repo/app/source.lua")
  assert(context.worktree(buf) == box .. "/repo", "worktree 与会话子目录独立")
  vim.fn.writefile({ "<project/>" }, box .. "/repo/app/pom.xml")
  for _, comment in ipairs({
    "<!-- <module>app</module> -->",
    "<!--\n<module>app</module>\n-->",
  }) do
    vim.fn.writefile(vim.split("<modules>" .. comment .. "</modules>", "\n"), box .. "/repo/pom.xml")
    assert(context.build_root(buf) == box .. "/repo/app", "注释中的模块保留独立构建根")
  end
  vim.fn.writefile({
    "<modules><!-- <module>other</module> --><module> app </module></modules>",
  }, box .. "/repo/pom.xml")
  assert(context.build_root(buf) == box .. "/repo", "实际模块仍提升至聚合构建根")
  vim.cmd.tcd({ args = { box .. "/repo" }, magic = { file = false } })
  assert(vim.fn.getcwd() == box .. "/repo" and context.session_directory() == box .. "/repo/app",
    "标签页局部目录保留全局会话身份")
  vim.cmd.lcd({ args = { box }, magic = { file = false } })
  assert(context.session_directory() == box .. "/repo/app", "窗口局部目录保留全局会话身份")
end, debug.traceback)
api.nvim_set_current_dir(cwd)
vim.fn.delete(box, "rf")
assert(ok, err)
print("project_context: startup directory, explicit files and session identity passed")
