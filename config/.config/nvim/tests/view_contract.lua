-- Run with: nvim -u NONE -i NONE -n -l tests/view_contract.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
vim.o.hidden = true
local checks = 0
local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local session
local dap = { listeners = { on_session = {} }, session = function() return session end }
package.loaded.dap = dap
require("editor.features.tools").setup()
local actions = require("editor.actions")
local function session_keys(active)
  for _, suffix in ipairs({ "n", "i", "O", "t", "f", "v" }) do
    equal(vim.fn.maparg("<leader>d" .. suffix, "n") ~= "", active)
  end
end
session_keys(false)
session = { initialized = true }
dap.listeners.on_session["editor.keys"](nil, session)
assert(vim.wait(500, function() return vim.fn.maparg("<leader>dt", "n") ~= "" end))
session_keys(true)
equal(actions.available("tools.debug.step_over"), false)
session.stopped_thread_id = 1
equal(actions.available("tools.debug.step_over"), true)
local previous = session
session = nil
dap.listeners.on_session["editor.keys"](previous, nil)
assert(vim.wait(500, function() return vim.fn.maparg("<leader>dt", "n") == "" end))
session_keys(false)
equal(actions.available("tools.debug.step_over"), false)
equal(vim.fn.maparg("<leader>wh", "n"), "")
equal(vim.fn.maparg("q", "n"), "")

for _, ft in ipairs({ "dap-view", "neotest-summary", "neotest-output-panel", "OverseerOutput" }) do
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = ft
  equal(actions.entries(buf, "n")["tools.panel.hide"].keys, { "<leader>wh", "q" })
end
local owned = api.nvim_create_buf(false, true)
vim.bo[owned].modifiable = false
vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = owned })
vim.bo[owned].filetype = "neotest-summary"
equal(actions.entries(owned, "n")["tools.panel.hide"].keys, { "<leader>wh" })

local function buffer(ft)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, { "first", "second", "third", "fourth" })
  vim.bo[buf].filetype, vim.bo[buf].bufhidden = ft, "hide"
  return buf
end

local function show(buf)
  vim.cmd("botright 6split")
  api.nvim_win_set_buf(0, buf)
end

local tasks = {}
for id = 1, 2 do
  local value = { id = id, buf = buffer("OverseerOutput") }
  function value:get_bufnr() return self.buf end
  function value:open_output()
    if vim.bo.filetype == "OverseerOutput" then api.nvim_win_set_buf(0, self.buf) else show(self.buf) end
  end
  tasks[id] = value
end
local history = buffer("OverseerList")
package.loaded.overseer = {
  list_tasks = function() return vim.tbl_values(tasks) end,
  open = function() show(history) end,
  close = function()
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      if api.nvim_win_get_buf(win) == history then api.nvim_win_close(win, true) end
    end
  end,
}
local terminals = {}
for id = 1, 2 do
  local value = { id = id, buf = buffer("snacks_terminal") }
  function value:show() show(self.buf); self.win = api.nvim_get_current_win() end
  function value:focus() api.nvim_set_current_win(self.win) end
  function value:hide() api.nvim_win_close(self.win, true); self.win = nil end
  terminals[id] = value
end
_G.Snacks = {
  picker = { get = function() return {} end },
  terminal = { list = function() return terminals end },
}
local views = require("editor.views")
views.setup()
local source = api.nvim_get_current_win()
for id = 1, 2 do
  local ref = { kind = "task-output", task_id = id }
  views.show(ref)
  api.nvim_win_set_cursor(0, { id + 1, 2 })
  views.hide()
  equal(api.nvim_get_current_win(), source)
  equal(views.last(), ref)
end
views.restore({ kind = "task-output", task_id = 1 })
equal(api.nvim_win_get_cursor(0), { 2, 2 })
equal(api.nvim_win_get_buf(0), tasks[1].buf)
local returned = views.show({ kind = "task-output", task_id = 1 })
returned.task_id = 2
equal(views.last().task_id, 1)
api.nvim_win_set_cursor(0, { 4, 1 })
views.show({ kind = "task-output", task_id = 2 })
views.hide()
views.restore({ kind = "task-output", task_id = 1 })
equal(api.nvim_win_get_cursor(0), { 4, 1 })
views.toggle({ kind = "task-output", task_id = 1 })
equal(api.nvim_get_current_win(), source)

local original = tasks[1].buf
tasks[1].buf = buffer("OverseerOutput")
api.nvim_buf_delete(original, { force = true })
views.restore()
equal(api.nvim_get_current_buf(), tasks[1].buf)
equal(views.current(), { kind = "task-output", task_id = 1 })
views.hide()
tasks[1] = nil
local notify = vim.notify
vim.notify = function() end
equal(views.restore(), false)
vim.notify = notify
equal(api.nvim_get_current_win(), source)

for id = 1, 2 do
  views.show({ kind = "terminal", instance = id })
  api.nvim_win_set_cursor(0, { id + 1, 1 })
  views.hide()
end
views.restore({ kind = "terminal", instance = 1 })
equal(api.nvim_get_current_buf(), terminals[1].buf)
equal(api.nvim_win_get_cursor(0), { 2, 1 })
views.hide()
views.restore({ kind = "terminal", instance = 2 })
equal(api.nvim_get_current_buf(), terminals[2].buf)
equal(api.nvim_win_get_cursor(0), { 3, 1 })
views.hide()

vim.fn.setqflist({}, " ", { title = "first", items = { { bufnr = api.nvim_win_get_buf(source), lnum = 1, text = "first result" } } })
local first = vim.fn.getqflist({ id = 0 }).id
views.show({ kind = "quickfix", id = first })
views.hide()
vim.fn.setqflist({}, " ", { title = "second", items = { { lnum = 1, text = "second result" } } })
views.restore({ kind = "quickfix", id = first })
equal(vim.fn.getqflist({ id = 0 }).id, first)
views.hide()
local last = views.last()
local log_buf = buffer("intellij-build-log")
api.nvim_create_user_command("IntellijServerBuildLog", function()
  local win = vim.fn.win_findbuf(log_buf)[1]
  if win then api.nvim_set_current_win(win) else show(log_buf) end
end, {})
views.show_intellij_build_log()
local log_window = api.nvim_get_current_win()
equal(api.nvim_get_current_buf(), log_buf)
equal(views.last(), last)
vim.cmd.tabnew()
local other_tab = api.nvim_get_current_tabpage()
views.show_intellij_build_log()
equal(api.nvim_get_current_win(), log_window)
equal(vim.fn.win_findbuf(log_buf), { log_window })
api.nvim_win_close(log_window, true)
api.nvim_set_current_tabpage(other_tab)
vim.cmd.tabclose()
vim.cmd.tabnew()
equal(views.last(), nil)
views.restore()
equal(views.current(), { kind = "tasks" })
views.hide()
vim.cmd.tabclose()
equal(views.last(), last)
print("view contract: " .. checks .. " checks passed")
