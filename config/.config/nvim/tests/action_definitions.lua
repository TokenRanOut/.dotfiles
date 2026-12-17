-- Run with: nvim -u NONE -i NONE -n -l tests/action_definitions.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
local i18n = require("editor.i18n")
local language = "en"
i18n.text = function(en, zh) return language == "zh-CN" and zh or en end
local actions = require("editor.actions")
local context = require("editor.actions.context")
local registry = require("editor.actions.registry")
local bindings = require("editor.bindings")
local checks = 0

local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local function keys(value)
  api.nvim_feedkeys(vim.keycode(value), "xt", false)
end

local function item(id, ctx)
  local found
  for _, candidate in ipairs(registry.items(ctx or context.capture())) do
    if candidate.id == id then
      assert(found == nil, "Action identity should have one palette entry")
      found = candidate
    end
  end
  return assert(found, "Missing action: " .. id)
end

api.nvim_buf_set_lines(0, 0, -1, false, { "alpha omega", "second row", "third row", "fourth row" })
bindings.setup()
local seen, allowed = {}, true
local spec = {
  id = "fixture.shared", en = "Shared action", zh = "共享动作", keys = { "<F5>", "<F6>" }, mode = { "n", "x" },
  keywords = { "shared", { "fixture keywords" } },
  command = { name = "FixtureShared", nargs = "*", bang = true, range = true, register = true },
  when = function() return allowed, "Action paused" end,
  run = function(ctx)
    seen[#seen + 1] = { ctx = ctx, count = vim.v.count, register = vim.v.register, mode = api.nvim_get_mode().mode }
  end,
}
local id = actions.register(spec)
equal(id, "fixture.shared")

spec.id, spec.en, spec.run = "fixture.changed", "Changed input", function() error("Modified input ran") end
spec.keys[1], spec.mode[1], spec.keywords[2][1] = "<F7>", "i", "changed input keywords"
spec.command.name, spec.command.nargs = "FixtureChanged", "+"

local snapshot = actions.entries(0, "n")
local definition = snapshot[id]
equal({ definition.keys, definition.mode, definition.keywords, definition.command.name, definition.command.nargs }, {
  { "<F5>", "<F6>" }, { "n", "x" }, { "shared", { "fixture keywords" } }, "FixtureShared", "*",
})
definition.id, definition.en, definition.run = "fixture.changed", "Changed snapshot", function() error("Modified snapshot ran") end
definition.keys[2], definition.modes[1], definition.options.silent = "<F8>", "i", false
definition.keywords[2][1], definition.command.name, definition.command.nargs = "changed snapshot keywords", "FixtureChanged", "+"
snapshot[id] = nil

local current = actions.entries(0, "n")[id]
equal({ current.keys[2], current.modes[1], current.options.silent, current.keywords[2][1] },
  { "<F6>", "n", true, "fixture keywords" })
equal(actions.entries(0, "x")[id].command.name, "FixtureShared")
equal(vim.fn.maparg("<F5>", "n", false, true).desc, "Shared action")

keys('"b2<F5>')
equal({ seen[1].ctx.count, seen[1].ctx.register, seen[1].count, seen[1].register }, { 2, "b", 2, "b" })
local ctx = context.capture()
ctx.count, ctx.register = 3, "c"
actions.execute("fixture.shared", ctx)
keys("")
equal({ seen[2].ctx.count, seen[2].ctx.register, seen[2].count, seen[2].register }, { 3, "c", 3, "c" })
local shared = item("fixture.shared")
assert(shared.shortcut:find("<F5>", 1, true) and shared.shortcut:find("<F6>", 1, true))
assert(shared.shortcut:find(":FixtureShared", 1, true))
equal(shared.en, "Shared action")

vim.cmd("silent keepjumps 2,3FixtureShared! a one two")
local ex = seen[#seen].ctx
equal({ ex.buf, ex.win, ex.range, ex.register }, { ctx.buf, ctx.win, { 2, 3 }, "a" })
equal({ ex.ex.args, ex.ex.fargs, ex.ex.bang, ex.ex.smods.keepjumps }, { "one two", { "one", "two" }, true, true })
equal(ex.source, "command")
equal(ex.count, 0)

keys("gg04lv4h:FixtureShared! a selected<CR>")
local visual_ex = seen[#seen].ctx
equal({ visual_ex.mode, visual_ex.anchor[3], visual_ex.cursor[3], visual_ex.range }, { "v", 5, 1, { 1, 1 } })
equal({ visual_ex.ex.args, visual_ex.ex.bang, visual_ex.register }, { "selected", true, "a" })
keys("<Esc>")

actions.register({
  id = "fixture.count", en = "Counted command", zh = "带计数的命令", command = { name = "FixtureCount", count = 0 },
  run = function(execution) seen[#seen + 1] = { ctx = execution } end,
})
vim.cmd("4FixtureCount")
equal(seen[#seen].ctx.count, 4)

actions.register({
  id = "fixture.expression", en = "Expression command", zh = "表达式命令", expr = true, mode = "n",
  command = { name = "FixtureExpression", count = 0, register = true },
  run = function(execution)
    equal({ execution.source, vim.v.count, vim.v.register }, { "command", 2, "h" })
    return "yy"
  end,
})
api.nvim_win_set_cursor(0, { 1, 0 })
vim.cmd("2FixtureExpression h")
equal(vim.fn.getreg("h"), "alpha omega\nsecond row\n")

allowed = false
equal({ actions.available("fixture.shared", ctx) }, { false, "Action paused" })
equal(item("fixture.shared").reason, "Action paused")
local notices, before, notify = {}, #seen, vim.notify
vim.notify = function(message) notices[#notices + 1] = message end
keys("<F6>")
vim.cmd("FixtureShared")
actions.execute(shared, ctx)
keys("")
equal(#seen, before)
equal(notices, { "Action paused", "Action paused", "Action paused" })
vim.notify = notify
allowed = true

keys("gg0<C-v>j2l")
local selected = context.capture()
actions.execute("fixture.shared", selected)
keys("")
equal({ seen[#seen].ctx.mode, seen[#seen].ctx.range, seen[#seen].ctx.anchor }, {
  selected.mode, selected.range, selected.anchor,
})
keys("<Esc>")

local plugin_shortcut = 0
vim.keymap.set("n", "<F6>", function() plugin_shortcut = plugin_shortcut + 1 end, { desc = "Plugin shortcut / 插件快捷键" })
local updated_id = actions.register({
  id = id, en = "Renamed action", zh = "已改名动作", keys = "<F5>", mode = "n",
  command = "FixtureRenamed", run = function(execution) seen[#seen + 1] = { ctx = execution, renamed = true } end,
})
equal(updated_id, id)
equal(item(id).en, "Renamed action")
equal(actions.entries(0, "x")[id], nil)
equal(vim.fn.maparg("<F5>", "x"), "")
equal(vim.fn.maparg("<F6>", "x"), "")
equal(api.nvim_get_commands({ builtin = false }).FixtureShared, nil)
keys("<F6>")
equal(plugin_shortcut, 1)
actions.execute(shared)
keys("")
equal(seen[#seen].renamed, true)
keys("<F5>")
equal({ seen[#seen].renamed, seen[#seen].ctx.source }, { true, "key" })
vim.cmd("FixtureRenamed")
equal({ seen[#seen].renamed, seen[#seen].ctx.source }, { true, "command" })

local source = api.nvim_get_current_buf()
local local_buf = api.nvim_create_buf(true, false)
api.nvim_set_current_buf(local_buf)
actions.register({
  id = "fixture.scoped", en = "Local action", zh = "局部动作", buffer = local_buf, keys = "<F8>",
  command = "FixtureLocal",
  run = function(execution) seen[#seen + 1] = { local_buf = execution.buf } end,
})
vim.cmd("FixtureLocal")
equal(seen[#seen].local_buf, local_buf)
local local_item = item("fixture.scoped")
api.nvim_set_current_buf(source)
equal(actions.available(local_item, context.capture()), false)
api.nvim_buf_delete(local_buf, { force = true })
equal(next(actions.entries(local_buf, "n")), nil)

local dynamic = 0
vim.keymap.set("n", "<F9>", function() dynamic = dynamic + 100 end)
vim.keymap.set("n", "<Plug>(FixtureNative)", "yy", { buffer = source })
vim.keymap.set("n", "<F9>", function()
  dynamic = dynamic + 1
  return "<Plug>(FixtureNative)"
end, { buffer = source, expr = true, desc = "Dynamic fixture / 动态动作" })
api.nvim_win_set_cursor(0, { 1, 0 })
ctx = context.capture()
ctx.count, ctx.register = 2, "d"
local mapped = item(("map:%d:n:<F9>"):format(source), ctx)
actions.execute(mapped, ctx)
keys("")
equal(dynamic, 1)
equal(vim.fn.getreg("d"), "alpha omega\nsecond row\n")
vim.keymap.set("n", "<F9>", function() dynamic = dynamic + 10 end, { buffer = source })
equal(actions.available(mapped, ctx), false)
vim.notify = function() end
actions.execute(mapped, ctx)
keys("")
vim.notify = notify
equal(dynamic, 1)

local native_command
api.nvim_create_user_command("FixtureExternal", function(opts) native_command = opts.args end, { nargs = "*", complete = "buffer" })
local external = item("ex:FixtureExternal")
local feedkeys = api.nvim_feedkeys
local commandline
api.nvim_feedkeys = function(value) commandline = value end
actions.execute(external, context.capture())
api.nvim_feedkeys = feedkeys
equal(commandline, ":FixtureExternal ")
equal(native_command, nil)

local required_args
actions.register({
  id = "fixture.required", en = "Action with arguments", zh = "带参数的动作", mode = "n", keys = "<F15>",
  command = { name = "FixtureRequired", nargs = "+", complete = "buffer" },
  run = function(execution) required_args = execution.ex.args end,
})
api.nvim_feedkeys = function(value) commandline = value end
actions.execute("fixture.required", context.capture())
api.nvim_feedkeys = feedkeys
equal(commandline, ":FixtureRequired ")
equal(required_args, nil)
vim.cmd("FixtureRequired first second")
equal(required_args, "first second")

local guarded_runs, foreign_runs = 0, 0
local guarded = {
  id = "fixture.guarded", en = "Guarded action", zh = "受保护动作", keys = "<F16>",
  mode = "n", unique = true, command = { name = "FixtureGuarded", force = false },
  run = function() guarded_runs = guarded_runs + 1 end,
}
actions.register(guarded)
local old_key = vim.fn.maparg("<F16>", "n", false, true).callback
local old_command = api.nvim_get_commands({ builtin = false }).FixtureGuarded.callback
local foreign_map = function() foreign_runs = foreign_runs + 1 end
vim.keymap.set("n", "<F17>", foreign_map, { desc = "Third-party shortcut" })
local bad_update = vim.tbl_extend("force", guarded, {
  en = "Broken action", unique = false, keys = { "<F17>", "<F18>" }, command = "fixtureInvalid",
})
local applied = pcall(actions.register, bad_update)
equal(applied, false)
equal(actions.entries(0, "n")[guarded.id].en, "Guarded action")
equal(vim.fn.maparg("<F16>", "n", false, true).callback, old_key)
equal(vim.fn.maparg("<F17>", "n", false, true).callback, foreign_map)
equal(vim.fn.maparg("<F18>", "n"), "")
equal(api.nvim_get_commands({ builtin = false }).FixtureGuarded.callback, old_command)

local tab_map, control_map = function() end, function() end
vim.keymap.set("n", "<C-I>", control_map)
vim.keymap.set("n", "<Tab>", tab_map)
bad_update.keys = "<C-I>"
applied = pcall(actions.register, bad_update)
equal(applied, false)
equal(vim.fn.maparg("<C-I>", "n", false, true).callback, control_map)
equal(vim.fn.maparg("<Tab>", "n", false, true).callback, tab_map)

bad_update.unique, bad_update.keys, bad_update.command = true, { "<F18>", "<F17>" }, "FixtureUnused"
applied = pcall(actions.register, bad_update)
equal(applied, false)
equal(vim.fn.maparg("<F18>", "n"), "")
equal(api.nvim_get_commands({ builtin = false }).FixtureUnused, nil)
equal(api.nvim_get_commands({ builtin = false }).FixtureGuarded.callback, old_command)

api.nvim_create_user_command("FixtureForeign", function() foreign_runs = foreign_runs + 1 end, {})
bad_update.unique, bad_update.keys = false, { "<F17>" }
bad_update.command = { name = "FixtureForeign", force = false }
applied = pcall(actions.register, bad_update)
equal(applied, false)
keys("<F16><F17>")
vim.cmd("FixtureGuarded")
vim.cmd("FixtureForeign")
equal({ guarded_runs, foreign_runs }, { 2, 2 })

for _ = 1, 2 do
  actions.execute(guarded.id)
  keys("")
end
equal(guarded_runs, 4)
equal({ actions.entries(0, "n")[guarded.id].options.unique, actions.entries(0, "n")[guarded.id].command.force }, {
  true, false,
})
equal(actions.register(guarded), guarded.id)
actions.execute(guarded.id)
keys("")
equal(guarded_runs, 5)

local confined = vim.tbl_extend("force", guarded, {
  id = "fixture.confined", keys = "<F19>", buffer = source, command = "FixtureConfined",
})
actions.register(confined)
local local_key = vim.fn.maparg("<F19>", "n", false, true).callback
vim.keymap.set("n", "<F19>", foreign_map)
applied = pcall(actions.register, confined)
equal(applied, false)
equal(vim.fn.maparg("<F19>", "n", false, true).callback, local_key)

local required = item("fixture.required")
api.nvim_buf_create_user_command(source, "FixtureRequired", function() foreign_runs = foreign_runs + 1 end, { nargs = "+" })
local available, reason = actions.available(required)
equal(available, false)
assert(reason:find("buffer%-local"))
api.nvim_feedkeys = function(value) error("Unexpected command line: " .. value) end
vim.notify = function(message) equal(message, reason) end
actions.execute(required)
api.nvim_feedkeys, vim.notify = feedkeys, notify
equal(foreign_runs, 2)

api.nvim_buf_del_user_command(source, "FixtureRequired")
actions.execute(required)
keys("from palette<CR>")
equal(required_args, "from palette")

keys("v")
api.nvim_create_autocmd("ModeChanged", { pattern = "v:n", once = true, callback = function()
  api.nvim_buf_create_user_command(source, "FixtureRequired", function() foreign_runs = foreign_runs + 1 end, {})
end })
vim.notify = function(message) equal(message, reason) end
actions.execute(required, context.capture(), { inline = true })
vim.notify = notify
equal(foreign_runs, 2)
api.nvim_buf_del_user_command(source, "FixtureRequired")

api.nvim_create_autocmd("CmdlineEnter", { pattern = ":", once = true, callback = function()
  api.nvim_buf_create_user_command(source, "FixtureRequired", function() foreign_runs = foreign_runs + 1 end, { nargs = "+" })
end })
local late_reason
vim.notify = function(message) late_reason = message end
actions.execute(required)
keys("shadowed while typing<CR>")
assert(vim.wait(1000, function() return late_reason ~= nil end))
vim.notify = notify
equal(late_reason, reason)
equal({ required_args, foreign_runs }, { "from palette", 2 })
api.nvim_buf_del_user_command(source, "FixtureRequired")

api.nvim_create_user_command("FixtureRequired", function() foreign_runs = foreign_runs + 1 end, { nargs = "+" })
available, reason = actions.available(required)
equal(available, false)
assert(reason:find("replaced"))
api.nvim_feedkeys = function(value) error("Unexpected command line: " .. value) end
vim.notify = function(message) equal(message, reason) end
actions.execute(required)
api.nvim_feedkeys, vim.notify = feedkeys, notify
equal(foreign_runs, 2)

language = "zh-CN"
actions.setup()
for _ = 1, 2 do api.nvim_exec_autocmds("User", { pattern = "EditorLanguageChanged", modeline = false }) end
equal(vim.fn.maparg("<F5>", "n", false, true).desc, "已改名动作")
equal(api.nvim_get_commands({ builtin = false }).FixtureRenamed.definition, "已改名动作")
equal(vim.fn.maparg("<F16>", "n", false, true).desc, "受保护动作")
equal(api.nvim_get_commands({ builtin = false }).FixtureGuarded.definition, "受保护动作")
equal(vim.fn.maparg("<F19>", "n", false, true).desc, "受保护动作")
keys("<F16>")
vim.cmd("FixtureGuarded")
equal(guarded_runs, 7)
equal(item("fixture.shared").id, "fixture.shared")

print(("action_definitions: %d checks passed"):format(checks))
