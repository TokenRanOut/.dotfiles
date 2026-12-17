local M = {}
local api = vim.api
local tabs = {}
local configured = false
local changing = false
local tools = require("editor.views.tools")
local adapters = { require("editor.views.reading"), tools }

local function provider(ref)
  for _, adapter in ipairs(adapters) do
    if adapter.kinds[ref.kind] then return adapter end
  end
  error("Unknown editor view: " .. tostring(ref.kind))
end

local function state()
  local tab = api.nvim_get_current_tabpage()
  tabs[tab] = tabs[tab] or { entries = {} }
  return tabs[tab]
end

local function reference(ref)
  local adapter = provider(ref)
  local normalized = adapter.normalize(vim.tbl_extend("force", {}, ref))
  return normalized, adapter
end

local function entry(ref, adapter)
  local own = state()
  local key = adapter.key(ref)
  own.entries[key] = own.entries[key] or {}
  return own.entries[key], own
end

local function remember(ref, adapter)
  local saved, own = entry(ref, adapter)
  if adapter.tools[ref.kind] then own.last = ref end
  return saved
end

local function snapshot(ref, adapter, win)
  local saved = remember(ref, adapter)
  saved.position = {
    buf = api.nvim_win_get_buf(win), view = api.nvim_win_call(win, vim.fn.winsaveview),
    width = api.nvim_win_get_width(win), height = api.nvim_win_get_height(win),
  }
end

function M.current(win)
  win = win or api.nvim_get_current_win()
  if not api.nvim_win_is_valid(win) or api.nvim_win_get_config(win).relative ~= "" then return end
  for _, adapter in ipairs(adapters) do
    local ref = adapter.current(win)
    if ref then return ref end
  end
end

function M.last()
  local ref = state().last
  return ref and vim.tbl_extend("force", {}, ref)
end

function M.visible(ref)
  local normalized, adapter = reference(ref)
  return adapter.find(normalized)
end

local function restore_position(saved, win)
  local pos = saved.position
  if not pos then return end
  api.nvim_win_set_height(win, pos.height)
  api.nvim_win_set_width(win, pos.width)
  if pos.buf == api.nvim_win_get_buf(win) then
    api.nvim_win_call(win, function() vim.fn.winrestview(pos.view) end)
  end
end

function M.show(ref, opts)
  M.setup()
  opts = opts or {}
  local origin = api.nvim_get_current_win()
  local current = M.current(origin)
  if current then snapshot(current, provider(current), origin) end
  local normalized, adapter = reference(ref)
  local win = adapter.find(normalized)
  local saved = remember(normalized, adapter)
  changing = true
  local ok, result = pcall(function()
    if not win or opts.section then
      local shown = adapter.show(normalized, opts)
      if shown == false then return false end
      normalized = shown or normalized
      saved = remember(normalized, adapter)
      local opened = adapter.find(normalized)
      if opened and not win then restore_position(saved, opened) end
      win = opened
    end
    if opts.focus ~= false and win then
      api.nvim_set_current_win(win)
    elseif opts.focus == false and api.nvim_win_is_valid(origin) then
      api.nvim_set_current_win(origin)
    end
    return normalized
  end)
  changing = false
  if not ok then error(result) end
  return result and vim.tbl_extend("force", {}, result)
end

function M.hide(ref)
  M.setup()
  -- A task preview and a separate output split can display the same buffer.
  local current = not ref and api.nvim_get_current_win()
  ref = ref or M.current()
  if not ref then return false end
  local normalized, adapter = reference(ref)
  local win = current or adapter.find(normalized)
  if not win then return false end
  snapshot(normalized, adapter, win)
  changing = true
  local ok, result = pcall(adapter.hide, normalized, win)
  changing = false
  if not ok then error(result) end
  return true
end

function M.restore(ref, opts)
  return M.show(ref or M.last() or { kind = "tasks" }, opts)
end

-- IntelliJ owns a shared log window and can focus it from another tab.
function M.show_intellij_build_log()
  return tools.show_build_log()
end

function M.toggle(ref, opts)
  opts = opts or {}
  if not ref then
    local current = M.current()
    if current and provider(current).tools[current.kind] then ref = current end
    ref = ref or M.last() or { kind = "tasks" }
  end
  local normalized, adapter = reference(ref)
  local win = adapter.find(normalized)
  if win and (opts.hide_visible or win == api.nvim_get_current_win()) then return M.hide(normalized) end
  return M.show(normalized, opts)
end

function M.setup()
  if configured then return end
  configured = true
  local group = api.nvim_create_augroup("EditorViews", { clear = true })
  api.nvim_create_autocmd({ "WinLeave", "BufWinLeave", "WinEnter", "BufWinEnter", "FileType" }, {
    group = group, callback = function()
      if changing then return end
      local ref = M.current()
      if ref then snapshot(ref, provider(ref), api.nvim_get_current_win()) end
    end,
  })
  api.nvim_create_autocmd("TabClosed", { group = group, callback = function()
    for tab in pairs(tabs) do
      if not api.nvim_tabpage_is_valid(tab) then tabs[tab] = nil end
    end
  end })
end

return M
