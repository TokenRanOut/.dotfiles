local M = {}
local api = vim.api
local i18n = require("editor.i18n")
local context = require("editor.actions.context")
local scopes, bridges = {}, {}
local configured = false

local function entries(buf, mode)
  scopes[buf] = scopes[buf] or {}
  scopes[buf][mode] = scopes[buf][mode] or {}
  return scopes[buf][mode]
end

local function reference(definition, mode)
  return { id = definition.id, action = true, mode = mode, scope = definition.buf }
end

local function handler(definition, mode, execute)
  if definition.rhs and not definition.when then return definition.rhs end
  return function()
    local ctx = context.capture()
    ctx.source = "key"
    return execute(reference(definition, mode), ctx, { inline = true })
  end
end

local function map_index(buf, mode)
  local actual = {}
  local maps = buf == 0 and api.nvim_get_keymap(mode) or api.nvim_buf_get_keymap(buf, mode)
  for _, map in ipairs(maps) do
    local alt = map.lhsrawalt
    if alt and not actual[alt] then actual[alt] = map end
    actual[map.lhsraw] = map
  end
  return actual
end

local function mapping_at(buf, mode, lhs, actual)
  local function raw_lhs() return vim.fn.maparg(lhs, mode, mode:sub(-1) == "a", true).lhsraw end
  local raw
  if buf == 0 then raw = raw_lhs() else raw = api.nvim_buf_call(buf, raw_lhs) end
  return actual[raw] or actual[vim.keycode(lhs)]
end

local function options(definition)
  local opts = vim.tbl_extend("force", {}, definition.options)
  if definition.rhs and definition.when then opts.expr = true end
  return opts
end

local function install(entry, mode, lhs, refreshing_owned)
  local definition = entry.definition
  local opts = options(definition)
  opts.desc = i18n.text(definition.en, definition.zh)
  if refreshing_owned then opts.unique = false end
  vim.keymap.set(mode, lhs, entry.handler, opts)
end

local function remove(buf, mode, lhs)
  vim.keymap.del(mode, lhs, buf ~= 0 and { buffer = buf } or {})
end

local function restore(buf, mode, previous)
  if previous.rhs == "" and not previous.callback then
    previous = vim.tbl_extend("force", previous, { rhs = "<Nop>" })
  end
  local abbreviation = previous.abbr == 1
  local map_mode = abbreviation and mode:sub(1, -2) or mode
  local function apply() vim.fn.mapset(map_mode, abbreviation, previous) end
  if buf == 0 then apply() else api.nvim_buf_call(buf, apply) end
end

local function remember(changes, mode, lhs, actual)
  local raw = vim.keycode(lhs)
  local snapshots = {}
  for key, map in pairs(actual) do
    -- 同时保存原始形态和简化形态，例如 <C-I> 与 <Tab>。
    if key == map.lhsraw and vim.keycode(map.lhs) == raw then snapshots[key] = map end
  end
  local change = { mode = mode, lhs = lhs, snapshots = snapshots }
  changes[#changes + 1] = change
  return change
end

local function stage(definition, mode, lhs, execute, changes, staged)
  local buf = definition.buf
  local actual = map_index(buf, mode)
  local previous = mapping_at(buf, mode, lhs, actual)
  local change = remember(changes, mode, lhs, actual)
  if definition.options.unique and previous and not staged[previous.lhsraw] then
    local maps = scopes[buf] and scopes[buf][mode]
    local old_entry = maps and maps[previous.lhsraw]
    if M.owns(old_entry, previous) and old_entry.definition.id == definition.id then
      -- 移除同一动作的旧映射，再由 Neovim 检查其余 unique 冲突。
      remove(buf, mode, previous.lhs)
    end
  end
  local entry = { definition = definition, handler = handler(definition, mode, execute) }
  install(entry, mode, lhs)
  change.installed = true
  entry.installed = mapping_at(buf, mode, lhs, map_index(buf, mode))
  staged[entry.installed.lhsraw] = entry
end

local function remove_previous(definition, replacements, changes)
  local buf = definition.buf
  for mode, maps in pairs(scopes[buf] or {}) do
    local actual = map_index(buf, mode)
    for raw, entry in pairs(maps) do
      local current = actual[raw]
      if entry.definition.id == definition.id and not (replacements[mode] and replacements[mode][raw])
        and M.owns(entry, current) then
        remember(changes, mode, current.lhs, actual)
        remove(buf, mode, current.lhs)
        actual = map_index(buf, mode)
      end
    end
  end
end

local function rollback(buf, changes)
  for i = #changes, 1, -1 do
    local change = changes[i]
    if change.installed then remove(buf, change.mode, change.lhs) end
    local actual = map_index(buf, change.mode)
    for raw, previous in pairs(change.snapshots) do
      if not vim.deep_equal(previous, actual[raw]) then restore(buf, change.mode, previous) end
    end
  end
end

function M.install(definition, execute, install_command)
  local buf = definition.buf
  local changes, replacements = {}, {}
  local ok, err = pcall(function()
    for _, mode in ipairs(definition.modes) do
      local staged = {}
      replacements[mode] = staged
      for _, lhs in ipairs(definition.keys) do
        stage(definition, mode, lhs, execute, changes, staged)
      end
    end
    remove_previous(definition, replacements, changes)
    install_command()
  end)
  if not ok then
    rollback(buf, changes)
    error(err, 0)
  end
  for _, maps in pairs(scopes[buf] or {}) do
    for raw, entry in pairs(maps) do
      if entry.definition.id == definition.id then maps[raw] = nil end
    end
  end
  for mode, maps in pairs(replacements) do
    for raw, entry in pairs(maps) do entries(buf, mode)[raw] = entry end
  end
end

function M.replay(definition, ctx, execute, synchronous)
  local mode = ctx.keymode
  local key = ("<Plug>(EA.%s.%d.%s)"):format(vim.fn.sha256(definition.id):sub(1, 16), definition.buf, mode)
  local raw = vim.keycode(key)
  local bridge = bridges[key] or { pending = {}, buf = definition.buf }
  local current = map_index(definition.buf, mode)[raw]
  if not bridge.entry or bridge.entry.definition ~= definition or not M.owns(bridge.entry, current) then
    assert(not current or M.owns(bridge.entry, current), "The action's private shortcut was replaced")
    local rhs = definition.rhs
    if definition.run or definition.when then
      rhs = function()
        local execution = table.remove(bridge.pending)
        return execute(reference(definition, mode), execution, { inline = true })
      end
    end
    local opts = options(definition)
    if current then opts.unique = false end
    vim.keymap.set(mode, key, rhs, opts)
    bridge.entry = { definition = definition, installed = map_index(definition.buf, mode)[raw] }
    bridges[key] = bridge
  end
  if definition.run or definition.when then bridge.pending[#bridge.pending + 1] = ctx end
  context.replay(raw, ctx, true, synchronous)
end

-- 动作列表内部使用的只读映射记录。
function M.entries(buf, mode)
  return { maps = scopes[buf] and scopes[buf][mode] }
end

function M.owns(entry, map)
  local installed = entry and entry.installed
  if not installed or not map then return false end
  return map.lhsraw == installed.lhsraw and map.callback == installed.callback and map.rhs == installed.rhs
    and map.desc == installed.desc
    and map.expr == installed.expr and map.noremap == installed.noremap and map.silent == installed.silent
    and map.nowait == installed.nowait and map.replace_keycodes == installed.replace_keycodes and map.script == installed.script
    and map.sid == installed.sid
end

function M.setup()
  if configured then return end
  configured = true
  local group = api.nvim_create_augroup("EditorBindings", { clear = true })
  api.nvim_create_autocmd("BufWipeout", {
    group = group, callback = function(ev)
      scopes[ev.buf] = nil
      for key, bridge in pairs(bridges) do
        if bridge.buf == ev.buf then bridges[key] = nil end
      end
    end,
  })
  api.nvim_create_autocmd("User", {
    group = group, pattern = "EditorLanguageChanged",
    callback = function()
      for buf, modes in pairs(scopes) do
        if buf == 0 or api.nvim_buf_is_valid(buf) then
          for mode, maps in pairs(modes) do
            local actual = map_index(buf, mode)
            for raw, entry in pairs(maps) do
              local current = actual[raw]
              if M.owns(entry, current) then
                install(entry, mode, current.lhs, true)
                entry.installed = map_index(buf, mode)[raw]
              end
            end
          end
        end
      end
    end,
  })
end

return M
