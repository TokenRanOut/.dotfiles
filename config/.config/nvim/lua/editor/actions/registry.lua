local M = {}
local api = vim.api
local text = require("editor.i18n").text
local keymaps = require("editor.actions.keymaps")
local commands = require("editor.actions.commands")
local context = require("editor.actions.context")
local actions = require("editor.actions")

local function words(...)
  local result, seen = {}, {}
  local function add(value)
    if type(value) == "table" then
      for _, part in ipairs(value) do add(part) end
    elseif type(value) == "string" and value ~= "" and not seen[value] then
      seen[value], result[#result + 1] = true, value
    end
  end
  for i = 1, select("#", ...) do add(select(i, ...)) end
  return table.concat(result, " ")
end

local function labels(name, desc, ctx, ex)
  local en, zh, aliases = require("editor.action_catalog").labels(name, desc, ctx, ex)
  if desc and desc ~= "" and (not en or not zh) then
    local left, right = desc:match("^(.-)%s+/%s+(.+)$")
    en, zh = en or left or desc, zh or right
  end
  if ex and (not en or not zh) then
    local eng, chinese = require("editor.ex_labels").get(name)
    en, zh = en or eng, zh or chinese
  end
  return en or zh or name, zh or en or name, aliases
end

local function shortcut(raw)
  return vim.trim(vim.fn.keytrans(raw):gsub("<Space>", "Space "))
end

local function same_map(a, b)
  -- maparg().buffer 是标志；nvim_buf_get_keymap().buffer 在新版中是缓冲区编号。
  return b.lhsraw ~= nil and (a.buffer ~= 0) == (b.buffer ~= 0) and a.callback == b.callback and a.rhs == b.rhs
    and a.expr == b.expr and a.noremap == b.noremap
end

local function public(map)
  local lhs = vim.fn.keytrans(map.lhsraw):lower()
  return not lhs:match("^<plug>") and not lhs:match("^<snr>") and not lhs:match("^<script>")
    and not lhs:match("^<sid>") and not lhs:match("^<ignore>") and lhs:sub(1, 1) ~= "\128"
    and (map.callback or (map.rhs or "") ~= "") and (map.rhs or ""):lower() ~= "<nop>"
end

local function mapping(map, rank, mode, ctx)
  local raw = map.lhsraw
  local key = shortcut(raw)
  local command = commands.from_mapping(map.rhs)
  local name = vim.fn.keytrans(raw)
  local en, zh, aliases = labels(name, map.desc, ctx)
  if en == name and zh == name then
    local target = command or map.rhs
    if target and target ~= "" then en, zh, aliases = labels(target, nil, ctx, command ~= nil) end
  end
  return {
    id = ("map:%d:%s:%s"):format(map.buffer ~= 0 and ctx.buf or 0, mode, name),
    category = vim.startswith(en, "CodeDiff: ") and "git" or nil,
    en = en, zh = zh, shortcut = key, command = command, rank = rank, mode = mode, page = map.buffer ~= 0,
    keywords = words(aliases, map.lhs, command, map.rhs and map.rhs:match("^<Plug>.+")),
    handler = map.callback or map.rhs,
    when = function(execution)
      local current = api.nvim_win_call(execution.win, function()
        return vim.fn.maparg(vim.fn.keytrans(raw), mode, false, true)
      end)
      return same_map(map, current), text("This shortcut has changed. Reopen the action list.", "快捷键已变更，请重新打开动作列表。")
    end,
    run = function(execution) context.replay(raw, execution) end,
  }
end

local function defined(definition, mode, key)
  local command = definition.command
  if type(command) == "table" then command = command.name end
  local hint = definition.shortcut
  return {
    id = definition.id, action = true, scope = definition.buf, page = definition.buf ~= 0,
    en = definition.en, zh = definition.zh, keywords = words(definition.id, definition.keywords),
    rank = definition.buf ~= 0 and 1 or 2, mode = mode,
    shortcut = key or hint and vim.fn.maparg(hint, mode) == "" and hint or nil,
    when = definition.when, palette_order = definition.palette_order, category = definition.category,
    command = command or commands.from_mapping(definition.rhs), handler = definition.run or definition.rhs,
  }
end

local function editor_items(ctx, mode, add, page_only)
  local shadowed, local_actions = {}, {}
  for _, buf in ipairs(page_only and { ctx.buf } or { ctx.buf, 0 }) do
    local entries = keymaps.entries(buf, mode)
    local maps = buf ~= 0 and api.nvim_buf_get_keymap(buf, mode) or api.nvim_get_keymap(mode)
    local mapped = {}
    for _, map in ipairs(maps) do
      local raw, alt = map.lhsraw, map.lhsrawalt
      if not shadowed[raw] and not shadowed[alt] then
        local entry = entries.maps and (entries.maps[raw] or entries.maps[alt])
        if keymaps.owns(entry, map) then
          local definition = entry.definition
          add(defined(definition, mode, shortcut(raw)))
          mapped[definition.id] = true
        elseif public(map) then
          add(mapping(map, buf ~= 0 and 1 or 4, mode, ctx))
        end
      end
      shadowed[raw], shadowed[alt or raw] = true, true
    end
    for name, definition in pairs(actions.entries(buf, mode)) do
      if not local_actions[name] and not mapped[name] then add(defined(definition, mode)) end
      local_actions[name] = true
    end
  end
end

local function command_item(name, spec, ctx)
  local definition = commands.definition(name, spec, ctx.buf)
  if definition then
    local mode = vim.tbl_contains(definition.modes, ctx.keymode) and ctx.keymode or definition.modes[1]
    local item = defined(definition, mode)
    item.shortcut, item.user_command = ":" .. name, true
    return item
  end
  -- Lua 命令的 definition 是描述；Vimscript 命令则是正文。API 会转义 0x80（也可能在汉字中）。
  local definition = (spec.definition or ""):gsub(vim.keycode("\128"), "\128")
  local desc = spec.desc or (spec.callback and definition ~= "" and definition)
  local en, zh, aliases = labels(name, desc, ctx, true)
  if spec.name and not desc and en == name and zh == name then
    en, zh = "Run user command " .. name, "执行用户命令 " .. name
  end
  return {
    id = "ex:" .. name,
    en = en, zh = zh, keywords = words(aliases, desc, ":" .. name), shortcut = ":" .. name,
    command = name, user_command = spec.name ~= nil, handler = spec.callback,
    rank = spec.name and (spec.nargs == "0" and 5 or 6) or 7,
    run = function(ctx) commands.run(name, ctx) end,
  }
end

function M.shortcuts(ctx)
  local items, seen = {}, {}
  local function collect(item)
    local key = item.shortcut
    if not key or seen[key] or key:lower():find("mouse", 1, true) then return end
    local available, reason = actions.available(item, ctx)
    if available or reason == text("Read-only view", "只读视图") then
      item.disabled = reason ~= nil
      items[#items + 1], seen[key] = item, true
    end
  end
  editor_items(ctx, ctx.keymode, collect)
  if ctx.anchor then editor_items(ctx, "n", collect) end
  return items
end

function M.items(ctx, page_only)
  local items, by_id, by_command, by_handler, by_key_label, by_label = {}, {}, {}, {}, {}, {}
  local function add(item)
    local identity = item.en:lower() .. "\0" .. item.zh:lower()
    local key_label = item.mode and item.shortcut and (item.shortcut .. "\0" .. identity)
    local needs_visual = item.mode == "x" and ctx.keymode ~= "x"
    local existing = by_id[item.id] or by_key_label[key_label] or (by_handler[item.handler] or {})[identity]
    if not existing and not needs_visual then
      existing = by_command[item.command]
      -- 插件目录或用户命令可能给同一操作提供第二个入口；保留已登记的快捷键和上下文判断。
      if not existing and (item.user_command or item.extra) then existing = by_label[identity] end
    end
    if existing then
      existing.page = existing.page or item.page
      existing.keywords = words(existing.keywords, item.en, item.zh, item.shortcut, item.keywords)
      if item.extra and existing.action and not existing.when then existing.catalog_when = item.when end
      existing.category = existing.category or item.category
      if item.command and not needs_visual then
        by_command[item.command] = existing
        if existing.action then
          existing.aliases = existing.aliases or {}
          existing.aliases[item.command] = true
        end
      end
      if item.shortcut and (not existing.shortcut or (item.mode == existing.mode and item.shortcut ~= existing.shortcut)) then
        existing.shortcut = existing.shortcut and (existing.shortcut .. " / " .. item.shortcut) or item.shortcut
      end
      return
    end
    if not needs_visual then
      if item.command then by_command[item.command] = item end
      if item.action then by_label[identity] = by_label[identity] == nil and item or false end
    end
    if key_label then by_key_label[key_label] = item end
    by_id[item.id] = item
    if item.handler then
      by_handler[item.handler] = by_handler[item.handler] or {}
      by_handler[item.handler][identity] = item
    end
    items[#items + 1] = item
  end

  -- 同一条 Ex 命令也可能有插件映射；面板先登记业务执行入口，再收录映射的检索词。
  local mapped_commands = {}
  local function collect(item)
    if item.command and not item.action then
      mapped_commands[#mapped_commands + 1] = item
    else
      add(item)
    end
  end
  editor_items(ctx, ctx.keymode, collect, page_only)
  editor_items(ctx, ctx.keymode == "n" and "x" or "n", collect, page_only)
  local extras = require("editor.action_catalog").extras(ctx, page_only)
  local function add_extra(extra)
    add({
      id = extra.id,
      en = extra.en, zh = extra.zh, keywords = words(extra.keywords, extra.id), shortcut = extra.shortcut,
      when = extra.when, command = extra.command, rank = 3, extra = true, page = extra.page,
      run = extra.run or function() vim.cmd(extra.command) end,
    })
  end
  for _, extra in ipairs(extras) do
    if extra.command and extra.run then add_extra(extra) end
  end
  for _, item in ipairs(mapped_commands) do
    if not by_command[item.command] and (item.mode ~= "x" or ctx.keymode == "x") then
      local en, zh = require("editor.action_catalog").labels(item.command, nil, ctx, true)
      if en and zh then by_command[item.command] = by_label[en:lower() .. "\0" .. zh:lower()] end
    end
    add(item)
  end
  for _, extra in ipairs(extras) do
    if not (extra.command and extra.run) then add_extra(extra) end
  end
  local local_commands = api.nvim_buf_get_commands(ctx.buf, {})
  for name, spec in pairs(page_only and local_commands or commands.list(ctx.buf)) do
    local item = command_item(name, spec, ctx)
    item.page = local_commands[name] ~= nil
    add(item)
  end

  for _, item in ipairs(items) do
    item.page = item.page == true
    item.label = text(item.en, item.zh)
    item.current_mode = item.mode == nil or item.mode == ctx.keymode
    local _, reason = actions.available(item, ctx)
    item.reason = reason or context.reason(item.catalog_when, ctx)
    item.text = words(item.label, item.en, item.zh, item.shortcut, item.command, item.keywords)
  end
  local in_document = vim.bo[ctx.buf].buftype == "" and not vim.t[api.nvim_win_get_tabpage(ctx.win)].vv_bufferline_ignore
  table.sort(items, function(a, b)
    if (a.reason == nil) ~= (b.reason == nil) then return a.reason == nil end
    if a.current_mode ~= b.current_mode then return a.current_mode end
    if in_document and a.palette_order ~= b.palette_order then
      return (a.palette_order or math.huge) < (b.palette_order or math.huge)
    end
    if a.page ~= b.page then return a.page end
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.label ~= b.label then return a.label < b.label end
    return a.text < b.text
  end)
  return items
end

return M
