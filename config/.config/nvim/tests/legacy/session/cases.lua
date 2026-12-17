local api = vim.api
local box = assert(vim.env.SESSION_TEST_BOX, "请通过同目录的 run.sh 运行隔离用例")
assert(vim.env.HOME == box .. "/home" and vim.fn.stdpath("state") == box .. "/state/nvim")
vim.opt.runtimepath:prepend(vim.env.SESSION_TEST_CONFIG)
vim.o.hidden = true

local nav = require("editor.nav")
local session = require("editor.session")
local store = require("editor.session.store")
local bookmarks = require("editor.session.bookmarks")
local pick = require("editor.pick")
local first, second = box .. "/项目甲", box .. "/项目乙"
local doc = first .. "/文档"
vim.fn.mkdir(first)
vim.fn.mkdir(second)
assert(vim.fn.writefile({ "第一行", "第二行" }, doc) == 0)
nav.setup()
nav.set_root(first)
require("editor.commands").setup()
session.setup()

local function equal(actual, expected, message)
  assert(vim.deep_equal(actual, expected), message .. "：" .. vim.inspect(actual))
end

local current_picker
local open = pick.open
pick.open = function(opts)
  current_picker = open(opts)
  return current_picker
end
local function choose(index)
  local picker = current_picker
  current_picker = nil
  picker:finish(index and picker.items[index])
  assert(vim.wait(1000, function() return not api.nvim_win_is_valid(picker.input_win) end), "选择框未关闭")
end

local function project_cases()
  local win, buf = nav.open({ path = doc })
  api.nvim_buf_set_lines(buf, 0, 1, false, { "待保存" })
  assert(store.write("recent-projects", nil, { second }))
  local function unchanged()
    equal(nav.root(), first, "根目录")
    equal(api.nvim_get_current_win(), win, "文档窗口")
    equal(vim.fn.readfile(doc)[1], "第一行", "取消后磁盘内容")
    equal(store.read("sessions", first), nil, "取消后会话记录")
    equal(store.read("recent-projects"), { second }, "取消后最近项目")
    assert(vim.bo[buf].modified)
  end

  session.projects()
  equal(current_picker.opts.title, "最近项目", "先选择目标")
  choose(nil)
  unchanged()
  assert(session.open_project(first))
  equal(current_picker, nil, "同项目无需确认")
  session.projects()
  choose(2)
  equal(current_picker.items[current_picker.index].label, "取消", "默认选项")
  choose(1)
  unchanged()

  equal(session.open_project(second), nil, "等待异步确认")
  api.nvim_buf_set_lines(buf, 0, 1, false, { "新的修改" })
  choose(2)
  unchanged()
  session.open_project(second)
  assert(vim.uv.fs_rename(doc, doc .. ".old"))
  choose(2)
  assert(not vim.uv.fs_stat(doc), "确认期间移走的文件不能被重建")
  assert(vim.uv.fs_rename(doc .. ".old", doc))
  unchanged()
  session.open_project(second)
  local draft = api.nvim_create_buf(true, false)
  api.nvim_buf_set_lines(draft, 0, -1, false, { "新草稿" })
  choose(2)
  unchanged()
  api.nvim_buf_delete(draft, { force = true })

  session.open_project(second)
  assert(vim.uv.fs_rename(second, second .. ".old"))
  choose(2)
  unchanged()
  assert(vim.uv.fs_rename(second .. ".old", second))
  session.open_project(second)
  choose(2)
  equal(vim.fn.readfile(doc)[1], "新的修改", "确认后保存")
  equal(nav.root(), second, "确认后切换目录")
  assert(session.open_project(first), "无修改时同步切换")
  equal(current_picker, nil, "无修改无需确认")
  equal(api.nvim_buf_get_name(0), doc, "恢复原项目文档")
end

local function bookmark_cases()
  api.nvim_win_set_cursor(0, { 1, 0 })
  bookmarks.add("入口")
  api.nvim_win_set_cursor(0, { 2, 0 })
  bookmarks.add("入口")
  equal(current_picker.items[current_picker.index].label, "取消", "书签覆盖默认取消")
  choose(1)
  local function marks() return store.read("bookmarks", first) end
  equal(marks()[1].lnum, 1, "取消覆盖保留书签")

  bookmarks.add("入口")
  local other = marks()
  other[1].col = 4
  assert(store.write("bookmarks", first, other))
  choose(2)
  equal(marks(), other, "同名书签已变化时保留最新位置")
  bookmarks.add("入口")
  nav.set_root(second)
  choose(2)
  equal(marks(), other, "项目已变化时保留书签")
  nav.set_root(first)
  bookmarks.add("入口")
  other[2] = { name = "另一处", path = doc, lnum = 2, col = 1 }
  assert(store.write("bookmarks", first, other))
  choose(2)
  equal(marks(), { { name = "入口", path = doc, lnum = 2, col = 1 }, other[2] }, "只覆盖已确认的书签")
end

local function exit_case(ui, quit, file)
  local args = {
    vim.v.progpath, ui and "--embed" or "--headless", "-u", "NONE", "-i", "NONE", "-n", "--noplugin",
    "--cmd", "lua vim.opt.runtimepath:prepend(vim.env.SESSION_TEST_CONFIG); require('editor.session').setup()",
    "-c", quit,
  }
  if file then vim.list_extend(args, { "--", file }) end
  if ui then
    local code
    local job = vim.fn.jobstart(args, { cwd = first, rpc = true, on_exit = function(_, result) code = result end })
    assert(job > 0)
    vim.rpcrequest(job, "nvim_ui_attach", 100, 32, { rgb = true, ext_linegrid = true })
    assert(vim.wait(5000, function() return code ~= nil end), "有界面进程未退出")
    equal(code, 0, "有界面进程退出码")
  else
    local result = vim.system(args, { cwd = first, text = true }):wait(5000)
    equal(result.code, 0, result.stderr)
  end
end

local function exit_cases()
  assert(session.save(), "无界面进程仍可显式保存")
  local saved = store.read("sessions", first)
  equal(saved[1].layout.path, doc, "显式保存的布局")
  local after_enter = "autocmd VimEnter * lua vim.schedule(function() vim.cmd.qa() end)"
  for _, case in ipairs({ { false, "qa" }, { true, "qa" }, { true, "autocmd VimEnter * qa" }, { false, after_enter } }) do
    exit_case(case[1], case[2])
    equal(store.read("sessions", first), saved, "无界面或启动未完成时保留会话")
  end
  local next_doc = first .. "/交互文档"
  assert(vim.fn.writefile({ "正常退出" }, next_doc) == 0)
  exit_case(true, after_enter, next_doc)
  equal(store.read("sessions", first)[1].layout.path, next_doc, "交互启动完成后自动保存")
end

project_cases()
bookmark_cases()
exit_cases()
print("通过：项目切换、命名书签和退出保存（隔离 XDG，含嵌入式 UI）")
