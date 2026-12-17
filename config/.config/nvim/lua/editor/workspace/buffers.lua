local M = {}
local api = vim.api
local text = require("editor.i18n").text

local function tool(buf)
  return vim.list_contains(require("editor.integrations.workspace_ui").tool_filetypes, vim.bo[buf].filetype)
end

-- Only an untouched startup/project buffer is disposable. :new and Space wn
-- create real documents, even before their first edit.
function M.mark_placeholder()
  if vim.bo.buftype == "" and api.nvim_buf_get_name(0) == "" and not vim.bo.modified
    and api.nvim_buf_line_count(0) == 1 and api.nvim_get_current_line() == "" then
    vim.b.editor_placeholder_tick = api.nvim_buf_get_changedtick(0)
  end
end

local function edited(buf)
  local bo = vim.bo[buf]
  if bo.modified and (bo.buftype == "" or bo.buftype == "quickfix" or not tool(buf)) then return true end
  local draft = bo.buftype == "nofile" or bo.buftype == "nowrite" or bo.buftype == "prompt"
    or (bo.buftype == "" and api.nvim_buf_get_name(buf) == "")
  return draft and bo.modifiable and not tool(buf)
    and (api.nvim_buf_line_count(buf) > 1 or api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= "")
end

function M.preserve(buf)
  if not api.nvim_buf_is_loaded(buf) then return false end
  local bo = vim.bo[buf]
  if bo.buftype == "terminal" then
    local job = vim.b[buf].terminal_job_id
    return job ~= nil and vim.fn.jobwait({ job }, 0)[1] == -1
  end
  return edited(buf)
end

function M.exit_companions()
  if vim.t.editor_workspace_review or #api.nvim_list_tabpages() > 1 or vim.bo.buftype ~= ""
    or tool(api.nvim_get_current_buf()) or api.nvim_win_get_config(0).relative ~= "" then return end
  local companions = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if win ~= api.nvim_get_current_win() and api.nvim_win_get_config(win).relative == "" then
      local buf = api.nvim_win_get_buf(win)
      local placeholder = vim.b[buf].editor_placeholder_tick == api.nvim_buf_get_changedtick(buf)
        and api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == ""
      if not (placeholder or tool(buf)) or M.preserve(buf) then return end
      companions[#companions + 1] = win
    end
  end
  if #companions > 0 then return companions end
end

function M.can_switch()
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if M.preserve(buf) then
      local reason = text("Save your edits, save or close drafts, and finish running terminals before switching projects.",
        "请先保存修改、保存或关闭草稿，并结束正在运行的终端，再切换项目。")
      vim.notify(reason, vim.log.levels.WARN)
      return false, reason
    end
  end
  return true
end

function M.saved()
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and edited(buf) then return false end
  end
  return true
end

function M.document_windows()
  return vim.tbl_filter(function(win)
    local buf = api.nvim_win_get_buf(win)
    local name = api.nvim_buf_get_name(buf)
    return api.nvim_win_get_config(win).relative == "" and vim.bo[buf].buftype == ""
      and not tool(buf) and name ~= "" and vim.fn.isdirectory(name) == 0
  end, api.nvim_list_wins())
end

function M.session_ready()
  return M.saved() and #M.document_windows() > 0
end

-- Named tool buffers stay visible while the session records source documents.
function M.session_hooks()
  local saved, windows, documents = {}, {}, {}
  local function restore()
    for buf, before in pairs(saved) do
      if api.nvim_buf_is_valid(buf) then
        vim.bo[buf].buftype, vim.bo[buf].buflisted = before.type, before.listed
      end
    end
    for win, before in pairs(windows) do
      if api.nvim_win_is_valid(win) then
        for name, value in pairs(before) do vim.wo[win][name] = value end
      end
    end
    for buf, modifiable in pairs(documents) do
      if api.nvim_buf_is_valid(buf) then vim.bo[buf].modifiable = modifiable end
    end
    saved, windows, documents = {}, {}, {}
  end
  local function prepare()
    for _, buf in ipairs(api.nvim_list_bufs()) do
      local bo = vim.bo[buf]
      if api.nvim_buf_is_loaded(buf) and (bo.buftype == "quickfix" or bo.buftype == "nowrite" or tool(buf))
        and (bo.buftype == "" or bo.buftype == "nowrite" or bo.buftype == "quickfix") then
        saved[buf] = { type = bo.buftype, listed = bo.buflisted }
        bo.buftype, bo.buflisted = "nofile", false
      end
    end
    for _, tab in ipairs(api.nvim_list_tabpages()) do
      if vim.t[tab].editor_workspace_review then
        for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
          local buf = api.nvim_win_get_buf(win)
          if vim.bo[buf].buftype == "" then
            if documents[buf] == nil then documents[buf] = vim.bo[buf].modifiable end
            vim.bo[buf].modifiable = true
            windows[win] = {}
            for _, name in ipairs({ "diff", "scrollbind", "cursorbind", "winfixbuf" }) do
              windows[win][name] = vim.wo[win][name]
              vim.wo[win][name] = false
            end
          end
        end
      end
    end
    if next(saved) or next(windows) then vim.schedule(restore) end
  end
  return prepare, restore
end

return M
