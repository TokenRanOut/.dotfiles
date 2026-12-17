-- Run with: nvim -u NONE -i NONE -n -l tests/action_contract.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
local bindings = require("editor.bindings")
local context = require("editor.actions.context")
local registry = require("editor.actions.registry")
require("editor.editing").setup()

local checks = 0
local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local function keys(value)
  api.nvim_feedkeys(vim.keycode(value), "xt", false)
end

local function reset()
  keys("<Esc>")
  vim.bo.modifiable = true
  api.nvim_buf_set_lines(0, 0, -1, false, { "alpha omega", "second row", "third row", "fourth row" })
  api.nvim_win_set_cursor(0, { 1, 0 })
end

local function find(name, ctx)
  for _, item in ipairs(registry.items(ctx)) do
    if item.en == name then return item end
  end
  error("Missing action: " .. name)
end

local function run(name, ctx)
  context.leave_visual()
  context.execute(find(name, ctx), ctx)
  keys("")
end

reset()
local ctx = context.capture()
ctx.count, ctx.register = 2, "a"
run("Copy current line", ctx)
equal(vim.fn.getreg("a"), "alpha omega\nsecond row\n")
equal(vim.fn.getregtype("a"), "V")
equal(find("Copy current line", context.capture()).category, "edit")
equal(find("Cut current line", context.capture()).category, "edit")
run("Cut current line", ctx)
equal(api.nvim_buf_get_lines(0, 0, -1, false), { "third row", "fourth row" })
equal(vim.fn.getreg("a"), "alpha omega\nsecond row\n")

for _, selection in ipairs({ "v4l", "Vj", "<C-v>j2l", "4lv4h", "jVk", "j2l<C-v>k2h" }) do
  reset()
  keys(selection)
  ctx = context.capture()
  ctx.register = "b"
  keys('"ay')
  local expected = { vim.fn.getreg("a"), vim.fn.getregtype("a") }
  vim.fn.setreg("b", "")
  run("Copy selected text", ctx)
  equal({ vim.fn.getreg("b"), vim.fn.getregtype("b") }, expected)
end

reset()
keys("v4l")
ctx = context.capture()
ctx.count, ctx.register = 0, "b"
run("Copy current line", ctx)
equal(vim.fn.getreg("b"), "alpha omega\n")
equal(api.nvim_get_mode().mode, "n")

reset()
local seen
bindings.action("Contract callback", "契约回调", function(execution)
  seen = { vim.v.count, vim.v.register, execution.count, execution.register }
end, { mode = "n", shortcut = "<F20>" })
ctx = context.capture()
ctx.count, ctx.register = 3, "c"
run("Contract callback", ctx)
equal(seen, { 3, "c", 3, "c" })

bindings.action("Contract expression", "契约表达式", function()
  seen = { vim.v.count, vim.v.register }
  return "yy"
end, { mode = "n", shortcut = "<F21>", expr = true })
run("Contract expression", ctx)
equal(seen, { 3, "c" })
equal(vim.fn.getreg("c"), "alpha omega\nsecond row\nthird row\n")

bindings.action("Contract string expression", "字符串表达式", '"yy"', {
  mode = "n", shortcut = "<F22>", expr = true, replace_keycodes = false,
})
run("Contract string expression", ctx)
equal(vim.fn.getreg("c"), "alpha omega\nsecond row\nthird row\n")

local remapped = 0
vim.keymap.set("n", "yy", function() remapped = remapped + 1 end)
ctx = context.capture()
run("Copy current line", ctx)
equal(remapped, 0)
bindings.action("Contract recursive", "递归映射", "yy", {
  mode = "n", shortcut = "<F23>", remap = true,
})
run("Contract recursive", ctx)
equal(remapped, 1)
vim.keymap.del("n", "yy")

vim.keymap.set("n", "<Plug>(ContractTarget)", "yy")
bindings.action("Contract plug", "Plug 映射", "<Plug>(ContractTarget)", {
  mode = "n", shortcut = "<F26>",
})
ctx.count, ctx.register = 2, "g"
run("Contract plug", ctx)
equal(vim.fn.getreg("g"), "alpha omega\nsecond row\n")

for _, replace in ipairs({ true, false }) do
  bindings.action("Contract keycodes", "表达式按键编码", function()
    return replace and "<Home>" or vim.keycode("<Home>")
  end, { mode = "n", shortcut = "<F27>", expr = true, replace_keycodes = replace })
  api.nvim_win_set_cursor(0, { 1, 5 })
  run("Contract keycodes", context.capture())
  equal(api.nvim_win_get_cursor(0), { 1, 0 })
end

bindings.map("<F24>", "Contract mapped", "已绑定动作", function()
  seen = { vim.v.count, vim.v.register }
  return "yy"
end, { expr = true })
ctx.count, ctx.register = 2, "d"
run("Contract mapped", ctx)
equal(seen, { 2, "d" })
equal(vim.fn.getreg("d"), "alpha omega\nsecond row\n")
keys('"d2<F24>')
equal(seen, { 2, "d" })

-- 原生选择器沿用可用性排序，即使禁用动作的名称精确命中。
local select = vim.ui.select
vim.ui.select = function(items)
  equal(items[2].label, "Fixture ready")
  equal(items[3].reason, "Paused")
end
require("editor.actions.picker").open({
  { en = "Fixture", zh = "暂停", label = "Fixture", text = "Fixture", reason = "Paused" },
  { en = "Fixture ready", zh = "可用", label = "Fixture ready", text = "Fixture ready" },
}, "Fixture", function() error("Unexpected confirmation") end)
vim.ui.select = select

-- 面板确认使用同一执行契约；替身仅替换候选列表的绘制。
package.loaded["editor.actions.picker"] = {
  open = function(items, _, confirm)
    for _, item in ipairs(items) do
      if item.en == "Copy current line" then return confirm(item) end
    end
    error("Missing palette action")
  end,
}
reset()
ctx = context.capture()
ctx.count, ctx.register = 2, "f"
require("editor.actions").open("", ctx)
keys("")
equal(vim.fn.getreg("f"), "alpha omega\nsecond row\n")

reset()
local allowed = true
bindings.action("Contract availability", "动作可用性", function() error("Guard was bypassed") end, {
  mode = "n", shortcut = "<F25>", when = function() return allowed, "Action paused" end,
})
ctx = context.capture()
local guarded = find("Contract availability", ctx)
allowed = false
local notify = vim.notify
vim.notify = function(message) equal(message, "Action paused") end
context.execute(guarded, ctx)
vim.notify = notify

-- 菜单从真实注册表构建，并经键盘入口执行子菜单动作。
require("editor.actions.mouse_menu").setup()
local source = api.nvim_get_current_win()
local getmousepos = vim.fn.getmousepos
vim.fn.getmousepos = function()
  return { winid = source, line = 1, column = 1, screenrow = 1, screencol = 1 }
end
keys('"e2<RightMouse>')
assert(vim.wait(1000, function() return api.nvim_get_current_win() ~= source end))
local function menu_row(label)
  for index, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
    if line:find(label, 1, true) then return index end
  end
  error("Missing menu row: " .. label)
end
api.nvim_win_set_cursor(0, { menu_row("Edit"), 0 })
keys("<CR>")
assert(menu_row("Copy current line") > 1)
api.nvim_win_set_cursor(0, { menu_row("Cut current line"), 0 })
keys("<CR>")
equal(api.nvim_get_current_win(), source)
equal(api.nvim_get_current_line(), "third row")
equal(vim.fn.getreg("e"), "alpha omega\nsecond row\n")
vim.fn.getmousepos = getmousepos

-- 保留真实的工具路由、启动快照、最近测试和输出状态，只替换外部插件。
package.loaded.lazy = { plugins = function()
  return { { name = "neotest", dir = "." }, { name = "intellij-server.nvim", dir = "." },
    { name = "auto-session", dir = "." } }
end }
local tools = require("editor.tools")
local result, output
package.loaded["editor.views"] = {
  toggle = function(view) output = view.kind end,
  show_intellij_build_log = function() output = "intellij" end,
}
package.loaded["editor.analysis"] = {
  current = function() if vim.bo.filetype == "java" then return { name = "intellij-server" } end end,
  selection = function() return { name = "intellij-server" } end,
}
package.loaded["editor.integrations.tools_tests"] = {
  start = function(launch, scope, debugging, adapter, started)
    result = { launch.buf, launch.win, scope, debugging, adapter }
    started({ launch.file })
  end,
  rerun = function(args) result = args end,
}
api.nvim_create_user_command("IntellijServerTest", function(args)
  result = { args.args, args.bang }
end, { nargs = "?", bang = true })
bindings.action("Rerun last test", "重跑上次测试", function() tools.run({ last = true }) end,
  { id = "tools.test.last", mode = "n" })
vim.keymap.set("n", "<F28>", "<Cmd>Neotest run file<CR>")
api.nvim_create_user_command("DapStepOver", function() error("Bypassed step guard") end, {})
vim.keymap.set("n", "<F29>", "<Cmd>DapStepOver<CR>")
bindings.action("Step over", "单步跳过", function() end, { id = "tools.debug.step_over", mode = "n",
  when = function() return false, "Pause first" end })
api.nvim_buf_set_name(0, vim.fn.tempname() .. ".py")
vim.bo.filetype = "python"
ctx = context.capture()
local steps = {}
for _, item in ipairs(registry.items(ctx)) do
  if item.text:find("DapStepOver", 1, true) then steps[#steps + 1] = { item.id, item.reason } end
end
equal(steps, { { "tools.debug.step_over", "Pause first" } })
run("Neotest: run tests in current file", ctx)
equal(result, { ctx.buf, ctx.win, "file", false, "neotest-python" })
tools.test_output()
equal(output, "neotest-output-panel")
run("Rerun last test", ctx)
equal(result, { api.nvim_buf_get_name(0) })
vim.bo.filetype = "java"
run("IntelliJ: debug module tests", ctx)
equal(result, { "module", true })
tools.test_output()
equal(output, "intellij")
result = nil
run("Rerun last test", ctx)
equal(result, { "module", true })
run("IntelliJ: test current file", ctx)
equal(result, { "file", false })

package.loaded["auto-session"] = { session_exists_for_cwd = function() return true end }
bindings.action("Save project session", "保存项目会话", require("editor.workspace").save,
  { id = "workspace.save", mode = "n" })
vim.bo.modified = false
local restore = find("Restore session for current directory", ctx)
equal(restore.reason, nil)
equal(find("Save project session", ctx).reason, nil)
local draft = api.nvim_create_buf(false, true)
api.nvim_buf_set_lines(draft, 0, -1, false, { "draft" })
vim.bo[draft].modified = false
equal(find("Save project session", ctx).reason ~= nil, true)
equal(find("Restore session for current directory", ctx).reason ~= nil, true)
equal(require("editor.actions").available(restore, ctx), false)

print(("action_contract: %d checks passed"):format(checks))
