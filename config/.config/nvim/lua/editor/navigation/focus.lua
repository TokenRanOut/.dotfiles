local M = {}
local api = vim.api

local function position()
  return { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(), view = vim.fn.winsaveview() }
end

local function is_visible(pos)
  return api.nvim_win_is_valid(pos.win) and api.nvim_win_get_buf(pos.win) == pos.buf
end

local function previous_jump()
  local jumps, index = unpack(vim.fn.getjumplist())
  return jumps[index] or false, jumps[index + 1]
end

local function list_id(pos)
  if vim.bo[pos.buf].filetype ~= "qf" then return end
  local loclist = vim.fn.getwininfo(pos.win)[1].loclist == 1
  return loclist and vim.fn.getloclist(pos.win, { id = 0 }).id or vim.fn.getqflist({ id = 0 }).id
end

local function focus(pos)
  api.nvim_set_current_win(pos.win)
  vim.fn.winrestview(pos.view)
end

function M.traverse(back)
  local link = vim.w[back and "editor_result_back" or "editor_result_forward"]
  local previous, at = previous_jump()
  if link and vim.v.count == 0 and is_visible(link.list) and is_visible(link.file)
    and api.nvim_get_current_win() == (back and link.file.win or link.list.win)
    and list_id(link.list) == link.list_id and (not back or vim.deep_equal(previous, link.before)
      or (at and at.bufnr == link.file.buf and at.lnum == link.file.view.lnum)) then
    if back then
      link.file.view = vim.fn.winsaveview()
      vim.w[link.list.win].editor_result_forward = link
      focus(link.list)
    else
      focus(link.file)
    end
    return true
  end
end

local function bind(key, back)
  if vim.fn.maparg(key, "n") ~= "" then return end
  local navigation = require("editor.navigation")
  vim.keymap.set("n", key, back and navigation.back or navigation.forward, { buffer = true, silent = true })
end

-- jumplist 属于窗口。只为仍打开的结果窗与源码窗记一对位置。
function M.begin(source)
  local list = { win = source.win, buf = source.buf, view = vim.deepcopy(source.view) }
  bind("<C-i>", false)
  return function()
    local file = position()
    if file.win == list.win or not is_visible(list) then return end
    vim.w[list.win].editor_result_forward = nil
    vim.w[file.win].editor_result_back = { list = list, file = file, before = previous_jump(), list_id = list_id(list) }
    bind("<C-o>", true)
  end
end

return M
