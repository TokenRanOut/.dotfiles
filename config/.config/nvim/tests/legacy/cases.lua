local api = vim.api

local function picker(t)
  t.until_true("选择窗出现", function() return #t.windows("picker") > 0 end)
end

local function closed(t)
  t.until_true("选择窗与预览均已关闭", function()
    return #t.windows("picker") == 0 and #t.windows("preview") == 0
  end)
end

local function bounded(t, role)
  for _, win in ipairs(t.windows(role)) do
    local w = vim.fn.getwininfo(win)[1]
    assert(w.width > 0 and w.height > 0 and w.wincol >= 1 and w.winrow >= 1
      and w.wincol + w.width - 1 <= t.width and w.winrow + w.height - 1 <= vim.o.lines,
      role .. " 超出屏幕：" .. vim.inspect(w))
  end
end

local function quick(t)
  vim.cmd("Editor files.quick")
  picker(t)
end

local function self_test(t)
  local before = t.origin()
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, { "AcceptanceGrid" })
  local win = api.nvim_open_win(buf, true,
    { relative = "editor", row = 2, col = 3, width = 24, height = 3, border = "single", style = "minimal" })
  vim.w[win].editor_role = "picker"
  bounded(t, "picker")
  assert(t.visible("picker", "AcceptanceGrid"), "浮窗文字未显示在 UI 网格")
  t.keys("iTyped-<Esc>")
  t.until_true("输入反映在实际屏幕上", function() return t.visible("picker", "Typed-AcceptanceGrid") end)
  api.nvim_win_close(win, true)
  t.equal(t.snapshot(), before, "自检关闭浮窗后的编辑视口")
end

local function cancel(t)
  local before = t.origin()
  quick(t)
  t.keys("west")
  t.until_true("候选文件可见", function() return t.visible("picker", "same.txt") end)
  bounded(t, "picker")
  if t.width == 80 then
    t.equal(#t.windows("preview"), 0, "窄屏默认将宽度留给候选列表")
  else
    t.until_true("宽屏预览所选文件的实际内容", function() return t.visible("preview", "west fixture line 01") end)
    bounded(t, "preview")
  end
  t.keys("<Esc>")
  closed(t)
  t.equal(t.snapshot(), before, "取消后窗口、缓冲区、光标和视口")
end

local function duplicate_paths(t)
  local nav = require("editor.nav")
  for _, dir in ipairs({ "west", "east" }) do
    quick(t)
    t.keys("same")
    t.until_true("两个同名条目的目录同时可见", function()
      local found = {}
      for _, row in ipairs(t.rows("picker")) do
        if row:find("same.txt", 1, true) then
          for _, name in ipairs({ "east", "west" }) do
            if row:find(name, 1, true) then found[name] = true end
          end
        end
      end
      return found.east and found.west
    end)
    local win, target
    for _, w in ipairs(t.windows("picker")) do
      local lines = api.nvim_buf_get_lines(api.nvim_win_get_buf(w), 0, -1, false)
      for i, row in ipairs(lines) do
        if row:find("same.txt", 1, true) and row:find(dir, 1, true) then win, target = w, i; break end
      end
    end
    assert(win, "找不到可选择的 " .. dir .. "/same.txt")
    local delta = target - api.nvim_win_get_cursor(win)[1]
    if delta ~= 0 then t.keys((delta > 0 and "<Down>" or "<Up>"):rep(math.abs(delta))) end
    t.equal(api.nvim_win_get_cursor(win)[1], target, "方向键选中正确的同名条目")
    t.keys("<CR>")
    closed(t)
    t.equal(t.path(), t.root .. "/" .. dir .. "/same.txt", "打开所选的完整路径")
    nav.back()
    t.equal(t.path(), t.root .. "/anchor.txt", "从同名文件后退")
  end
end

local function sidebar(t)
  local commands, nav = require("editor.commands"), require("editor.nav")
  local items = commands.items()
  assert(vim.islist(items) and #items > 0, "命令列表为空")
  local ids = {}
  for _, item in ipairs(items) do ids[item.id] = true end
  for _, id in ipairs({ "editor.commands", "files.quick", "files.search", "files.explorer", "tools.test" }) do
    assert(ids[id], "命令面板缺少 " .. id)
  end
  local editor = nav.editor()
  t.equal(editor, api.nvim_get_current_win(), "活动编辑窗口")
  commands.run("files.explorer")
  t.until_true("侧栏显示 fixture 文件", function() return t.visible("sidebar", "anchor.txt") end)
  local win = t.windows("sidebar")[1]
  bounded(t, "sidebar")
  assert(api.nvim_win_get_width(win) < t.width, "侧栏占据了整个屏幕")
  api.nvim_set_current_win(win)
  t.equal(nav.editor(), editor, "从侧栏解析出文件编辑窗口")
end

local function row_with(buf, text)
  for i, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:find(text, 1, true) then return i end
  end
end

local function round_trip(t, source, row, path, line, col)
  local nav = require("editor.nav")
  local win = api.nvim_get_current_win()
  t.equal(api.nvim_get_current_buf(), source, "跳转起点")
  api.nvim_win_set_cursor(win, { row, 0 })
  t.keys("<CR>")
  t.until_true("从结果行进入文件", function() return t.path() == path end)
  t.equal(api.nvim_win_get_cursor(0), { line, col - 1 }, "结果目标的行和列")
  nav.back()
  t.equal(api.nvim_get_current_win(), win, "后退回原窗口")
  t.equal(api.nvim_get_current_buf(), source, "后退回结果文档或任务面板")
  t.equal(api.nvim_win_get_cursor(0), { row, 0 }, "后退回所选条目")
  nav.forward()
  t.equal(t.path(), path, "前进回结果文件")
  t.equal(api.nvim_win_get_cursor(0), { line, col - 1 }, "前进回结果位置")
end

local function search(t)
  local before = t.origin()
  require("editor.commands").run("files.search")
  picker(t)
  t.keys("AcceptanceNeedle")
  t.keys("<CR>")
  closed(t)
  local buf = api.nvim_get_current_buf()
  t.until_true("真实项目搜索返回两个同名文件的匹配行", function()
    return row_with(buf, "east-match") and row_with(buf, "west-match")
  end)
  round_trip(t, buf, row_with(buf, "west-match"), t.root .. "/west/same.txt", 24, 14)
  local nav = require("editor.nav")
  nav.back()
  nav.back()
  t.equal(t.snapshot(), before, "再后退一次回到发起搜索的编辑位置")
end

local function result_document(t)
  local path = t.root .. "/east/same.txt"
  local handle = require("editor.results").open({
    title = "Fixture results", items = { { path = path, lnum = 13, col = 14, text = "east-match" } },
  })
  assert(handle and api.nvim_buf_is_valid(handle.buf), "results.open 必须返回有效的 handle.buf")
  local row = assert(row_with(handle.buf, "east-match"), "结果文档缺少命中行")
  round_trip(t, handle.buf, row, path, 13, 14)
end

local function failed_task(t)
  local editor = api.nvim_get_current_win()
  vim.cmd("Editor tools.test")
  local panel, buf, row
  t.until_true("任务输出和退出码就绪", function()
    panel = t.windows("panel")[1]
    if not panel then return false end
    buf = api.nvim_win_get_buf(panel)
    row = row_with(buf, "west/same.txt:37:10: fixture failure")
    return row and row_with(buf, "退出码：7")
  end)
  bounded(t, "panel")
  assert(vim.fn.getwininfo(panel)[1].winrow > vim.fn.getwininfo(editor)[1].winrow, "任务输出未显示在底部")
  t.equal(api.nvim_get_current_win(), editor, "后台任务写入输出时保持编辑器焦点")
  api.nvim_set_current_win(panel)
  round_trip(t, buf, row, t.root .. "/west/same.txt", 37, 10)
end

local function native_history(t)
  vim.cmd.clearjumps()
  local nav, origin = require("editor.nav"), t.snapshot()
  nav.open({ path = t.root .. "/east/same.txt", lnum = 13, col = 14 })
  t.keys("G")
  local last = api.nvim_buf_line_count(0)
  t.equal(api.nvim_win_get_cursor(0)[1], last, "原生 G 跳到末行")
  t.keys("<C-o>")
  t.equal(api.nvim_win_get_cursor(0), { 13, 13 }, "先撤回文件内的跳转")
  t.keys("<C-i>")
  t.equal(api.nvim_win_get_cursor(0)[1], last, "重做文件内跳转")
  t.keys("2<C-o>")
  t.equal(t.snapshot(), origin, "带计数后退，经过源码位置返回发起文档")
  t.keys("2<C-i>")
  t.equal(t.path(), t.root .. "/east/same.txt", "前进到打开过的文档")
  t.equal(api.nvim_win_get_cursor(0)[1], last, "跨文档前进后可继续原生跳转")
end

local function shared(t)
  local nav = require("editor.nav")
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local path = t.path()
  local disk = vim.fn.readfile(path)
  api.nvim_buf_set_lines(buf, 20, 21, false, { "unsaved in the first split" })
  local accepted
  require("editor.pick").open({
    title = "Open in split", items = { { path = path, lnum = 21, col = 1 } },
    on_accept = function(item, side)
      accepted = side
      nav.open(item, { side = side })
    end,
  })
  picker(t)
  t.keys("<C-v>")
  closed(t)
  t.equal(accepted, true, "Ctrl-V 传入侧开标记")
  local side = api.nvim_get_current_win()
  assert(side ~= win and api.nvim_win_is_valid(win), "必须另开分屏并保留原窗口")
  t.equal(api.nvim_win_get_buf(side), buf, "分屏共用同一缓冲区")
  assert(vim.list_contains(nav.documents(win), buf) and vim.list_contains(nav.documents(side), buf),
    "左右两个编辑组都应包含共享的文档")
  t.equal(api.nvim_get_current_line(), "unsaved in the first split", "分屏看到原窗口的未保存编辑")
  api.nvim_buf_set_lines(0, 20, 21, false, { "also edited in the second split" })
  api.nvim_set_current_win(win)
  t.equal(api.nvim_buf_get_lines(0, 20, 21, false), { "also edited in the second split" }, "原窗口看到分屏修改")
  assert(vim.bo.modified, "切换后保留 modified 标记")
  t.equal(vim.fn.readfile(path), disk, "打开分屏和切换不会写入文件")
end

local function late_search(t)
  local nav = require("editor.nav")
  local handle = require("editor.files").search("AcceptanceNeedle")
  assert(not row_with(handle.buf, "west-match"), "测试必须在搜索完成前切走")
  nav.open({ path = t.root .. "/anchor.txt" }, { side = false })
  nav.open({ path = t.root .. "/east/same.txt", lnum = 18, col = 3 }, { side = true })
  t.equal(vim.fn.win_findbuf(handle.buf), {}, "结果文档已隐藏")
  local before, entered = t.snapshot(), {}
  local watcher = api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, { callback = function(ev)
    entered[#entered + 1] = { ev.event, api.nvim_get_current_win(), ev.buf }
  end })
  t.until_true("隐藏的结果文档实际收到搜索匹配", function()
    return row_with(handle.buf, "east-match") and row_with(handle.buf, "west-match")
  end)
  api.nvim_del_autocmd(watcher)
  t.equal(entered, {}, "后台搜索完成时不能切换窗口或缓冲区")
  t.equal(t.snapshot(), before, "后台结果不能改变正在编辑的文档或视口")
  t.equal(vim.fn.win_findbuf(handle.buf), {}, "搜索完成后仍未重新打开结果文档")
end

local function late(t)
  local pending = {}
  local function item(text)
    return { text = text, label = text, path = t.root .. "/west/same.txt", lnum = 24, col = 1 }
  end
  local accepted
  require("editor.pick").open({
    title = "Async fixture",
    source = function(q, emit) pending[q] = emit end,
    on_accept = function(value) accepted = value end,
  })
  picker(t)
  local function query(keys, q)
    t.keys(keys)
    t.until_true("异步源收到查询 " .. q, function() return pending[q] ~= nil end)
  end
  -- 明确控制交付顺序，让结果通过下一次事件循环发送。
  local function deliver(q, text)
    local done, ok, why
    vim.defer_fn(function()
      ok, why = pcall(pending[q], { item(text) })
      vim.schedule(function() done = true end)
    end, 1)
    t.until_true("异步结果已交付：" .. q, function() return done end)
    assert(ok, why)
  end
  query("x", "x")
  query("y", "xy")
  deliver("xy", "xy-FRESH")
  t.until_true("新查询结果已显示", function() return t.visible("picker", "xy-FRESH") end)
  deliver("x", "xy-STALE")
  assert(t.visible("picker", "xy-FRESH") and not t.visible("picker", "xy-STALE"), "过期查询覆盖了新结果")

  query("z", "xyz")
  t.keys("<Esc>")
  closed(t)
  require("editor.nav").open({ path = t.root .. "/east/same.txt", lnum = 16, col = 1 }, { side = true })
  local before = t.snapshot()
  local entered = {}
  local autocmd = api.nvim_create_autocmd("WinEnter", { callback = function()
    entered[#entered + 1] = api.nvim_get_current_win()
  end })
  deliver("xyz", "xyz-TOO-LATE")
  api.nvim_del_autocmd(autocmd)
  t.equal(entered, {}, "已关闭选择器的回调不应切换任何窗口")
  t.equal(t.snapshot(), before, "晚到结果不应抢走新编辑窗焦点或改变视口")
  t.equal({ #t.windows("picker"), #t.windows("preview") }, { 0, 0 }, "晚到结果不能重开选择器")
  assert(accepted == nil, "取消选择不应调用 on_accept")
end

return {
  { name = "ui", run = self_test },
  { name = "取消与视口", run = cancel },
  { name = "两个同名文件", run = duplicate_paths },
  { name = "命令与侧栏", run = sidebar },
  { name = "项目搜索后退", run = search },
  { name = "结果位置后退与前进", run = result_document },
  { name = "原生跳转与编辑器历史", run = native_history },
  { name = "失败位置后退与前进", run = failed_task },
  { name = "分屏共享未保存编辑", run = shared },
  { name = "异步结果与焦点", run = late },
  { name = "离开后全文搜索完成", run = late_search },
}
