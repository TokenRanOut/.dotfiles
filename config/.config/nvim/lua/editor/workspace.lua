local M = {}
local api = vim.api
local context = require("editor.project.context")
local buffers = require("editor.workspace.buffers")
local text = require("editor.i18n").text

function M.current(buf)
  buf = buf and buf ~= 0 and buf or api.nvim_get_current_buf()
  local worktree = context.worktree(buf)
  return {
    buf = buf, session_directory = context.session_directory(),
    worktree = worktree, build_root = context.build_root(buf),
    discovery = worktree and require("editor.project.discovery").snapshot(worktree) or nil,
  }
end

function M.refresh(buf)
  local project = M.current(buf)
  if project.worktree then require("editor.project.discovery").refresh(project.worktree) end
  return project
end

function M.open(path)
  local dir = context.normalize(path)
  if vim.fn.isdirectory(dir) ~= 1 then
    local reason = text("Choose an existing project directory: ", "请选择现有项目目录：") .. path
    vim.notify(reason, vim.log.levels.WARN)
    return false, reason
  end
  local previous = context.session_directory()
  if dir == previous then return true, M.current() end
  local allowed, reason = buffers.can_switch()
  if not allowed then return false, reason end

  local sessions = require("editor.integrations.workspace_projects")
  sessions.save(true)
  local source = api.nvim_get_current_buf()
  api.nvim_set_current_dir(dir)
  local status, err = sessions.restore()
  if status == "failed" then
    -- A failed source may already have replaced the layout. Keep partial restores in their own directory.
    if api.nvim_get_current_buf() == source then api.nvim_set_current_dir(previous) end
    local message = text("Failed to restore project session: ", "项目会话恢复失败：") .. dir
    if err then message = message .. "\n" .. tostring(err) end
    vim.notify(message, vim.log.levels.ERROR)
    return false, message
  end
  if status == "missing" then
    vim.cmd("%bdelete")
    buffers.mark_placeholder()
  end
  return true, M.current()
end

function M.save()
  if buffers.session_ready() then return require("editor.integrations.workspace_projects").save(false) end
  local reason = text("Save edits and drafts, then open a document.",
    "请先保存修改和草稿，并打开文档。")
  vim.notify(reason, vim.log.levels.WARN)
  return false, reason
end

function M.recent()
  if buffers.can_switch() then require("editor.integrations.workspace_projects").search_sessions() end
end

return M
