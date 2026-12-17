local M = {}
local api = vim.api
local context = require("editor.actions.context")
local text = require("editor.i18n").text
local owned = {}

local function listed(buf)
  return buf == 0 and api.nvim_get_commands({ builtin = false }) or api.nvim_buf_get_commands(buf, {})
end

local function owns(entry, spec)
  return entry and spec and spec.callback == entry.callback
end

local function install(entry, replacing_owned)
  local definition = entry.definition
  local spec = type(definition.command) == "string" and { name = definition.command } or definition.command
  local opts = vim.tbl_extend("force", {}, spec)
  opts.name, opts.desc = nil, text(definition.en, definition.zh)
  opts.nargs = tonumber(opts.nargs) or opts.nargs
  if replacing_owned then opts.force = true end
  if definition.buf == 0 then
    api.nvim_create_user_command(spec.name, entry.callback, opts)
  else
    api.nvim_buf_create_user_command(definition.buf, spec.name, entry.callback, opts)
  end
end

function M.setup()
  local group = api.nvim_create_augroup("EditorActionCommands", { clear = true })
  api.nvim_create_autocmd("BufWipeout", { group = group, callback = function(ev) owned[ev.buf] = nil end })
  api.nvim_create_autocmd("User", {
    group = group, pattern = "EditorLanguageChanged", callback = function()
      for buf, entries in pairs(owned) do
        if buf == 0 or api.nvim_buf_is_valid(buf) then
          local actual = listed(buf)
          for name, entry in pairs(entries) do
            if owns(entry, actual[name]) then install(entry, true) end
          end
        end
      end
    end,
  })
end

local function command_entry(definition, name, execute)
  local entry = { definition = definition, name = name }
  entry.callback = function(ex)
    local input = entry.input
    entry.input = nil
    local ctx = context.capture(ex)
    ctx.action_command = entry.callback
    if input and input.register == "=" and ex.reg == '"' then
      -- Ex 寄存器参数以双引号占位，表达式原文由发起上下文携带。
      ctx.register, ctx.expression = "=", input.expression
    end
    if type(definition.command) == "table" and definition.command.count ~= nil then ctx.count = ex.count end
    return execute({ id = definition.id, action = true, scope = definition.buf },
      ctx, { inline = true, command = true })
  end
  return entry
end

function M.register(definition, execute)
  local buf = definition.buf
  local command = definition.command
  if not (command or owned[buf]) then return end
  local entries = owned[buf] or {}
  local actual = listed(buf)
  local name, entry
  if command then
    name = type(command) == "string" and command or command.name
    local previous = entries[name]
    entry = command_entry(definition, name, execute)
    install(entry, owns(previous, actual[name]) and previous.definition.id == definition.id)
  end
  for old_name, previous in pairs(entries) do
    if old_name ~= name and previous.definition.id == definition.id then
      if owns(previous, actual[old_name]) then
        if buf == 0 then api.nvim_del_user_command(old_name)
        else api.nvim_buf_del_user_command(buf, old_name) end
      end
      entries[old_name] = nil
    end
  end
  if entry then entries[name] = entry end
  owned[buf] = next(entries) and entries or nil
end

-- 动作列表内部使用的只读定义。
function M.definition(name, spec, buf)
  for _, scope in ipairs({ buf, 0 }) do
    local entry = owned[scope] and owned[scope][name]
    if owns(entry, spec) then return entry.definition end
  end
end

local function command_problem(entry, buf)
  local scope = entry and entry.definition.buf
  if not (entry and owned[scope] and owned[scope][entry.name] == entry and owns(entry, listed(scope)[entry.name])) then
    return text("The action's command was replaced or removed.", "此动作的命令已被替换或移除。")
  end
  if scope == 0 and listed(buf)[entry.name] then
    return text("A buffer-local command hides the action's command.", "缓冲区局部命令遮蔽了此动作的命令。")
  end
end

local function input_problem(entry, ctx)
  local buf = api.nvim_get_current_buf()
  if buf ~= ctx.buf or api.nvim_get_current_win() ~= ctx.win then return context.expired() end
  return command_problem(entry, buf)
end

function M.input(definition, ctx)
  local spec = definition.command
  if type(spec) ~= "table" then return end
  local nargs = tostring(spec.nargs or "0")
  if nargs ~= "1" and nargs ~= "+" then return end
  local buf, name = definition.buf, spec.name
  local entry = owned[buf] and owned[buf][name]
  if entry and entry.definition ~= definition then entry = nil end
  if entry and ctx.action_command == entry.callback then return end
  return entry, command_problem(entry, ctx.buf)
end

-- 这些原生命令的无参形式本身就是完整操作；其余有参数的命令交回原生补全。
local direct = {
  messages = true, buffers = true, ls = true, files = true, registers = true, display = true,
  marks = true, history = true, scriptnames = true, version = true, args = true, write = true, update = true,
}

function M.list(buf)
  local user = vim.tbl_extend("force", api.nvim_get_commands({ builtin = false }),
    api.nvim_buf_get_commands(buf, {}))
  local commands = {}
  for _, name in ipairs(vim.fn.getcompletion("", "command")) do commands[name] = user[name] or {} end
  return vim.tbl_extend("force", commands, user)
end

function M.from_mapping(rhs)
  if type(rhs) ~= "string" then return end
  local lower = rhs:lower()
  if not vim.endswith(lower, "<cr>") then return end
  local start = vim.startswith(lower, "<cmd>") and 6 or (rhs:sub(1, 1) == ":" and 2)
  if start then
    local line = vim.trim(rhs:sub(start, -5))
    if not line:find("[<>]") then return line end
  end
end

function M.run(name, ctx, entry)
  local declaration = entry and entry.definition.command
  local ok, spec = pcall(api.nvim_parse_cmd, name, {})
  local prefix = ""
  if declaration and declaration.count ~= nil then
    prefix = tostring(ctx.count or 0)
  elseif ok and spec.addr == "line" and ctx.range then
    prefix = ctx.anchor and "'<,'>" or table.concat(ctx.range, ",")
  end
  context.leave_visual()
  local line = prefix .. name
  if declaration and declaration.register then
    line = line .. " " .. (ctx.register == "=" and '"' or ctx.register)
  end
  if entry then
    local reason = input_problem(entry, ctx)
    if reason then return vim.notify(reason, vim.log.levels.INFO) end
  elseif ok and spec.cmd ~= "" and (spec.nargs == "0" or direct[spec.cmd]) then
    return vim.cmd(line)
  end

  -- 原生命令行保留插件的动态补全、多个参数、转义和预览；回车才执行。
  local input_context = entry and ctx
  if entry then entry.input = input_context end
  if ctx.anchor or entry then
    api.nvim_create_autocmd("CmdlineLeave", { pattern = ":", once = true, callback = function()
      local aborted = vim.v.event.abort
      local reason
      if not aborted and entry and entry.input == input_context then
        reason = input_problem(entry, ctx)
        if reason then
          vim.cmd("let v:event.abort = v:true")
          aborted = true
        end
      end
      if aborted and entry and entry.input == input_context then entry.input = nil end
      vim.schedule(function()
        if entry and entry.input == input_context then entry.input = nil end
        if aborted then context.restore(ctx) end
        if reason then vim.notify(reason, vim.log.levels.INFO) end
      end)
    end })
  end
  local input = ":" .. line .. " "
  api.nvim_feedkeys(input, "ni", false)
end

return M
