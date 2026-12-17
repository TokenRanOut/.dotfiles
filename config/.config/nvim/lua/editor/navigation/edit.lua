local M = {}
local api = vim.api

local function file_window(win)
  return win and win ~= 0 and api.nvim_win_is_valid(win) and api.nvim_win_get_config(win).relative == ""
    and vim.bo[api.nvim_win_get_buf(win)].buftype == "" and not vim.wo[win].winfixbuf
end

local function destination(source, target)
  if not source.panel then return source.win end
  if source.list and file_window(source.list.owner) then return source.list.owner end
  local windows = api.nvim_tabpage_list_wins(source.tab)
  local previous = vim.fn.win_getid(vim.fn.winnr("#"))
  table.insert(windows, 1, previous)
  for _, win in ipairs(windows) do
    if file_window(win) and target.resource.buf == api.nvim_win_get_buf(win) then return win end
  end
  for _, win in ipairs(windows) do
    if file_window(win) then return win end
  end
end

local function split(side)
  if side == "tab" then vim.cmd("tab split")
  elseif side == "split" then vim.cmd("rightbelow split")
  else vim.cmd("rightbelow vsplit") end
end

local function quickfix(source, opts)
  local list = source.list
  if not opts.side then
    vim.cmd.normal({ vim.keycode("<CR>"), bang = true })
    return true
  end
  local win = list.owner ~= 0 and list.owner or vim.fn.win_getid(vim.fn.winnr("#"))
  if file_window(win) then
    api.nvim_set_current_win(win)
    split(opts.side)
    vim.cmd((list.owner ~= 0 and "ll " or "cc ") .. list.index)
  else
    vim.cmd.normal({ vim.keycode("<C-w><CR>"), bang = true, mods = { vertical = true, split = "belowright" } })
  end
  return true
end

function M.open(target, source, opts)
  if source.list and target.location.quickfix then return quickfix(source, opts) end
  local win = destination(source, target)
  if win then api.nvim_set_current_win(win) end
  vim.cmd("normal! m'")
  if opts.side or not win then split(opts.side) end
  local resource = target.resource
  local buf = resource.buf
  if not buf or not api.nvim_buf_is_valid(buf) then
    buf = resource.uri and vim.uri_to_bufnr(resource.uri) or vim.fn.bufadd(resource.path)
  end
  vim.fn.bufload(buf)
  api.nvim_win_set_buf(0, buf)
  vim.bo[buf].buflisted = true
  return require("editor.navigation").place(target)
end

return M
