local M = {}
local pending

local function reading_quickfix()
  for _, win in ipairs(vim.fn.getwininfo()) do
    if win.quickfix == 1 and win.loclist == 0 then return true end
  end
  return false
end

function M.publish(title, items)
  if not items or #items == 0 then return end
  local list = { title = title, items = items, nr = "$" }
  -- The quickfix stack is shared by all tabs. Replacing a visible list also discards its selection.
  if reading_quickfix() then
    pending = list
  else
    pending = nil
    vim.fn.setqflist({}, " ", list)
  end
end

function M.open(title, items)
  if items then
    vim.fn.setqflist({}, " ", { title = title, items = items, nr = "$" })
  elseif pending then
    vim.fn.setqflist({}, " ", pending)
    pending = nil
  end
  return require("editor.views").show({ kind = "quickfix" })
end

return M
