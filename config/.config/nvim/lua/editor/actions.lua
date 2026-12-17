local M = {}
local api = vim.api
local context = require("editor.actions.context")
local text = require("editor.i18n").text
local scopes = {}
local configured = false

local function modes(value)
  local result, seen = {}, {}
  for _, mode in ipairs(type(value) == "table" and value or { value }) do
    local expanded = ({ v = { "x", "s" }, [""] = { "n", "x", "s", "o" }, ["!"] = { "i", "c" } })[mode] or { mode }
    for _, actual in ipairs(expanded) do
      if not seen[actual] then result[#result + 1], seen[actual] = actual, true end
    end
  end
  return result
end

function M.setup()
  if configured then return end
  configured = true
  require("editor.actions.keymaps").setup()
  require("editor.actions.commands").setup()
  local group = api.nvim_create_augroup("EditorActions", { clear = true })
  api.nvim_create_autocmd("BufWipeout", {
    group = group, callback = function(ev) scopes[ev.buf] = nil end,
  })
  M.register({
    id = "editor.page_actions", en = "Current page actions", zh = "当前页面操作",
    keys = "<leader>?", mode = "n", command = { name = "EditorPageActions", nargs = "*" },
    keywords = "help shortcuts local 帮助 快捷键 局部",
    run = function(ctx) return M.open(ctx.ex.args, ctx, true) end,
  })
end

function M.register(spec)
  assert(type(spec.id) == "string" and spec.id:match("^[%w_.:-]+$"), "Use a stable action ID")
  assert(type(spec.run) == "function" or type(spec.rhs) == "string", "Provide run or rhs")
  assert(spec.en and spec.zh, "Provide both action labels")
  M.setup()
  local definition = vim.deepcopy(spec)
  local buf = definition.buffer
  if buf == true or buf == 0 then buf = api.nvim_get_current_buf() end
  definition.buf = buf or 0
  definition.modes = modes(definition.mode or (definition.keys and "n" or { "n", "x" }))
  definition.keys = type(definition.keys) == "string" and { definition.keys } or definition.keys or {}
  definition.options = {}
  for _, key in ipairs({ "silent", "expr", "remap", "nowait", "replace_keycodes", "script", "unique" }) do
    definition.options[key] = definition[key]
  end
  if definition.options.silent == nil then definition.options.silent = true end
  if definition.buf ~= 0 then definition.options.buffer = definition.buf end
  require("editor.actions.keymaps").install(definition, M.execute, function()
    require("editor.actions.commands").register(definition, M.execute)
  end)
  scopes[definition.buf] = scopes[definition.buf] or {}
  for _, entries in pairs(scopes[definition.buf]) do entries[definition.id] = nil end
  for _, mode in ipairs(definition.modes) do
    local entries = scopes[definition.buf]
    entries[mode] = entries[mode] or {}
    entries[mode][definition.id] = definition
  end
  return definition.id
end

local function entries(buf, mode)
  return scopes[buf] and scopes[buf][mode] or {}
end

function M.entries(buf, mode)
  -- 注册负责同步定义、快捷键和命令；查询返回独立快照。
  return vim.deepcopy(entries(buf, mode))
end

local function registered(id, ctx, mode, scope)
  for _, buf in ipairs(scope and { scope } or { ctx.buf, 0 }) do
    for _, candidate in ipairs(mode and { mode } or { ctx.keymode, "n", "x" }) do
      local definition = entries(buf, candidate)[id]
      if definition then return definition, candidate end
    end
  end
end

local function resolve(target, ctx)
  if type(target) == "table" then
    if target.action then
      local definition, mode = registered(target.id, ctx, target.mode, target.scope)
      return definition, mode
    end
    if target.modes then return target, vim.tbl_contains(target.modes, ctx.keymode) and ctx.keymode or target.modes[1] end
    return target, target.mode
  end
  local definition, mode = registered(target, ctx)
  if definition then return definition, mode end
  for _, item in ipairs(require("editor.actions.registry").items(ctx)) do
    if item.id == target then return resolve(item, ctx) end
  end
end

local function prepare(target, ctx)
  local definition, mode = resolve(target, ctx)
  if not definition then return nil, nil, text("Register this action first.", "请先注册此动作。") end
  if definition.buf and definition.buf ~= 0 and definition.buf ~= ctx.buf then
    return nil, nil, text("Select the action's buffer first.", "请先选择此动作所属的缓冲区。")
  end
  local execution, reason = context.for_mode(ctx, mode)
  reason = reason or context.reason(definition.when, execution)
  local input
  if not reason and definition.modes then
    input, reason = require("editor.actions.commands").input(definition, execution)
  end
  return definition, execution, reason, input
end

function M.available(target, ctx)
  ctx = ctx or context.capture()
  if not context.valid(ctx) then return false, context.expired() end
  local _, _, reason = prepare(target, ctx)
  return reason == nil, reason
end

function M.execute(target, ctx, opts)
  ctx, opts = ctx or context.capture(), opts or {}
  if opts.inline then
    if not context.valid(ctx) then return vim.notify(context.expired(), vim.log.levels.INFO) end
  elseif not context.restore(ctx) then
    return
  end
  if not target then return end
  local definition, execution, reason, input = prepare(target, ctx)
  if reason then
    vim.notify(reason, vim.log.levels.INFO)
    return ""
  end
  if execution ~= ctx then context.leave_visual() end
  if input then return require("editor.actions.commands").run(input.name, execution, input) end
  -- 原生输入恢复 vim.v 的计数和寄存器，让零参数回调与上下文回调共享执行状态。
  local command_input = type(definition.command) == "table"
    and (definition.command.count ~= nil or definition.command.register == true)
  local native_command = opts.command and (definition.rhs or definition.options and definition.options.expr or command_input)
  if definition.modes and (not opts.inline or native_command) then
    return require("editor.actions.keymaps").replay(definition, execution, M.execute, native_command)
  end
  if definition.run then return definition.run(execution) end
  if definition.options and definition.options.expr then return vim.fn.eval(definition.rhs) end
  return definition.rhs
end

function M.open(pattern, ex_args, page_only)
  -- 从文件框切换时，窗口已关闭，但旧输入框的 :stopinsert 要到下一次模式切换才完成。
  if vim.fn.mode() == "i" then
    local win = vim.api.nvim_get_current_win()
    local view = vim.fn.winsaveview()
    vim.api.nvim_create_autocmd("ModeChanged", { pattern = "i*:n", once = true, callback = function()
      vim.schedule(function()
        if vim.api.nvim_get_current_win() ~= win then return end
        vim.fn.winrestview(view)
        M.open(pattern, ex_args, page_only)
      end)
    end })
    vim.cmd.stopinsert()
    return
  end
  local saved = ex_args and ex_args.win and ex_args.view
  local ctx = saved and ex_args or context.capture(ex_args)
  if saved and not context.restore(ctx) then return end
  local items = require("editor.actions.registry").items(ctx, page_only)
  context.leave_visual()
  return require("editor.actions.picker").open(items, pattern or (ex_args and ex_args.args), function(item)
    M.execute(item, ctx)
  end, page_only)
end

return M
