local M = {}

function M.workspace()
  local cwd = vim.fn.getcwd(-1, -1)
  local name = vim.fs.basename(cwd)
  return (name == "" and cwd or name) .. " · "
end

function M.diff_side()
  if not vim.t.git_diff then
    return ""
  end

  local name = vim.api.nvim_buf_get_name(0)
  if name:match("^gitsigns://") then
    return "Index · "
  elseif name ~= "" and vim.bo.buftype == "" then
    return "Working Tree · "
  end
  return ""
end

function M.setup()
  local default = vim.api.nvim_get_option_info2("statusline", {}).default
  local prefix = "%{v:lua.require'config.statusline'.diff_side()}"
    .. "%.24(%{v:lua.require'config.statusline'.workspace()}%)"
  vim.go.rulerformat = "%l,%c%V %P"
  vim.go.statusline = prefix .. default:gsub("^%%<%%f", "%%<%%t")
end

return M
