local api = vim.api

local function review_fixture(t)
  local function git(args)
    local cmd = { "git", "-C", t.root }
    vim.list_extend(cmd, args)
    local result = vim.system(cmd, { text = true }):wait()
    assert(result.code == 0, result.stderr)
  end
  git({ "init" })
  vim.fn.writefile({ "# First", "", "text", "", "# Second", "", "text" }, t.root .. "/navigation.md")
  vim.fn.writefile({ "first", "second", "\talpha beta", "last" }, t.root .. "/location.txt")
  vim.fn.writefile({ "temporary history target" }, t.root .. "/vanishing.txt")
  git({ "add", "." })
  git({ "-c", "user.name=Acceptance", "-c", "user.email=acceptance@example.test", "commit", "-m", "fixture" })
end

local function file_review(t)
  review_fixture(t)
  local review = require("editor.integrations.git_review")
  local markers = require("editor.git.markers")
  t.keys(":tabnew<CR>:tabprevious<CR>")
  t.keys(":edit! anchor.txt<CR>")
  api.nvim_buf_set_lines(0, 79, 81, false, { "second change", "also changed" })
  api.nvim_buf_set_lines(0, 9, 10, false, { "first change" })
  t.keys(":write<CR>")
  t.until_true("普通源码显示改动数", function() return markers.status():find("2 hunks", 1, true) end)
  local win = api.nvim_get_current_win()
  local maps = {}
  for _, key in ipairs({ "[c", "]c", "[f", "]f", "q" }) do maps[key] = vim.fn.maparg(key, "n", false, true) end
  local function enter(row, landing)
    api.nvim_win_set_cursor(win, { row, 3 })
    t.keys("zz")
    local view = vim.fn.winsaveview()
    t.keys("<Space>gd")
    t.until_true("进入单文件并定位", function()
      return (review.status() or ""):find("Hunk", 1, true) and vim.deep_equal(api.nvim_win_get_cursor(0), landing) and not vim.bo.modifiable
    end)
    for key in pairs(maps) do t.equal(vim.fn.maparg(key, "n", false, true).buffer, 1, key .. " 仅在审阅中映射") end
    return function()
      t.keys("q")
      t.until_true("返回源码窗口", function() return api.nvim_get_current_win() == win and vim.bo.modifiable end)
      t.equal(review.status(), nil, "源码无审阅进度")
      t.equal(vim.fn.winsaveview(), view, "恢复原始视图")
      for key, map in pairs(maps) do t.equal(vim.fn.maparg(key, "n", false, true), map, key .. " 恢复") end
    end
  end
  local leave = enter(50, { 10, 0 })
  t.equal(review.status(), "Hunk 1/2 · +3 −3", "首处进度")
  t.until_true("状态栏同时显示进度、改动键与退出键", function()
    local format = vim.wo.statusline ~= "" and vim.wo.statusline or vim.o.statusline
    local line = api.nvim_eval_statusline(format, { maxwidth = t.width }).str
    return line:find("1/2", 1, true) and line:find("[c ]c", 1, true) and line:find("q Exit", 1, true)
  end)
  t.keys("[c[f]f")
  t.equal(api.nvim_win_get_cursor(0)[1], 10, "文件和改动边界")
  t.keys("50G")
  t.equal(review.status(), "2 hunks · next L80 · +3 −3", "块间显示下一处行号")
  t.keys("]c]c")
  t.equal(api.nvim_win_get_cursor(0)[1], 80, "停在末处")
  t.equal(review.status(), "Hunk 2/2 · +3 −3", "末处进度")
  t.keys("[c")
  t.equal(api.nvim_win_get_cursor(0)[1], 10, "返回前一处")
  t.keys(":tabprevious<CR>")
  t.equal(api.nvim_get_current_win(), win, "共享缓冲区切回源码")
  for key, map in pairs(maps) do t.equal(vim.fn.maparg(key, "n", false, true), map, key .. " 源码保持原映射") end
  t.keys(":tabnext<CR>")
  t.until_true("回到审阅后重新启用局部键", function() return vim.fn.maparg("q", "n", false, true).buffer == 1 end)
  leave()
  leave = enter(81, { 81, 3 })
  require("editor.i18n").set("zh-CN")
  t.equal(review.status(), "第 2/2 处 · +3 −3", "保留块内光标并切换语言")
  leave()
end

local function edge_review(t)
  review_fixture(t)
  api.nvim_buf_set_lines(0, 178, 180, false, {})
  api.nvim_buf_set_lines(0, 4, 4, false, { "new line" })
  t.keys(":write<CR>G<Space>gd")
  local review = require("editor.integrations.git_review")
  t.until_true("末尾删除定位到最后一行", function()
    return review.status() == "Hunk 2/2 · +1 −2" and api.nvim_win_get_cursor(0)[1] == 179
  end)
  t.keys("[c")
  t.equal(api.nvim_win_get_cursor(0)[1], 5, "返回纯新增行")
  t.equal(review.status(), "Hunk 1/2 · +1 −2", "插入和删除分别计数")
  t.keys("]c")
  t.equal(api.nvim_win_get_cursor(0)[1], 179, "前往文件末尾删除")
end

local function whole_review(t)
  review_fixture(t)
  vim.fn.writefile({ "one", "two", "three" }, t.root .. "/added.txt")
  vim.fn.delete(t.root .. "/vanishing.txt")
  t.keys(":CodeDiff<CR>")
  local review = require("editor.integrations.git_review")
  t.until_true("新增文件进度", function() return review.status() == "Hunk 1/1 · +3 −0" end)
  t.keys("]f")
  t.until_true("删除文件进度", function() return review.status() == "Hunk 1/1 · +0 −1" end)
  t.keys("[f")
  t.until_true("返回新增文件", function() return review.status() == "Hunk 1/1 · +3 −0" end)
end

local function deleted_review(t)
  review_fixture(t)
  assert(vim.fn.delete(t.root .. "/vanishing.txt") == 0)
  t.keys(":CodeDiff --side-by-side<CR>")
  local session = t.until_true("已删除文件只保留原始窗口", function()
    local lifecycle = package.loaded["codediff.ui.lifecycle"]
    local s = lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
    return s and s.original_win and not s.modified_win and s.original.absolute == t.root .. "/vanishing.txt" and s
  end)
  api.nvim_set_current_win(session.original_win)
  t.equal(require("editor.navigation").capture().diff, nil, "单侧审阅沿用普通导航")
  t.open_picker("<Space>f")
  t.keys("<Esc>")
  t.closed()
  t.equal(api.nvim_get_current_win(), session.original_win, "取消搜索返回已删除文件")
end

local function open_review(t)
  review_fixture(t)
  local lines = vim.fn.readfile(t.root .. "/anchor.txt")
  lines[2] = "changed line"
  assert(vim.fn.writefile(lines, t.root .. "/anchor.txt") == 0)
  t.keys(":CodeDiff<CR>")
  local session = t.until_true("CodeDiff 审阅会话已建立", function()
    local lifecycle = package.loaded["codediff.ui.lifecycle"]
    local s = lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
    return s and s.modified_win and s.modified and s.modified.absolute == t.root .. "/anchor.txt" and s
  end)
  api.nvim_set_current_win(session.modified_win)
  t.until_true("审阅窗口的导航映射已安装", function()
    return vim.fn.maparg("<C-o>", "n", false, true).buffer == 1 and not vim.bo.modifiable
  end)
  local rendered
  require("codediff.ui.refresh").request(api.nvim_get_current_tabpage(), { type = "refresh" }, function() rendered = true end)
  t.until_true("CodeDiff 初次渲染完成", function() return rendered end)
  return session, api.nvim_get_current_win()
end

local function history()
  return require("editor.navigation").snapshot().diff.history
end

local function select_file(t, path)
  local list = t.open_picker("<Space>f")
  t.keys(path)
  t.until_true("真实 picker 选中 " .. path, function()
    return t.selected_text(list):find(vim.fs.basename(path), 1, true)
  end)
  t.keys("<CR>")
  t.closed()
end

local function hold_diff_reply(phase, path)
  local git = require("codediff.core.git")
  local panel = require("codediff.ui.refresh.panel")
  local get_status, resolve = git.get_status, panel.resolve
  local reply
  if phase == "status" then
    git.get_status = function(root, done, spec)
      if spec and spec[1] == ":(literal)" .. path then
        return get_status(root, function(err, result) reply = function() done(err, result) end end, spec)
      end
      return get_status(root, done, spec)
    end
  else
    panel.resolve = function(config, done)
      return resolve(config, function(err, result) reply = function() done(err, result) end end)
    end
  end
  return {
    ready = function() return reply ~= nil end,
    release = function()
      git.get_status, panel.resolve = get_status, resolve
      assert(reply)()
    end,
  }
end

local function navigation_native(t)
  local navigation = require("editor.navigation")
  local actions = require("editor.actions")
  local context = require("editor.actions.context")
  local items = require("editor.actions.registry").items(context.capture())
  for _, direction in ipairs({ "back", "forward" }) do
    local label = "Go " .. direction .. " in jump history"
    local matching = vim.tbl_filter(function(item) return item.en == label end, items)
    t.equal(#matching, 1, "历史动作与 native catalog 合并为单个菜单条目")
    t.equal({ matching[1].id, matching[1].category, matching[1].reason },
      { "reading." .. direction, "navigate", nil }, "菜单沿用稳定导航动作")
  end
  t.equal(vim.fn.maparg("<C-o>", "n", false, true).buffer, 0, "普通缓冲区使用全局历史动作")
  t.keys(":clearjumps<CR>13G40G90G")
  local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  local canceled = 0
  local function deferred()
    local reply
    local source = navigation.capture()
    navigation.open({ resource = { buf = buf }, location = { resolve = function(done)
      reply = done
      return function() canceled = canceled + 1 end
    end } }, source)
    t.equal(navigation.snapshot().pending, true, "同缓冲区位置解析已登记")
    return source, reply
  end
  for i, step in ipairs({
    { keys = "2<C-o>", row = 13 }, { keys = "2<C-i>", row = 90 }, { action = "reading.back", row = 40 },
  }) do
    local source, reply = deferred()
    if step.keys then t.keys(step.keys)
    else actions.execute(step.action, context.capture()) end
    t.until_true("历史入口取消等待中的同缓冲区导航", function()
      return canceled == i and api.nvim_win_get_cursor(0)[1] == step.row
    end)
    t.equal(navigation.valid(source), true, "同缓冲区历史变化保留来源身份")
    t.equal(navigation.snapshot().pending, false, "历史入口已结束原导航生命周期")
    reply({ cursor = { 120, 0 } })
    t.remains("同缓冲区迟到回包保留原生历史落点", 100, function()
      t.equal({ api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0)[1] },
        { win, buf, step.row }, "计数与菜单历史入口保留用户位置")
      t.equal(canceled, i, "取消函数恰好调用一次")
    end)
  end
end

local function diff_history(t)
  local session, win = open_review(t)
  t.keys(":clearjumps<CR>")
  t.keys("13G40G90G")
  t.equal(api.nvim_win_get_cursor(0)[1], 90, "原生跳转起点")
  t.keys("2<C-o>")
  t.equal({ api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1] }, { win, 13 }, "空历史以原窗口执行原生计数后退")
  t.keys("2<C-i>")
  t.equal(api.nvim_win_get_cursor(0)[1], 90, "空历史支持原生计数前进")
  local navigation = require("editor.navigation")
  local identity = navigation.capture().diff
  t.equal(identity, { session_id = navigation.snapshot().diff.session_id, tab = api.nvim_get_current_tabpage() },
    "来源上下文只携带审阅身份")
  for _, row in ipairs({ 20, 30 }) do
    navigation.confirm()({ close = function() end }, { buf = api.nvim_get_current_buf(), pos = { row, 0 } })
    t.until_true("自建目标落在指定位置", function() return api.nvim_win_get_cursor(0)[1] == row end)
  end
  t.keys("2<C-o>")
  t.equal({ api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1] }, { win, 90 }, "自建历史计数后退保留审阅窗口")
  t.keys("2<C-i>")
  t.equal(api.nvim_win_get_cursor(0)[1], 30, "自建历史计数前进")
  local target = t.root .. "/west/same.txt"
  navigation.confirm()({ close = function() end }, { buf = vim.fn.bufadd(target), pos = { 12, 0 } })
  t.until_true("CodeDiff 实际打开跨文件目标", function()
    return t.path() == target and api.nvim_win_get_cursor(0)[1] == 12
      and history().index == 4
  end)
  t.equal(api.nvim_get_current_win(), win, "跨文件目标仍在原审阅窗口")
  t.keys("<C-o>")
  t.until_true("跨文件历史后退", function()
    return t.path() == t.root .. "/anchor.txt" and api.nvim_win_get_cursor(0)[1] == 30
      and history().index == 3
  end)
  t.equal(api.nvim_get_current_win(), win, "后退保留原审阅窗口")
  t.keys("<C-i>")
  t.until_true("跨文件历史前进", function()
    return t.path() == target and api.nvim_win_get_cursor(0)[1] == 12
      and history().index == 4
  end)
  t.equal(api.nvim_get_current_win(), win, "前进保留原审阅窗口")
  local list = t.open_picker("<Space>f")
  t.keys("anchor.txt")
  t.until_true("真实 picker 选中工作树文件", function()
    return t.selected_text(list):find("anchor.txt", 1, true)
  end)
  t.keys("<CR>")
  t.closed()
  t.until_true("picker 经统一目标进入 Diff", function()
    return t.path() == t.root .. "/anchor.txt" and api.nvim_get_current_win() == win
      and history().index == 5
  end)
  vim.fn.setqflist({ { filename = target, lnum = 15, col = 3, text = "navigation target" } })
  t.keys(":copen<CR>")
  local results = api.nvim_get_current_win()
  t.keys("<CR>")
  t.until_true("quickfix 经统一目标跨文件进入 Diff", function()
    return t.path() == target and api.nvim_get_current_win() == win
      and vim.deep_equal(api.nvim_win_get_cursor(0), { 15, 2 })
      and history().index == 6
  end)
  t.keys("<C-o>")
  t.until_true("Diff 返回 quickfix 来源行", function() return api.nvim_get_current_win() == results end)
  t.keys("<C-i>")
  t.until_true("quickfix 前进至 Diff 目标", function() return api.nvim_get_current_win() == win end)
  t.keys(":cclose<CR>")
  list = t.open_picker("<Space>f")
  t.keys("navigation.md")
  t.until_true("picker 选中大纲夹具", function() return t.selected_text(list):find("navigation.md", 1, true) end)
  t.keys("<CR>")
  t.closed()
  t.until_true("大纲夹具进入工作树审阅", function()
    return t.path() == t.root .. "/navigation.md" and history().index == 7
  end)
  require("aerial").open({ focus = true })
  local outline = t.until_true("真实大纲展示符号", function()
    local w = t.window("aerial")
    return w and t.find_row(w, "Second") and w
  end)
  api.nvim_set_current_win(outline)
  api.nvim_win_set_cursor(outline, { 2, 0 })
  t.keys("<CR>")
  t.until_true("大纲经统一目标进入 Diff 符号行", function()
    return api.nvim_get_current_win() == win and api.nvim_win_get_cursor(0)[1] == 5
  end)
  t.keys("<C-o>")
  t.until_true("Diff 返回大纲来源", function() return api.nvim_get_current_win() == outline end)
  t.keys("<C-i>")
  t.until_true("大纲前进至 Diff", function() return api.nvim_get_current_win() == win end)
  require("aerial").close_all()
  local ns = api.nvim_create_namespace("navigation.acceptance")
  vim.diagnostic.set(ns, vim.fn.bufadd(target), {
    { lnum = 17, col = 2, message = "navigation diagnostic", severity = vim.diagnostic.severity.WARN },
  })
  require("trouble").open({ mode = "diagnostics", focus = true })
  local problems = t.until_true("真实问题面板展示诊断", function()
    local w = t.window("trouble")
    return w and t.find_row(w, "navigation diagnostic") and w
  end)
  api.nvim_set_current_win(problems)
  for row, line in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(problems), 0, -1, false)) do
    if line:find("navigation diagnostic", 1, true) then api.nvim_win_set_cursor(problems, { row, 0 }) end
  end
  t.keys("<CR>")
  t.until_true("诊断经统一目标跨文件进入 Diff", function()
    return api.nvim_get_current_win() == win and t.path() == target and api.nvim_win_get_cursor(0)[1] == 18
  end)
  t.keys("<C-o>")
  t.until_true("Diff 返回诊断来源", function() return api.nvim_get_current_win() == problems end)
  t.keys("<C-i>")
  t.until_true("诊断前进至 Diff", function() return api.nvim_get_current_win() == win end)
  require("trouble").close({ mode = "diagnostics" })
  local locations = {
    { pattern = "alpha", lnum = 1, col = 8, expected = { 3, 1 } },
    { pattern = "^last$", lnum = 0, col = 0, expected = { 4, 0 } },
    { lnum = 3, col = 10, vcol = 1, expected = { 3, 2 } },
    { lnum = 0, col = 0, expected = { 3, 1 } },
  }
  for case, location in ipairs(locations) do
    local expected = location.expected
    location.expected, location.filename, location.valid = nil, t.root .. "/location.txt", 1
    vim.fn.setqflist({ location })
    t.keys(":copen<CR>")
    local index = history().index
    t.keys("<CR>")
    t.until_true("quickfix 定位语义 " .. case, function()
      return api.nvim_get_current_win() == win and t.path() == location.filename
        and vim.deep_equal(api.nvim_win_get_cursor(0), expected) and history().index == index + 1
    end)
    t.keys(":cclose<CR>")
  end
  target = t.root .. "/location.txt"
  list = t.open_picker("<Space>f")
  t.keys("anchor.txt")
  t.until_true("审阅 picker 选中旁开文件", function() return t.selected_text(list):find("anchor.txt", 1, true) end)
  t.keys("<C-v>")
  t.closed()
  t.until_true("审阅中旁开目标进入普通编辑窗口", function()
    return api.nvim_get_current_win() ~= win and t.path() == t.root .. "/anchor.txt"
  end)
  t.equal(api.nvim_buf_get_name(api.nvim_win_get_buf(win)), target, "旁开保留原工作树审阅目标")
end

local function diff_history_fallback(t)
  local _, win = open_review(t)
  t.keys(":clearjumps<CR>3G8G12G2<C-o>2<C-i>")
  t.equal(api.nvim_win_get_cursor(0)[1], 12, "历史边界双向保留原生计数跳转")
  select_file(t, "vanishing.txt")
  t.until_true("真实跳转建立临时文件历史", function()
    return t.path() == t.root .. "/vanishing.txt" and history().index == 2
  end)
  select_file(t, "west/same.txt")
  t.until_true("真实跳转建立后续历史", function()
    return t.path() == t.root .. "/west/same.txt" and history().index == 3
  end)
  assert(vim.fn.delete(t.root .. "/vanishing.txt") == 0)
  t.keys(":clearjumps<CR>3G8G12G<C-o>")
  t.equal({ api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1] }, { win, 8 },
    "历史文件消失后交由原窗口的原生跳转")
  t.equal(history().index, 3, "原生回退保留审阅历史索引")
  t.keys("<C-i>")
  t.equal(api.nvim_win_get_cursor(0)[1], 12, "历史边界支持原生前进")
end

local function diff_async_cancel(t)
  local session, win = open_review(t)
  local navigation = require("editor.navigation")
  local tab = api.nvim_get_current_tabpage()
  for _, phase in ipairs({ "status", "resolve" }) do
    for _, action in ipairs({ "back", "tab" }) do
      t.keys(":clearjumps<CR>13G40G90G")
      local selection = vim.deepcopy(session.panel.data.current_selection)
      local reply = hold_diff_reply(phase, "west/same.txt")
      select_file(t, "west/same.txt")
      t.until_true("真实 " .. phase .. " 回包到达控制点", reply.ready)
      t.equal(navigation.snapshot().pending, true, "Diff 异步跳转由导航能力登记")
      if action == "back" then
        t.keys("<C-o>")
      else
        t.keys(":tabnew<CR>:tabclose<CR>")
      end
      local row = action == "back" and 40 or 90
      t.equal(navigation.snapshot().pending, false, "用户动作结束原导航生命周期")
      reply.release()
      t.remains("迟到的 " .. phase .. " 回包保留用户位置", 150, function()
        t.equal({ api.nvim_get_current_tabpage(), api.nvim_get_current_win(), t.path(), api.nvim_win_get_cursor(0)[1] },
          { tab, win, t.root .. "/anchor.txt", row }, "取消后保留当前审阅位置")
        t.equal(history().index, 1, "取消后的回包保留审阅历史")
        t.equal(session.panel.data.current_selection, selection, "取消后的回包保留文件树选择")
      end)
    end
  end
  select_file(t, "west/same.txt")
  t.until_true("取消后仍可执行新的完整导航", function()
    return t.path() == t.root .. "/west/same.txt" and history().index == 2 and not navigation.snapshot().pending
  end)
  t.keys("<C-o>")
  t.until_true("已完成导航保留真实审阅后退", function()
    return t.path() == t.root .. "/anchor.txt" and history().index == 1 and not navigation.snapshot().pending
  end)
end

local function diff_panel_return(t)
  local _, win = open_review(t)
  local navigation = require("editor.navigation")
  vim.fn.setqflist({ { filename = t.root .. "/anchor.txt", lnum = 20, col = 3, text = "panel origin" } })
  t.keys(":copen<CR>")
  local results = api.nvim_get_current_win()
  t.keys("<CR>")
  t.until_true("从面板进入 Diff 建立真实返回关系", function()
    return api.nvim_get_current_win() == win and api.nvim_win_get_cursor(0)[1] == 20 and history().index == 2
  end)
  local before, tags = history(), vim.fn.gettagstack(win)
  for _, phase in ipairs({ "status", "resolve" }) do
    local reply = hold_diff_reply(phase, "west/same.txt")
    navigation.open({ resource = { path = t.root .. "/west/same.txt" }, location = { cursor = { 12, 0 } } },
      navigation.capture(), { tag = "canceled_definition" })
    t.until_true("面板返回场景的 " .. phase .. " 回包已到达", reply.ready)
    t.keys("<C-o>")
    t.until_true("取消跨文件跳转后仍返回原面板", function() return api.nvim_get_current_win() == results end)
    t.equal(navigation.snapshot().pending, false, "面板后退取消异步导航")
    reply.release()
    t.remains("迟到回包保留面板返回关系", 100, function()
      t.equal(api.nvim_get_current_win(), results, "用户保留在原面板")
      t.equal(history(), before, "取消保留已完成的 Diff 历史")
      t.equal(vim.fn.gettagstack(win), tags, "取消保留原 tagstack")
    end)
    t.keys("<C-i>")
    t.until_true("面板前进仍到达原 Diff 落点", function()
      return api.nvim_get_current_win() == win and t.path() == t.root .. "/anchor.txt"
        and vim.deep_equal(api.nvim_win_get_cursor(0), { 20, 2 })
    end)
  end
  assert(vim.fn.delete(t.root .. "/vanishing.txt") == 0)
  navigation.open({ resource = { path = t.root .. "/vanishing.txt" }, location = { cursor = { 1, 0 } } },
    navigation.capture(), { tag = "missing_definition" })
  t.equal(navigation.snapshot().pending, false, "目标文件消失后结束导航")
  t.equal(history(), before, "目标文件消失保留已完成历史")
  t.equal(vim.fn.gettagstack(win), tags, "失败保留原 tagstack")
  t.keys("<C-o>")
  t.until_true("跨文件导航失败后仍可返回面板", function() return api.nvim_get_current_win() == results end)
  t.keys("<C-i>")
  t.until_true("失败后仍可从面板前进至原落点", function() return api.nvim_get_current_win() == win end)
  select_file(t, "west/same.txt")
  t.until_true("后续成功跳转提交新落点", function()
    return t.path() == t.root .. "/west/same.txt" and history().index == 3
  end)
  t.keys("<C-o>")
  t.until_true("成功跳转后后退使用 Diff 历史", function()
    return api.nvim_get_current_win() == win and t.path() == t.root .. "/anchor.txt" and history().index == 2
  end)
end

local function diff_tagstack(t)
  local _, win = open_review(t)
  local navigation = require("editor.navigation")
  t.keys("13G5|")
  local first = navigation.capture()
  local initial = vim.fn.gettagstack(win).length
  navigation.open({ resource = { buf = first.buf }, location = { cursor = { 40, 3 } } }, first, { tag = "first_definition" })
  t.equal(vim.fn.gettagstack(win).length, initial + 1, "同文件 Diff 定义跳转提交 tagstack")
  local second = navigation.capture()
  local reply = hold_diff_reply("resolve", "west/same.txt")
  navigation.confirm()({ close = function() end, opts = { jump = { tagstack = true } } }, {
    editor_target = { resource = { path = t.root .. "/west/same.txt" }, location = { cursor = { 12, 2 } } },
  })
  t.until_true("定义跳转等待真实 Diff 解析", reply.ready)
  t.equal(vim.fn.gettagstack(win).length, initial + 1, "解析期间保留已完成的 tagstack")
  reply.release()
  t.until_true("跨文件定义跳转成功提交 tagstack", function()
    return api.nvim_get_current_win() == win and t.path() == t.root .. "/west/same.txt"
      and vim.deep_equal(api.nvim_win_get_cursor(0), { 12, 2 }) and vim.fn.gettagstack(win).length == initial + 2
  end)
  local tags = vim.fn.gettagstack(win).items
  t.equal({ tags[initial + 1].tagname, tags[initial + 1].from },
    { "first_definition", { first.buf, first.cursor[1], first.cursor[2] + 1, 0 } }, "记录同文件定义来源")
  t.equal({ tags[initial + 2].tagname, tags[initial + 2].from },
    { second.word, { second.buf, second.cursor[1], second.cursor[2] + 1, 0 } }, "picker 定义来源跨异步流程保留")
  t.keys("<C-t>")
  t.until_true("Ctrl-t 原生返回跨文件定义来源", function()
    return api.nvim_get_current_win() == win and api.nvim_get_current_buf() == second.buf
      and vim.deep_equal(api.nvim_win_get_cursor(0), second.cursor)
  end)
  t.keys("<C-t>")
  t.equal({ api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) },
    { win, first.buf, first.cursor }, "Ctrl-t 原生返回前一层定义来源")
end

local function diff_list_index(t)
  local _, win = open_review(t)
  local navigation = require("editor.navigation")
  local target = t.root .. "/west/same.txt"
  local entries = {
    { filename = t.root .. "/anchor.txt", lnum = 5, col = 1, text = "first" },
    { filename = target, lnum = 12, col = 3, text = "second" },
    { filename = target, lnum = 25, col = 1, text = "third" },
  }
  vim.fn.setqflist({}, " ", { items = entries })
  local id = vim.fn.getqflist({ id = 0 }).id
  t.keys(":copen<CR>")
  local results = api.nvim_get_current_win()
  t.keys("2G")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "选择 quickfix 第二项")
  t.equal(vim.fn.getqflist({ id = id, idx = 0 }).idx, 1, "quickfix 光标与原生索引独立")
  t.keys("<CR>")
  t.until_true("Diff 确认第二项并提交 quickfix 索引", function()
    return api.nvim_get_current_win() == win and t.path() == target
      and vim.deep_equal(api.nvim_win_get_cursor(0), { 12, 2 }) and vim.fn.getqflist({ id = id, idx = 0 }).idx == 2
  end)
  t.keys("<C-o>")
  t.until_true("索引提交后仍返回选中的列表行", function()
    return api.nvim_get_current_win() == results and api.nvim_win_get_cursor(0)[1] == 2
  end)
  t.keys("<C-i>")
  t.until_true("列表前进回 Diff 窗口", function() return api.nvim_get_current_win() == win end)
  t.keys(":cnext<CR>")
  t.equal({ t.path(), api.nvim_win_get_cursor(0)[1], vim.fn.getqflist({ id = id, idx = 0 }).idx },
    { target, 25, 3 }, "cnext 继续第三项")
  t.keys(":cclose<CR>")

  t.keys(":rightbelow vsplit<CR>:edit anchor.txt<CR>")
  local owner = api.nvim_get_current_win()
  assert(owner ~= win, "location-list 由独立源码窗口持有")
  for _, item in ipairs(entries) do item.filename = t.root .. "/anchor.txt" end
  vim.fn.setloclist(owner, {}, " ", { items = entries })
  local local_id = vim.fn.getloclist(owner, { id = 0 }).id
  local review_list = vim.fn.getloclist(win, { id = 0, idx = 0 })
  t.keys(":lopen<CR>")
  results = api.nvim_get_current_win()
  t.keys("2G")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "选择 location-list 第二项")
  t.equal(navigation.capture().list.owner, owner, "来源捕获 location-list 的真实所属窗口")
  t.keys("<CR>")
  t.until_true("Diff 确认沿所属窗口提交 location-list 索引", function()
    return api.nvim_get_current_win() == win and t.path() == t.root .. "/anchor.txt"
      and api.nvim_win_get_cursor(0)[1] == 12 and vim.fn.getloclist(owner, { id = local_id, idx = 0 }).idx == 2
  end)
  t.equal(vim.fn.getloclist(win, { id = 0, idx = 0 }), review_list, "审阅窗口自身的位置列表保持原状")
  t.equal(vim.fn.getqflist({ id = id, idx = 0 }).idx, 3, "location-list 确认保留 quickfix 索引")
  t.keys("<C-o>")
  t.until_true("Diff 返回所属 location-list", function() return api.nvim_get_current_win() == results end)
  t.keys(":lnext<CR>")
  t.equal({ api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1], vim.fn.getloclist(owner, { id = local_id, idx = 0 }).idx },
    { owner, 25, 3 }, "lnext 在所属窗口继续第三项")
  t.keys(":lclose<CR>:close<CR>")
  api.nvim_set_current_win(win)

  entries[2].filename = target
  vim.fn.setqflist({}, " ", { items = entries })
  local stale = vim.fn.getqflist({ id = 0 }).id
  t.keys(":copen<CR>")
  t.keys("2G")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "旧列表选择第二项")
  local reply = hold_diff_reply("status", "west/same.txt")
  t.keys("<CR>")
  t.until_true("quickfix 确认等待真实 Git 状态", reply.ready)
  vim.fn.setqflist({}, " ", { items = entries })
  local replacement = vim.fn.getqflist({ id = 0 }).id
  reply.release()
  t.until_true("列表身份替换后结束旧导航", function() return not navigation.snapshot().pending end)
  t.equal(vim.fn.getqflist({ id = stale, idx = 0 }).idx, 1, "过期确认保留原列表索引")
  t.equal(vim.fn.getqflist({ id = replacement, idx = 0 }).idx, 1, "过期确认保留新列表索引")
  t.equal(t.path(), t.root .. "/anchor.txt", "过期列表确认保留审阅文件")
end

local function explorer_focus(t)
  local edit = api.nvim_get_current_win()
  local views = require("editor.views")
  t.keys("<Space>e")
  local win = t.until_true("聚焦文件树", function()
    local tree = views.visible({ kind = "explorer" })
    return tree and api.nvim_get_current_win() == tree and t.find_row(tree, "east") and tree
  end)
  t.keys("<BS>")
  local parent = { kind = "explorer", root = vim.fs.dirname(t.root) }
  t.until_true("文件树切换到上级目录", function() return views.visible(parent) == win end)
  api.nvim_set_current_win(edit)
  t.keys("<Space>e")
  t.until_true("聚焦复用原窗口和用户选择的根目录", function()
    return api.nvim_get_current_win() == win and views.visible(parent) == win
  end)
  views.show({ kind = "explorer", root = t.root })
  t.until_true("显式指定根目录时原地切换", function()
    return views.visible({ kind = "explorer", root = t.root }) == win and not t.find_row(win, "cache")
  end)
  t.keys("<Space>we")
  t.until_true("切换命令关闭文件树", function() return not views.visible({ kind = "explorer" }) end)
end

local function panel_picker(t)
  local edit = api.nvim_get_current_win()
  local views = require("editor.views")
  local function confirm_file(win, query)
    local buf, row = api.nvim_win_get_buf(win), api.nvim_win_get_cursor(win)[1]
    select_file(t, query)
    t.until_true("面板发起的文件确认进入源码窗口", function()
      return api.nvim_get_current_win() == edit and t.path() == t.root .. "/" .. query
    end)
    t.equal(api.nvim_win_get_buf(win), buf, "面板窗口保留自己的缓冲区")
    t.keys("<C-o>")
    t.until_true("源码后退回文件选择的面板来源", function()
      return api.nvim_get_current_win() == win and api.nvim_win_get_cursor(win)[1] == row
    end)
    t.keys("<C-i>")
    t.until_true("面板前进回已确认的文件", function()
      return api.nvim_get_current_win() == edit and t.path() == t.root .. "/" .. query
    end)
  end

  vim.fn.setqflist({ { filename = t.root .. "/anchor.txt", lnum = 12, col = 1, text = "picker origin" } })
  views.show({ kind = "quickfix" })
  confirm_file(api.nvim_get_current_win(), "west/same.txt")
  views.hide({ kind = "quickfix" })

  vim.fn.writefile({ "# First", "", "text", "", "# Second" }, t.root .. "/panel-navigation.md")
  t.keys(":edit panel-navigation.md<CR>")
  require("aerial").open({ focus = true })
  local outline = t.until_true("大纲面板展示真实符号", function()
    local win = t.window("aerial")
    return win and t.find_row(win, "Second") and win
  end)
  api.nvim_set_current_win(outline)
  api.nvim_win_set_cursor(outline, { 2, 0 })
  confirm_file(outline, "panel-navigation.md")
  views.hide({ kind = "outline" })

  local ns = api.nvim_create_namespace("panel.picker")
  vim.diagnostic.set(ns, vim.fn.bufadd(t.root .. "/west/same.txt"), {
    { lnum = 17, col = 2, message = "panel picker diagnostic", severity = vim.diagnostic.severity.WARN },
  })
  views.show({ kind = "diagnostics" })
  local problems = t.until_true("问题面板展示真实诊断", function()
    local win = t.window("trouble")
    return win and t.find_row(win, "panel picker diagnostic") and win
  end)
  api.nvim_set_current_win(problems)
  confirm_file(problems, "west/same.txt")
  views.hide({ kind = "diagnostics" })

  views.show({ kind = "tasks" })
  local tasks = t.until_true("任务历史面板获得焦点", function()
    return vim.bo.filetype == "OverseerList" and api.nvim_get_current_win()
  end)
  confirm_file(tasks, "anchor.txt")
  views.hide({ kind = "tasks" })
end

local function navigation_boundaries(t)
  local navigation = require("editor.navigation")
  local source = api.nvim_get_current_win()
  local list = t.open_picker("<Space>f")
  t.keys("anchor.txt")
  t.until_true("真实 picker 已持有来源上下文", function() return t.selected_text(list):find("anchor.txt", 1, true) end)
  local replacement = vim.fn.bufadd(t.root .. "/west/same.txt")
  vim.fn.bufload(replacement)
  vim.schedule(function() api.nvim_win_set_buf(source, replacement) end)
  t.until_true("异步切换来源缓冲区", function() return api.nvim_win_get_buf(source) == replacement end)
  t.keys("<CR>")
  t.equal(api.nvim_win_get_buf(source), replacement, "过期确认保留来源窗口的新文档")
  t.keys("<Esc>")
  t.closed()
  t.keys(":edit anchor.txt<CR>")
  for _, args in ipairs({
    { "init" }, { "add", "." },
    { "-c", "user.name=Acceptance", "-c", "user.email=acceptance@example.test", "commit", "-m", "fixture" },
  }) do
    local command = { "git", "-C", t.root }
    vim.list_extend(command, args)
    local result = vim.system(command, { text = true }):wait()
    assert(result.code == 0, result.stderr)
  end
  local lines = vim.fn.readfile(t.root .. "/anchor.txt")
  lines[2] = "changed"
  vim.fn.writefile(lines, t.root .. "/anchor.txt")
  t.keys(":CodeDiff --side-by-side<CR>")
  local session = t.until_true("真实并排 CodeDiff 已建立", function()
    local lifecycle = package.loaded["codediff.ui.lifecycle"]
    local s = lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
    return s and s.original_win and s.modified_win and s
  end)
  local rendered
  require("codediff.ui.refresh").request(api.nvim_get_current_tabpage(), { type = "refresh" }, function() rendered = true end)
  t.until_true("历史侧内容已渲染", function() return rendered end)
  api.nvim_set_current_win(session.original_win)
  t.equal(vim.bo.buftype, "nowrite", "真实历史侧为只读版本缓冲区")
  t.equal(navigation.capture().diff, nil, "历史版本窗口采用普通导航适配")
  local right = api.nvim_win_get_buf(session.modified_win)
  local path = session.modified.absolute
  list = t.open_picker("<Space>f")
  t.keys("west/same.txt")
  t.until_true("历史侧 picker 选中另一文件", function() return t.selected_text(list):find("same.txt", 1, true) end)
  t.keys("<CR>")
  t.closed()
  t.until_true("历史侧 picker 采用原生目标定位", function() return t.path() == t.root .. "/west/same.txt" end)
  t.equal(api.nvim_win_get_buf(session.modified_win), right, "历史侧确认保留工作树窗口内容")
  t.equal(session.modified.absolute, path, "历史侧确认保留工作树审阅目标")
end

local function task_output(t)
  local overseer = require("overseer")
  local tasks = {}
  for _, name in ipairs({ "first output", "second output" }) do
    local task = overseer.new_task({ name = name, cmd = { "sh", "-c", "printf '" .. name .. "\\n'" }, components = {} })
    task:start()
    t.until_true("真实任务产生输出", function() return task:get_bufnr() and task:is_complete() end)
    tasks[#tasks + 1] = task
  end
  local edit = api.nvim_get_current_win()
  for _, task in ipairs(tasks) do
    task:open_output("horizontal")
    t.until_true("任务输出获得焦点", function() return api.nvim_get_current_buf() == task:get_bufnr() end)
    t.keys("<Space>wp")
    t.until_true("隐藏当前任务输出", function() return api.nvim_get_current_win() == edit end)
    t.equal(require("editor.views").last(), { kind = "task-output", task_id = task.id }, "保存具体任务输出身份")
    t.keys("<Space>wp")
    t.until_true("重开原任务输出", function() return api.nvim_get_current_buf() == task:get_bufnr() end)
    t.equal(t.window("OverseerList"), nil, "任务输出切换保留独立列表身份")
    t.keys("<Space>wp")
  end
  overseer.open({ enter = true })
  t.until_true("任务列表获得焦点", function() return vim.bo.filetype == "OverseerList" end)
  t.keys("<Space>wp")
  t.until_true("任务列表已隐藏", function() return t.window("OverseerList") == nil end)
  t.equal(require("editor.views").last(), { kind = "tasks" }, "任务列表保存独立身份")
  t.keys("<Space>wp")
  t.until_true("重开任务列表", function() return vim.bo.filetype == "OverseerList" end)
end

return {
  { id = "navigation-native", label = "普通历史计数、菜单与同缓冲区异步取消", run = navigation_native },
  { id = "diff-file", label = "Diff 单文件定位、进度与恢复", run = file_review },
  { id = "diff-edge", label = "Diff 纯增行和文件末尾删除", run = edge_review },
  { id = "diff-whole", label = "Diff 整文件增删与切换", run = whole_review },
  { id = "diff-history", label = "Diff 自建历史、原生回退与计数", run = diff_history },
  { id = "diff-deleted", label = "Diff 已删除文件的单侧导航", run = deleted_review },
  { id = "diff-history-fallback", label = "Diff 历史文件消失与原生回退", run = diff_history_fallback },
  { id = "diff-async-cancel", label = "Diff 异步导航的后退与 tab 取消", run = diff_async_cancel },
  { id = "diff-panel-return", label = "Diff 取消与失败保留面板返回关系", run = diff_panel_return },
  { id = "diff-tagstack", label = "Diff 定义跳转与原生 tagstack", run = diff_tagstack },
  { id = "diff-list-index", label = "Diff 确认提交 quickfix 与 location-list 索引", run = diff_list_index },
  { id = "panel-picker", label = "工具面板发起文件选择与来源往返", run = panel_picker },
  { id = "explorer-focus", label = "文件树改根后聚焦与显式切换", run = explorer_focus },
  { id = "navigation-boundaries", label = "导航来源身份与异步缓冲区边界", run = navigation_boundaries },
  { id = "task-output", label = "具体任务输出与任务列表独立切换", run = task_output },
}
