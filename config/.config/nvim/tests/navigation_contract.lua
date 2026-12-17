-- Run with: nvim -u NONE -i NONE -n -l tests/navigation_contract.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local api = vim.api
local navigation = require("editor.navigation")
vim.o.hidden = true
local checks = 0
local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  checks = checks + 1
end

local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")
root = assert(vim.uv.fs_realpath(root))
local path = root .. "/target [one].txt"
vim.fn.writefile({ "first", "second", "\talpha beta", "last" }, path)
local origin = api.nvim_get_current_buf()
api.nvim_buf_set_lines(origin, 0, -1, false, { "source", "anchor" })
api.nvim_win_set_cursor(0, { 2, 0 })
local source = navigation.capture()
local target = { resource = { path = path }, location = { cursor = { 3, 2 } } }
equal(navigation.open(target, source), true)
equal(api.nvim_buf_get_name(0), path)
equal(api.nvim_win_get_cursor(0), { 3, 2 })
equal(target.resource, { path = path })
navigation.back()
equal(api.nvim_get_current_buf(), origin)
equal(api.nvim_win_get_cursor(0), { 2, 0 })
navigation.open(target, navigation.capture(), { tag = "anchor" })
local tag = vim.fn.gettagstack().items[1]
equal(tag.tagname, "anchor")
equal(tag.from, { origin, 2, 1, 0 })
vim.cmd("normal! " .. vim.keycode("<C-t>"))
equal(api.nvim_get_current_buf(), origin)

local complete, canceled
navigation.open({ resource = { path = path }, location = { resolve = function(done)
  complete = done
  return function() canceled = true end
end } }, navigation.capture())
local replacement = api.nvim_create_buf(true, false)
api.nvim_win_set_buf(0, replacement)
equal(canceled, true)
complete({ cursor = { 4, 0 } })
equal(api.nvim_get_current_buf(), replacement)
equal(navigation.open(target, source), false)

local window_canceled = false
vim.cmd.vsplit()
navigation.open({ resource = { path = path }, location = { resolve = function()
  return function() window_canceled = true end
end } })
vim.cmd.close()
equal(window_canceled, true)

local first, second, first_canceled = nil, nil, false
navigation.open({ resource = { path = path }, location = { resolve = function(done)
  first = done
  return function() first_canceled = true end
end } })
navigation.open({ resource = { path = path }, location = { resolve = function(done) second = done end } })
equal(first_canceled, true)
first({ cursor = { 1, 0 } })
equal(api.nvim_get_current_buf(), replacement)
second({ resource = { uri = vim.uri_from_fname(path) }, location = { cursor = { 4, 0 } } })
equal(api.nvim_win_get_cursor(0), { 4, 0 })
second({ cursor = { 2, 0 } })
equal(api.nvim_win_get_cursor(0), { 4, 0 })

local loaded = 0
api.nvim_create_autocmd("BufReadCmd", { pattern = "contract://*", callback = function(ev)
  loaded = loaded + 1
  api.nvim_buf_set_lines(ev.buf, 0, -1, false, { "dependency", "class Target", "member" })
end })
local uri = "contract://archive.jar/Target.class"
navigation.open({ resource = { uri = uri }, location = { cursor = { 2, 6 } } })
equal(loaded, 1)
equal(api.nvim_buf_get_name(0), uri)
equal(api.nvim_win_get_cursor(0), { 2, 6 })
local dependency = api.nvim_get_current_buf()
navigation.open({ resource = { buf = dependency }, location = { cursor = { 3, 2 } } })
equal(loaded, 1)
equal(api.nvim_win_get_cursor(0), { 3, 2 })

for _, case in ipairs({
  { quickfix = { pattern = "alpha", lnum = 1, col = 8 }, expected = { 3, 1 } },
  { quickfix = { lnum = 3, col = 10, vcol = 1 }, expected = { 3, 2 } },
  { quickfix = { lnum = 3 }, expected = { 3, 1 } },
  { quickfix = { lnum = 10, col = 10 }, expected = { 4, 3 } },
  { quickfix = { pattern = "^last$", lnum = 0, col = 0 }, expected = { 4, 0 } },
}) do
  local target = { resource = { path = path }, location = { quickfix = case.quickfix } }
  local previous_buf, previous_view = api.nvim_get_current_buf(), vim.fn.winsaveview()
  equal(navigation.position(target), case.expected)
  equal(api.nvim_get_current_buf(), previous_buf)
  equal(vim.fn.winsaveview(), previous_view)
  navigation.open(target)
  equal(api.nvim_win_get_cursor(0), case.expected)
end

vim.fn.setqflist({}, " ", { items = { { filename = path, lnum = 2, col = 2 } } })
vim.cmd.copen()
source = navigation.capture()
vim.fn.setqflist({}, " ", { items = { { filename = path, lnum = 3, col = 1 } } })
equal(navigation.open(target, source), false)
vim.cmd.cclose()

for _, local_list in ipairs({ false, true }) do
  local owner = api.nvim_get_current_win()
  local items = {
    { filename = path, lnum = 1, col = 1 }, { filename = path, lnum = 2, col = 2 }, { filename = path, lnum = 4, col = 1 },
  }
  if local_list then vim.fn.setloclist(owner, {}, " ", { items = items })
  else vim.fn.setqflist({}, " ", { items = items }) end
  local function selection()
    return local_list and vim.fn.getloclist(owner, { id = 0, idx = 0 }) or vim.fn.getqflist({ id = 0, idx = 0 })
  end
  local id = selection().id
  vim.cmd(local_list and "lopen" or "copen")
  api.nvim_win_set_cursor(0, { 2, 0 })
  equal(navigation.open({ resource = { path = path }, location = { quickfix = items[2] } }), true)
  equal(selection(), { id = id, idx = 2 })
  equal(api.nvim_win_get_cursor(0), { 2, 1 })
  vim.cmd(local_list and "lnext" or "cnext")
  equal(selection(), { id = id, idx = 3 })
  equal(api.nvim_win_get_cursor(0), { 4, 0 })
  vim.cmd(local_list and "lclose" or "cclose")
end

local closed = 0
navigation.confirm()({ close = function() closed = closed + 1 end }, {
  file = "ignored.txt", pos = { 1, 0 },
  editor_target = { resource = { buf = dependency }, location = { cursor = { 2, 1 } } },
})
assert(vim.wait(1000, function() return api.nvim_get_current_buf() == dependency end))
equal(closed, 1)
equal(api.nvim_win_get_cursor(0), { 2, 1 })

navigation.open({ resource = { path = path }, location = { cursor = { 2, 0 } } })
local reviewed = api.nvim_get_current_win()
local session = {
  git_root = root, panel = { name = "explorer" }, modified = { absolute = path }, modified_win = reviewed,
}
package.loaded["codediff.ui.lifecycle"] = { get_session = function() return session end }
local review_source = navigation.capture()
assert(review_source.diff)
equal(review_source.diff, { session_id = navigation.snapshot().diff.session_id, tab = api.nvim_get_current_tabpage() })
session.modified_win = nil
equal(navigation.capture().diff, nil)
equal(navigation.valid(review_source), false)
session.modified = nil
equal(navigation.valid(review_source), false)
session.modified, session.modified_win = { absolute = path }, reviewed
navigation.open({ resource = { path = path }, location = { cursor = { 3, 1 } } })
local observed = navigation.snapshot()
local expected = vim.deepcopy(observed.diff.history)
observed.diff.history.index = 99
observed.diff.history[1].cursor[1] = 99
equal(navigation.snapshot().diff.history, expected)
navigation.open({ resource = { uri = uri }, location = { cursor = { 3, 1 } } }, review_source)
equal(api.nvim_get_current_buf(), dependency)
equal(api.nvim_get_current_win() ~= reviewed, true)
equal(api.nvim_buf_get_name(api.nvim_win_get_buf(reviewed)), path)
vim.fn.delete(root, "rf")
print("navigation contract: " .. checks .. " checks passed")
