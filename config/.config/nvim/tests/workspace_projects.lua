-- Run with: nvim -u NONE -i NONE -n -l tests/workspace_projects.lua
local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))

local cwd = vim.fn.getcwd()
local box = vim.fn.tempname()
assert(vim.fn.mkdir(box .. "/first", "p") == 1)
assert(vim.fn.mkdir(box .. "/second", "p") == 1)
box = assert(vim.uv.fs_realpath(box))
local first, second = box .. "/first", box .. "/second"
local saves, restores, warnings = 0, 0, 0
local restored, exists = false, false
package.loaded.editor = { root = function() return vim.fn.getcwd() end }
package.loaded["auto-session"] = {
  auto_save_session = function() saves = saves + 1 end,
  restore_session = function()
    restores = restores + 1
    return restored
  end,
  session_exists_for_cwd = function() return exists end,
}
vim.notify = function() warnings = warnings + 1 end
vim.ui.input = function(_, callback) callback(second) end
local projects = require("editor.integrations.workspace_projects")
local preserve = projects.options().preserve_buffer_on_restore

local function draft(kind, listed, named, content)
  local buf = api.nvim_create_buf(listed, kind == "scratch")
  if kind ~= "scratch" then vim.bo[buf].buftype = kind end
  if named then api.nvim_buf_set_name(buf, first .. "/draft-" .. buf) end
  api.nvim_buf_set_lines(buf, 0, -1, false, content or { "user draft" })
  return buf
end

local function blocked(buf)
  local before = { saves, restores, warnings }
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  projects.open_directory()
  assert(vim.fn.getcwd() == first, "保留当前项目目录")
  assert(saves == before[1] and restores == before[2], "保护资源时保持会话原状")
  assert(warnings == before[3] + 1, "显示处理资源的提示")
  assert(api.nvim_buf_is_loaded(buf), "保留缓冲区")
  assert(vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), lines), "保留用户原文")
end

local job
local ok, err = xpcall(function()
  api.nvim_set_current_dir(first)
  local workspace = require("editor.workspace")
  local buffers = require("editor.workspace.buffers")
  local unnamed = draft("", false, false)
  vim.bo[unnamed].modified = false
  assert(preserve(unnamed) and not buffers.saved(), "未命名草稿按内容保护")
  blocked(unnamed)
  api.nvim_buf_delete(unnamed, { force = true })
  -- 使用实际 Neovim 缓冲区验证 modified 和批量删除行为。
  for _, kind in ipairs({ "scratch", "nofile", "nowrite", "prompt" }) do
    local probe = draft(kind, false, true)
    assert(not vim.bo[probe].modified, kind .. " 以内容表达草稿状态")
    vim.cmd("%bdelete")
    assert(not api.nvim_buf_is_loaded(probe), "%bdelete 卸载具名 unlisted 草稿")

    for _, listed in ipairs({ false, true }) do
      for _, named in ipairs({ false, true }) do
        local buf = draft(kind, listed, named)
        assert(preserve(buf) and not buffers.saved(), kind .. " 草稿参与会话保存和恢复保护")
        blocked(buf)
        api.nvim_buf_delete(buf, { force = true })
      end
    end
  end

  local modified = draft("", false, true)
  assert(vim.bo[modified].modified and preserve(modified), "普通文档保护未保存编辑")
  blocked(modified)
  api.nvim_buf_delete(modified, { force = true })

  local tool = draft("nowrite", false, true)
  vim.bo[tool].filetype = "qf"
  vim.bo[tool].buftype = "quickfix"
  vim.bo[tool].modified = true
  assert(preserve(tool), "可恢复工具视图中的未保存编辑同样受保护")
  blocked(tool)
  vim.bo[tool].modified = false
  assert(not preserve(tool), "干净的工具视图允许重建")

  local terminal = api.nvim_create_buf(false, false)
  api.nvim_set_current_buf(terminal)
  job = vim.fn.jobstart({ "/bin/sh", "-c", "read answer" }, { term = true })
  assert(job > 0, "启动测试终端")
  vim.bo[terminal].filetype = "snacks_terminal"
  assert(preserve(terminal), "运行终端独立于工具 filetype 判断")
  blocked(terminal)
  vim.fn.jobstop(job)
  assert(vim.wait(2000, function() return vim.fn.jobwait({ job }, 0)[1] ~= -1 end), "等待终端结束")
  assert(not preserve(terminal), "已结束终端允许关闭")

  local empty = draft("nofile", false, true, { "" })
  local view = draft("nofile", false, true)
  vim.bo[view].filetype = "snacks_picker_list"
  local log = draft("nofile", false, true, { "Build complete" })
  vim.bo[log].filetype = "intellij-build-log"
  assert(not preserve(log) and buffers.saved(), "隐藏的 IntelliJ 构建日志允许保存与切换")
  local readonly = draft("nofile", false, true)
  vim.bo[readonly].modifiable = false
  assert(not preserve(empty) and not preserve(view) and not preserve(readonly), "空草稿与工具视图允许切换")
  local before = { saves, restores, warnings }
  projects.open_directory()
  assert(vim.fn.getcwd() == second, "无会话时进入目标目录")
  assert(saves == before[1] + 1 and restores == before[2] + 1, "正常切换保存并尝试恢复会话")
  assert(warnings == before[3], "正常切换直接完成")
  for _, buf in ipairs({ tool, terminal, empty, view, readonly, log }) do
    assert(not api.nvim_buf_is_loaded(buf), "正常切换清理旧资源")
  end

  api.nvim_set_current_dir(first)
  exists = true
  vim.fn.mkdir(second .. "/.git")
  local external = api.nvim_create_buf(true, false)
  api.nvim_buf_set_name(external, second .. "/external.lua")
  api.nvim_set_current_buf(external)
  assert(require("editor.project.context").worktree(0) == second, "当前文件属于项目 B")
  assert(require("editor.project.context").session_directory() == first, "会话目录仍属于项目 A")
  local opened, reason = workspace.open(second)
  assert(not opened and reason and api.nvim_get_current_buf() == external, "已有会话恢复失败时提示并保留现场")
  assert(vim.fn.getcwd() == first, "原文档仍在时恢复原项目目录以便重试")
  local session = require("auto-session")
  local restore = session.restore_session
  session.restore_session = function()
    vim.cmd.enew()
    error("partial restore")
  end
  opened, reason = workspace.open(second)
  assert(not opened and reason:find("partial restore", 1, true) and vim.fn.getcwd() == second
    and api.nvim_buf_is_loaded(external), "恢复抛错后保留部分恢复现场与异常原因")
  session.restore_session = restore
  api.nvim_set_current_buf(external)
  api.nvim_set_current_dir(first)
  vim.cmd.tcd({ args = { second }, magic = { file = false } })
  restored = true
  before = { saves, restores }
  projects.open_directory()
  assert(vim.fn.getcwd() == second, "已有会话时进入目标目录")
  assert(saves == before[1] + 1 and restores == before[2] + 1, "A 会话打开 B 文件后切换 B 仍保存并恢复")
end, debug.traceback)

if job and vim.fn.jobwait({ job }, 0)[1] == -1 then vim.fn.jobstop(job) end
api.nvim_set_current_dir(cwd)
assert(vim.fn.delete(box, "rf") == 0)
assert(ok, err)
print("workspace_projects: draft protection and project switching passed")
