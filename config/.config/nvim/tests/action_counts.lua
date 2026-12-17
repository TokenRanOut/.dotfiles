-- Run with: nvim -u NONE -i NONE -n -l tests/action_counts.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
local actions = require("editor.actions")
local bindings = require("editor.bindings")
local checks, records = 0, {}

local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local function keys(value)
  api.nvim_feedkeys(vim.keycode(value), "xt", false)
end

local function move_and_copy(ctx)
  local row = api.nvim_win_get_cursor(0)[1] + vim.v.count1
  api.nvim_win_set_cursor(0, { row, 0 })
  vim.fn.setreg(vim.v.register, api.nvim_get_current_line(), "v")
  records[#records + 1] = {
    native = { vim.v.count, vim.v.count1, vim.v.register },
    context = ctx and { ctx.count, ctx.register } or nil,
  }
end

actions.register({
  id = "fixture.counted", en = "Counted callback", zh = "带计数的回调", mode = "n", keys = "<F20>",
  command = { name = "FixtureCounted", count = 0, register = true }, run = move_and_copy,
})
bindings.map("<F21>", "Legacy counted callback", "既有计数回调", move_and_copy, {
  id = "fixture.legacy_counted", command = { name = "FixtureLegacyCounted", count = 0, register = true },
})

-- 只替换候选绘制；面板保留真实上下文捕获、候选收集和确认执行。
package.loaded["editor.actions.picker"] = {
  open = function(items, id, done)
    for _, item in ipairs(items) do
      if item.id == id then return done(item) end
    end
    error("Missing palette action: " .. id)
  end,
}

local lines = { "first", "second", "third", "fourth", "fifth", "sixth" }
api.nvim_buf_set_lines(0, 0, -1, false, lines)
local function reset(register)
  api.nvim_win_set_cursor(0, { 1, 0 })
  vim.fn.setreg(register, "")
  records = {}
end

for _, definition in ipairs({
  { id = "fixture.counted", key = "<F20>", command = "FixtureCounted", context = true },
  { id = "fixture.legacy_counted", key = "<F21>", command = "FixtureLegacyCounted" },
}) do
  vim.keymap.set("n", "<F22>", function() actions.open(definition.id) end)
  for _, count in ipairs({ 0, 1, 3 }) do
    local register, prefix = "c", count > 0 and tostring(count) or ""
    local expected = { count, math.max(1, count), register }
    for _, entry in ipairs({ "key", "palette", "command" }) do
      reset(register)
      if entry == "command" then
        vim.cmd(prefix .. definition.command .. " " .. register)
      else
        keys('"' .. register .. prefix .. (entry == "key" and definition.key or "<F22>"))
      end
      equal(#records, 1)
      equal(records[1].native, expected)
      if definition.context then equal(records[1].context, { count, register }) end
      equal(api.nvim_win_get_cursor(0), { 1 + math.max(1, count), 0 })
      equal(vim.fn.getreg(register), lines[1 + math.max(1, count)])
    end
  end
end

actions.register({
  id = "fixture.default_count", en = "Default count callback", zh = "带默认计数的回调", mode = "n",
  command = { name = "FixtureDefaultCount", count = 2, register = true }, run = move_and_copy,
})
reset("d")
keys(":FixtureDefaultCount d<CR>")
equal(records[1].native, { 2, 2, "d" })
equal(records[1].context, { 2, "d" })
equal(api.nvim_win_get_cursor(0), { 3, 0 })
equal(vim.fn.getreg("d"), "third")

local synchronous = {}
actions.register({
  id = "fixture.sync", en = "Synchronous command", zh = "同步命令", command = "FixtureSync",
  run = function(ctx) synchronous[#synchronous + 1] = ctx.ex.name end,
})
actions.register({
  id = "fixture.choice", en = "Synchronous choice", zh = "同步选择", command = { name = "FixtureChoice", nargs = "?" },
  run = function(ctx) synchronous[#synchronous + 1] = ctx.ex.args end,
})
vim.cmd("FixtureSync")
equal(synchronous, { "FixtureSync" })
vim.cmd("FixtureChoice zh-CN")
equal(synchronous, { "FixtureSync", "zh-CN" })

print(("action_counts: %d checks passed"):format(checks))
