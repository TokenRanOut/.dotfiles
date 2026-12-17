-- Run with: nvim -u NONE -i NONE -n -l tests/action_native_input.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
local actions = require("editor.actions")
local context = require("editor.actions.context")
local checks = 0

local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local function keys(value)
  api.nvim_feedkeys(vim.keycode(value), "xt", false)
end

local source, source_buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
vim.cmd.vnew()
local other = api.nvim_get_current_win()
api.nvim_buf_set_lines(0, 0, -1, false, { "other first", "other second", "other third" })
api.nvim_set_current_win(source)
local function reset(lines, row)
  keys("<Esc>")
  api.nvim_set_current_win(source)
  api.nvim_buf_set_lines(source_buf, 0, -1, false, lines or { "first", "second", "third", "fourth", "fifth" })
  api.nvim_win_set_cursor(source, { row or 1, 0 })
  api.nvim_win_set_cursor(other, { 1, 0 })
end

local recorded
local function record(ctx)
  recorded = { ctx.count, ctx.register, vim.v.count, vim.v.count1, vim.v.register, api.nvim_get_current_win() }
end
vim.keymap.set("n", "<Plug>(NativeInputStep)", "j")
local commands = {
  { name = "NativeFunction", run = function(ctx)
    record(ctx)
    local row = api.nvim_win_get_cursor(0)[1] + vim.v.count1
    api.nvim_win_set_cursor(0, { row, 0 })
  end },
  { name = "NativeRhs", rhs = "j" },
  { name = "NativeExpression", expr = true, run = function(ctx) record(ctx); return "j" end },
  { name = "NativePlug", rhs = "<Plug>(NativeInputStep)" },
}
for _, spec in ipairs(commands) do
  actions.register(vim.tbl_extend("force", spec, {
    id = "input." .. spec.name, en = spec.name, zh = spec.name, mode = "n",
    command = { name = spec.name, count = 0, register = true },
  }))
  reset()
  vim.cmd("2" .. spec.name .. " a")
  equal(api.nvim_win_get_cursor(source), { 3, 0 })
  if spec.run then equal(recorded, { 2, "a", 2, 2, "a", source }) end
  api.nvim_set_current_win(other)
  keys("")
  equal(api.nvim_win_get_cursor(source), { 3, 0 })
  equal(api.nvim_win_get_cursor(other), { 1, 0 })
end

local order = {}
api.nvim_create_user_command("NativeSequence", function()
  order[#order + 1] = "before"
  vim.cmd("2NativeFunction a")
  order[#order + 1] = { "after", api.nvim_get_current_win(), api.nvim_win_get_cursor(0) }
  api.nvim_set_current_win(other)
  order[#order + 1] = "switch"
end, {})
vim.keymap.set("n", "<F30>", function() order[#order + 1] = "tail" end)
reset()
keys(":NativeSequence<CR><F30>j")
equal(order, { "before", { "after", source, { 3, 0 } }, "switch", "tail" })
equal(api.nvim_win_get_cursor(other), { 2, 0 })
equal(api.nvim_win_get_cursor(source), { 3, 0 })

local paused, confirm, palette_id
package.loaded["editor.actions.picker"] = {
  open = function(items, id, done)
    for _, item in ipairs(items) do
      if item.id == id then
        confirm = function(cancel)
          if cancel then return done() end
          return done(item)
        end
        if not paused then confirm() end
        return
      end
    end
    error("Missing palette action: " .. id)
  end,
}
vim.keymap.set("n", "<F25>", function() actions.open(palette_id) end)
actions.register({
  id = "input.paste", en = "Native paste", zh = "原生粘贴", keys = "<F24>", mode = "n", rhs = "p",
  command = { name = "NativePaste", count = 0, register = true },
})
palette_id = "input.paste"
for _, expression in ipairs({ "1+1", '"one\\ntwo"', "['one', 'two']" }) do
  reset({ "x", "tail" })
  keys('"=' .. expression .. "<CR>p")
  local expected = api.nvim_buf_get_lines(source_buf, 0, -1, false)
  for _, entry in ipairs({ "<F24>", "<F25>", ":NativePaste<CR>" }) do
    reset({ "x", "tail" })
    keys('"=' .. expression .. "<CR>" .. entry)
    equal(api.nvim_buf_get_lines(source_buf, 0, -1, false), expected)
    equal(vim.fn.getreg("=", 1), expression)
    equal(api.nvim_get_mode().mode, "n")
  end
  reset({ "x", "tail" })
  vim.keymap.set("n", "<F29>", function()
    vim.cmd("NativePaste")
    equal(api.nvim_buf_get_lines(source_buf, 0, -1, false), expected)
  end)
  keys('"=' .. expression .. "<CR><F29>")
end

local evaluations, evaluated_at = 0, nil
_G.NativeInputExpression = function()
  evaluations = evaluations + 1
  evaluated_at = { api.nvim_get_current_win(), vim.fn.line(".") }
  return "value" .. evaluations .. ":" .. vim.fn.line(".")
end
paused = true
reset({ "first", "x", "third" }, 2)
keys('"=v:lua.NativeInputExpression()<CR><F25>')
equal(evaluations, 0)
equal(vim.fn.getreg("=", 1), "v:lua.NativeInputExpression()")
api.nvim_win_set_cursor(source, { 1, 0 })
api.nvim_set_current_win(other)
vim.fn.setreg("=", "99")
confirm()
keys("")
equal(evaluations, 1)
equal(evaluated_at, { source, 2 })
equal(api.nvim_buf_get_lines(source_buf, 0, -1, false), { "first", "xvalue1:2", "third" })
equal(vim.fn.getreg("=", 1), "v:lua.NativeInputExpression()")
evaluations = 0
reset({ "first", "x", "third" }, 2)
keys('"=v:lua.NativeInputExpression()<CR><F25>')
confirm(true)
keys("")
equal(evaluations, 0)
equal(api.nvim_buf_get_lines(source_buf, 0, -1, false), { "first", "x", "third" })
paused = false

local invocation, submitted
api.nvim_create_autocmd("CmdlineLeave", {
  pattern = ":", callback = function() submitted = vim.fn.getcmdline() end,
})
for index, nargs in ipairs({ "1", "+" }) do
  local name, key = "NativeArguments" .. index, index == 1 and "<F26>" or "<F27>"
  local id = "input.arguments" .. index
  actions.register({
    id = id, en = name, zh = name, keys = key, mode = { "n", "x" },
    command = { name = name, nargs = nargs, count = 0, register = true },
    run = function(ctx)
      invocation = { ctx.count, ctx.register, vim.v.count, vim.v.count1, vim.v.register, ctx.ex.args }
      api.nvim_win_set_cursor(0, { api.nvim_win_get_cursor(0)[1] + vim.v.count1, 0 })
    end,
  })
  palette_id = id
  for _, entry in ipairs({ key, "<F25>", "command" }) do
    reset()
    invocation, submitted = nil, nil
    if entry == "command" then
      vim.cmd("3" .. name .. " a payload words")
    else
      keys('"a3' .. entry .. "payload words<CR>")
      equal(submitted, "3" .. name .. " a payload words")
    end
    equal(invocation, { 3, "a", 3, 3, "a", "payload words" })
    equal(api.nvim_win_get_cursor(source), { 4, 0 })
  end
  reset()
  invocation = nil
  keys('"=1+1<CR>3' .. key .. "payload<CR>")
  equal(invocation, { 3, "=", 3, 3, "=", "payload" })
  equal(submitted, "3" .. name .. ' " payload')
  equal(vim.fn.getreg("=", 1), "1+1")
  reset()
  keys(key .. "payload<CR>")
  equal(invocation, { 0, '"', 0, 1, '"', "payload" })
  equal(submitted, "0" .. name .. ' " payload')
end

reset({ "alpha omega", "second row", "third row" })
keys("j2l<C-v>k2h")
local selection = context.capture()
invocation = nil
keys('"a3<F26><Esc>')
assert(vim.wait(1000, function() return api.nvim_get_mode().mode == selection.mode end))
local restored = context.capture()
equal(invocation, nil)
equal({ restored.win, restored.buf, restored.mode, restored.anchor, restored.cursor }, {
  selection.win, selection.buf, selection.mode, selection.anchor, selection.cursor,
})

print(("action_native_input: %d checks passed"):format(checks))
