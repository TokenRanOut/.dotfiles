local M = {}
local api = vim.api
local english = "com.apple.keylayout.ABC"

local function enabled()
  local setting = vim.g.editor_auto_input_source
  return setting ~= false and setting ~= 0
end

local function text_entry()
  local mode = api.nvim_get_mode().mode:sub(1, 1)
  if mode == "c" then
    local command = vim.fn.getcmdtype()
    return command == "/" or command == "?"
  end
  return mode == "t" or ((mode == "i" or mode == "R") and not vim.b.editor_symbol_input)
end

function M.setup()
  if vim.fn.has("mac") == 0 then return end
  local tool = vim.fn.exepath("macism")
  if tool == "" then return end

  local function source(id)
    local args = id and { tool, id } or { tool }
    local result = vim.system(args, { text = true }):wait(1500)
    if result.code == 0 then return vim.trim(result.stdout or "") end
  end

  local original, remembered, editing
  local focused = true
  local function sync(force)
    if not enabled() then
      remembered, editing = nil, nil
      return
    end
    if not focused or #api.nvim_list_uis() == 0 then return end
    local next_editing = text_entry()
    if not force and next_editing == editing then return end
    local current = source()
    if not current or current == "" then return end
    original = original or current
    remembered = remembered or current
    if editing and not next_editing then remembered = current end
    local target = next_editing and remembered or english
    if current ~= target and source(target) == nil then return end
    editing = next_editing
  end

  local group = api.nvim_create_augroup("EditorInputSource", { clear = true })
  api.nvim_create_autocmd("ModeChanged", { group = group, callback = function()
    -- Even an English-first prompt can have its input source changed manually.
    local event = vim.v.event
    sync(event.new_mode == "n" and event.old_mode:match("^[icR]") ~= nil)
  end })
  api.nvim_create_autocmd({ "BufEnter", "VimEnter" }, {
    group = group, callback = function() sync(false) end,
  })
  api.nvim_create_autocmd("FocusLost", { group = group, callback = function() focused = false end })
  api.nvim_create_autocmd("FocusGained", { group = group, callback = function()
    focused = true
    sync(true)
  end })
  api.nvim_create_autocmd("VimLeavePre", { group = group, callback = function()
    if enabled() and focused and original and source() ~= original then source(original) end
  end })
end

return M
