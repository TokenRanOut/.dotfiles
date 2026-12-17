local M = {}

function M.confirm_switch()
  local modified = {}
  for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buffer].modified then
      if vim.bo[buffer].buftype ~= "" or vim.api.nvim_buf_get_name(buffer) == "" then
        vim.notify("Save or close unnamed and special buffers before switching workspaces", vim.log.levels.WARN)
        return false
      end
      modified[#modified + 1] = buffer
    end
  end
  if #modified == 0 then
    return true
  end
  if vim.fn.confirm("Save modified files before switching workspaces?", "&Save all\n&Cancel", 2) ~= 1 then
    return false
  end
  for _, buffer in ipairs(modified) do
    local ok, err = pcall(vim.api.nvim_buf_call, buffer, function() vim.cmd("write") end)
    if not ok then
      vim.notify(err, vim.log.levels.ERROR)
      return false
    end
  end
  return true
end

function M.open(command)
  if M.confirm_switch() then
    vim.cmd(command)
  end
end

function M.projects()
  if not M.confirm_switch() then
    return
  end
  vim.ui.select(require("project").get_recent_projects(), {
    prompt = "Recent projects",
    format_item = function(entry) return entry.path end,
  }, function(entry)
    if entry then
      require("project").set_pwd({ dir = entry.path, method = "manual" })
    end
  end)
end

function M.record_project()
  local cwd = vim.fn.getcwd()
  if cwd == vim.fn.expand("~") or cwd == "/" then
    return
  end
  require("project").set_pwd({ dir = cwd, method = "manual" })
end

function M.close_git_diff()
  local tabs = vim.api.nvim_list_tabpages()
  for index = #tabs, 1, -1 do
    local tab = tabs[index]
    if vim.t[tab].git_diff then
      vim.cmd("tabclose " .. vim.api.nvim_tabpage_get_number(tab))
    end
  end
end

function M.start_empty(is_startup)
  if is_startup then
    return
  end
  vim.cmd("silent tabonly")
  vim.cmd("silent only")
  for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buffer].buflisted and vim.bo[buffer].buftype == "" then
      vim.api.nvim_buf_delete(buffer, {})
    end
  end
  M.record_project()
end

return M
