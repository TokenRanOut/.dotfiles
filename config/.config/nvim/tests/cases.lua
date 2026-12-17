local api = vim.api
local literal = "A.[x]+"

local function self_test(t)
  local before = t.origin()
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, { "AcceptanceGrid", "English / 简体中文", (" "):rep(28) .. "EDGE" })
  local win = api.nvim_open_win(buf, true,
    { relative = "editor", row = 2, col = 3, width = 32, height = 3, border = "single", style = "minimal" })
  t.equal(t.find_row(win, "English / 简体中文"), t.cursor_row(win) + 1, "读取实际屏幕上的中英文和行坐标")
  local edge = assert(t.find_row(win, "EDGE"), "未读到窗口右下角的网格内容")
  t.select_row(win, edge, "j", "k")
  t.keys("gg")
  t.keys("iTyped-<Esc>")
  t.until_true("按键反映在浮窗中", function() return t.selected_text(win):find("Typed-AcceptanceGrid", 1, true) end)
  api.nvim_win_close(win, true)
  t.equal(t.snapshot(), before, "关闭浮窗后的编辑视口")
end

local function action_row(t, list, zh)
  local rows, top = t.rows(list)
  for i, row in ipairs(rows) do
    local label = row:lower()
    if label:match("space[%s>]*f%f[%A]") and label:find(zh and "文件" or "file", 1, true) then
      if not zh then assert(not label:find("文件", 1, true), "默认英文动作仍显示中文名称") end
      return top + i - 1
    end
  end
end

local function file_action(t, opener, zh)
  local list = t.open_picker(opener)
  t.keys("Space f")
  t.until_true("完整快捷键匹配后，当前选中的是文件动作", function()
    return action_row(t, list, zh) == t.cursor_row(list) and vim.fn.getline("."):find("Space f", 1, true)
  end)
end

local function palette(t)
  file_action(t, ":Editor<CR>", false)
  t.keys("<CR>")
  local files = t.until_true("从动作面板执行后进入文件选择器", function()
    local win = t.window("snacks_picker_list")
    return win and t.find_row(win, "anchor.txt") and win
  end)
  t.keys("west")
  t.until_true("动作打开的是临时项目的文件列表", function()
    return t.find_row(files, "west") and not t.find_row(files, "east")
  end)
  t.keys("<Esc>")
  t.closed()

  file_action(t, "<Space><Space>", false)
  t.keys("<Esc>")
  t.closed()

  -- 允许原生反向查找或帮助；若实际进入了选择器，就用同一文件动作来辨认面板。
  for _, keys in ipairs({ "<Space>?", "<F1>" }) do
    local queried
    t.keys(keys)
    t.remains(keys .. " 不会打开命令面板", vim.o.timeoutlen + 400, function()
      local list = t.window("snacks_picker_list")
      if not list then return end
      if queried ~= list and vim.bo.filetype == "snacks_picker_input" and api.nvim_get_mode().mode == "i" then
        queried = list
        t.keys("Space f")
      end
      assert(not action_row(t, list, false), keys .. " 打开了与 :Editor 相同的动作面板")
    end)
    t.keys("<Esc>")
  end
end

local function check_language(t, zh)
  local notify, report = vim.notify
  vim.notify = function(message) report = message end
  local ok, err = pcall(vim.cmd.EditorProjectStatus)
  vim.notify = notify
  assert(ok, err)
  assert(report and report:find((zh and "会话：" or "Session: ") .. t.root, 1, true), vim.inspect(report))
  assert(report:find(zh and "语言服务：" or "Language servers: ", 1, true), report)
  file_action(t, ":Editor<CR>", zh)
  t.keys("<Esc>")
  t.closed()
end

local function language(t)
  check_language(t, false)
  for _, name in ipairs({ "zh-CN", "en", "zh", "en" }) do
    t.keys(":EditorLanguage " .. name .. "<CR>")
    check_language(t, name ~= "en")
  end

  t.keys(":EditorLanguage<CR>")
  local zh_row = t.until_true("无参数的语言选择器同时显示 English 和中文选项", function()
    local win = t.window("snacks_picker_list")
    local english = t.find_row(win, "English")
    local chinese = t.find_row(win, "中文")
    return english and chinese and chinese ~= english and chinese
  end)
  local list = t.window("snacks_picker_list")
  if list then
    t.select_row(list, zh_row)
    t.keys("<CR>")
    t.closed()
  else
    local rows = t.rows()
    local index = assert(rows[zh_row]:match("(%d+)%s*[%.:)]"), "语言选项缺少可输入的编号")
    t.keys(index .. "<CR>")
  end
  check_language(t, true)
end

local function language_after_restart(t)
  check_language(t, true)
  t.keys(":EditorGuide<CR>")
  t.until_true("重启后打开当前语言的使用指南", function()
    return vim.fs.relpath(vim.fn.stdpath("config"), api.nvim_buf_get_name(0))
      and api.nvim_buf_get_lines(0, 0, 1, false)[1]:find("编辑器", 1, true)
  end)
end

local function expect_page_hints(t, label, help)
  t.until_true("状态栏显示当前页面操作和帮助", function()
    local format = vim.wo.statusline ~= "" and vim.wo.statusline or vim.o.statusline
    local line = api.nvim_eval_statusline(format, { maxwidth = t.width }).str
    return line:find(label, 1, true) and line:find(help or "Space ? Help", 1, true)
  end)
end

local function sidebar(t)
  local editor = api.nvim_get_current_win()
  t.keys("<Space>e")
  local side = t.until_true("文件树可见临时项目中的文件", function()
    local win = t.window("snacks_picker_list")
    return win and t.find_row(win, "anchor.txt") and t.find_row(win, "east") and win
  end)
  local tree, doc = t.rect(side), t.rect(editor)
  assert(tree.x + tree.w <= doc.x, "文件树应在原编辑窗的左侧")
  t.equal(t.path(api.nvim_win_get_buf(editor)), t.root .. "/anchor.txt", "文件树旁保留原文档")
  expect_page_hints(t, "Enter Open")
  t.keys(":EditorLanguage zh<CR>")
  expect_page_hints(t, "Enter 打开", "Space ? 帮助")
end

local function on_screen(t, win)
  local r = t.rect(win)
  assert(r.x >= 1 and r.y >= 1 and r.w > 0 and r.h > 0
    and r.x + r.w - 1 <= t.width and r.y + r.h - 1 <= vim.o.lines, "窗口超出屏幕：" .. vim.inspect(r))
  return r
end

local function cancel(t)
  local before = t.origin()
  local list = t.open_picker("<Space>f")
  expect_page_hints(t, "Ctrl-q Keep", "Esc Cancel")
  t.keys("west")
  t.until_true("候选行显示 west 下的 same.txt", function()
    local row = t.find_row(list, "same.txt")
    return row and row == t.find_row(list, "west") and not t.find_row(list, "east")
  end)
  local l = on_screen(t, list)
  if t.width == 80 then
    assert(not t.preview() and not t.find_row(nil, "west fixture line 01"), "80 列仍显示预览")
  else
    local preview = t.until_true("宽屏预览显示所选文件的真实内容", function()
      local win = t.preview()
      return win and t.find_row(win, "west fixture line 01") and win
    end)
    local p = on_screen(t, preview)
    assert(p.x >= l.x + l.w and p.y < l.y + l.h and l.y < p.y + p.h, "140 列预览必须在列表右侧")
  end

  t.equal(api.nvim_get_mode().mode:sub(1, 1), "i", "从插入模式取消")
  t.keys("<Esc>")
  t.closed()
  t.equal(t.snapshot(), before, "一次 Esc 返回原窗口、缓冲区、光标及水平和垂直视口")
end

local function same_files(t, list)
  t.keys("same")
  return t.until_true("两个 same.txt 的可见行各自带有目录，另有一条方向键参照候选", function()
    local found = {}
    local rows, top = t.rows(list)
    for i, row in ipairs(rows) do
      if row:find("package.json", 1, true) or row:find("anchor.txt", 1, true) then return end
      if row:find("same-note.md", 1, true) then found.note = i + top - 1 end
      if row:find("same.txt", 1, true) then
        for _, dir in ipairs({ "east", "west" }) do
          if row:find(dir, 1, true) then found[dir] = i + top - 1 end
        end
      end
    end
    return found.east and found.west and found.east ~= found.west and found.note and found
  end)
end

local function duplicates(t)
  for _, dir in ipairs({ "west", "east" }) do
    local list = t.open_picker("<Space>f")
    local found = same_files(t, list)
    if dir == "west" then
      local rows = { found.note, found.east, found.west }
      table.sort(rows)
      t.select_row(list, rows[2], "<Down>", "<Up>")
      t.keys("<C-n>")
      t.until_true("Ctrl-n 从中间候选向屏幕下方移动一项", function() return t.cursor_row(list) == rows[3] end)
      t.keys("<C-p>")
      t.until_true("Ctrl-p 向屏幕上方回到中间候选", function() return t.cursor_row(list) == rows[2] end)
    end
    t.select_row(list, found[dir])
    t.keys("<CR>")
    t.closed()
    t.equal(t.path(), t.root .. "/" .. dir .. "/same.txt", "打开实际选中的同名文件：" .. dir)
    t.keys(":edit anchor.txt<CR>")
  end
end

local function unchanged_on_disk(t, path, expected, what)
  local lines = vim.fn.readfile(path)
  t.equal(#lines, #expected, what .. "（文件行数）")
  for i, line in ipairs(lines) do
    if line ~= expected[i] then t.equal(line, expected[i], ("%s：%s:%d"):format(what, path, i)) end
  end
end

local function split(t)
  local left, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local path = t.path()
  local disk = vim.fn.readfile(path)
  t.keys("21Gccunsaved in the first split<Esc>")
  t.equal(vim.bo[buf].modified, true, "分屏前有未保存的编辑")

  local list = t.open_picker("<Space>f")
  t.keys("anchor.txt")
  t.until_true("选中待旁开的文档", function() return t.selected_text(list):find("anchor.txt", 1, true) end)
  t.keys("<C-v>")
  t.closed()
  local side = api.nvim_get_current_win()
  assert(side ~= left and api.nvim_win_is_valid(left), "必须打开新窗口并保留原窗口")
  local old, new = t.rect(left), t.rect(side)
  assert(old.x + old.w <= new.x and old.y == new.y, "Ctrl-v 必须在右侧打开垂直分屏")
  t.equal({ api.nvim_win_get_buf(left), api.nvim_win_get_buf(side) }, { buf, buf }, "左右两侧共用同一缓冲区")
  t.keys("21G")
  t.equal(api.nvim_get_current_line(), "unsaved in the first split", "右侧能读到原窗口未保存的修改")
  t.keys("ccedited in the second split<Esc><C-w>h")
  t.equal(api.nvim_get_current_win(), left, "返回左侧窗口")
  t.keys("21G")
  t.equal(api.nvim_get_current_line(), "edited in the second split", "左侧能读到右侧修改")
  t.equal(vim.bo.modified, true, "分屏切换保留修改标记")
  unchanged_on_disk(t, path, disk, "打开分屏和切换不会写入磁盘")
end

local function replace_search(t)
  local before = t.origin()
  local list = t.open_picker("<Space>/")
  local first = "west fixture"
  t.keys(first)
  t.until_true("旧查询的实际结果显示在列表", function() return t.find_row(list, first) end)
  t.keys(("<BS>"):rep(#first) .. literal)
  t.until_true("新查询替换了旧查询的候选", function()
    local count = 0
    for _, row in ipairs(t.rows(list)) do
      if row:find(first, 1, true) then return end
      if row:find(literal, 1, true) then count = count + 1 end
    end
    return count == 2
  end)
  t.keys(("<BS>"):rep(#literal) .. "east fixture")
  t.keys("<Esc>")
  t.closed()
  t.equal(t.snapshot(), before, "重新输入后立即取消，保持原编辑位置")

  t.keys(":rightbelow vsplit same-note.md<CR>")
  t.until_true("切到新的右侧编辑窗", function() return t.path() == t.root .. "/same-note.md" end)
  local editing = t.snapshot()
  local deadline = vim.uv.hrtime() + 5e8
  t.until_true("已关闭搜索不会在后续刷新中抢焦点", function()
    assert(not t.window("snacks_picker_list") and not t.preview(), "离开后重新出现了搜索窗口")
    t.equal(t.snapshot(), editing, "晚到结果不能修改新窗口或视口")
    return vim.uv.hrtime() >= deadline
  end)
end

local function export_literal(t)
  local list = t.open_picker("<Space>/")
  t.keys(literal)
  t.until_true("真实 rg 显示两个同名文件的字面命中", function()
    local count = 0
    for _, row in ipairs(t.rows(list)) do
      if row:find(literal, 1, true) then count = count + 1 end
    end
    return count == 2
  end)
  t.keys("<C-q>")
  t.closed()
  local qf = t.until_true("Ctrl-q 打开结果窗口并保留 quickfix 项", function()
    local list = vim.fn.getqflist({ winid = 0, size = 0 })
    return list.winid ~= 0 and list.size > 0 and list.winid
  end)
  local hits = {}
  for _, item in ipairs(vim.fn.getqflist()) do
    hits[#hits + 1] = { t.path(item.bufnr), item.lnum, item.col, item.valid }
  end
  table.sort(hits, function(a, b) return a[1] < b[1] end)
  t.equal(hits, { { t.root .. "/east/same.txt", 13, 6, 1 }, { t.root .. "/west/same.txt", 24, 6, 1 } },
    "只保留字面命中（排除 A0xxx），并保存精确文件、行和列")
  if api.nvim_get_current_win() ~= qf then t.keys(":copen<CR>") end
  t.until_true("进入 quickfix 并阅读匹配的源文本", function()
    return vim.bo.buftype == "quickfix" and t.find_row(api.nvim_get_current_win(), literal)
  end)
end

local function quickfix_edit(t)
  export_literal(t)
  expect_page_hints(t, "Enter Open")
  local id = vim.fn.getqflist({ id = 0 }).id
  t.keys(":cclose<CR>")
  t.keys(":copen<CR>")
  t.equal(vim.fn.getqflist({ id = 0 }).id, id, "关闭再打开仍是同一组结果")
  t.until_true("quicker 提供可编辑的结果行", function()
    return vim.bo.buftype == "quickfix" and vim.bo.modifiable and t.find_row(api.nvim_get_current_win(), literal)
  end)
  t.keys("<Space>q+")
  t.until_true("Space q+ 展开上下文", function() return #vim.fn.getqflist() > 2 end)
  t.keys("<Space>q-")
  t.until_true("Space q- 收起上下文", function() return #vim.fn.getqflist() == 2 end)
  local target
  for i, item in ipairs(vim.fn.getqflist()) do
    if t.path(item.bufnr) == t.root .. "/west/same.txt" then target = item; t.keys(i .. "G"); break end
  end
  local path, buf, line = t.path(target.bufnr), target.bufnr, target.lnum
  local disk, other = vim.fn.readfile(path), vim.fn.readfile(t.root .. "/east/same.txt")
  t.equal(vim.bo[buf].modified, false, "被编辑的源文件原先是干净的")
  assert(api.nvim_get_current_line():find(disk[line], 1, true), "实际结果行必须包含可编辑的源文本")
  t.keys("A [edited]<Esc>")
  t.equal(vim.bo.modified, true, "先在 quickfix 中编辑")
  t.keys(":write<CR>")
  local expected = disk[line] .. " [edited]"
  t.until_true("写入结果行后应用了源文本修改", function()
    return (api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_lines(buf, line - 1, line, false)[1] == expected)
      or vim.fn.readfile(path)[line] ~= disk[line]
  end)
  unchanged_on_disk(t, path, disk, "quicker :write 不得自动保存源文件")
  t.equal(api.nvim_buf_get_lines(buf, line - 1, line, false), { expected }, "结果行已应用到源缓冲区")
  t.equal(vim.bo[buf].modified, true, "等待用户另行保存源缓冲区")
  unchanged_on_disk(t, t.root .. "/east/same.txt", other, "同名的另一份文件未被改写")
end

local function result_history(t)
  export_literal(t)
  local source = vim.fn.getqflist({ id = 0 }).id
  local target = vim.fn.getqflist()[2]
  local path, pos = t.path(target.bufnr), { target.lnum, target.col - 1 }
  t.keys("2G")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "选择第二条结果")
  t.keys("<CR>")
  local function at_hit()
    return t.path() == path and vim.deep_equal(api.nvim_win_get_cursor(0), pos)
  end
  t.until_true("从 quickfix 进入所选命中的行列", at_hit)
  t.keys("G")
  local last = api.nvim_buf_line_count(0)
  t.equal(api.nvim_win_get_cursor(0)[1], last, "先进行一次原生文档内跳转")
  t.keys("<C-o>")
  t.until_true("第一次 Ctrl-o 优先撤回原生跳转", at_hit)
  t.keys("<C-o>")
  t.until_true("第二次 Ctrl-o 返回结果列表", function() return vim.bo.buftype == "quickfix" end)
  t.equal(vim.fn.getqflist({ id = 0 }).id, source, "后退回同一组结果")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "后退回原结果行")
  t.keys("<C-i>")
  t.until_true("Ctrl-i 从原结果前进到所选文件及行列", at_hit)
  t.keys("<C-i>")
  t.until_true("继续前进，原生跳转仍在", function()
    return t.path() == path and api.nvim_win_get_cursor(0)[1] == last
  end)
end

local function native_jumps(t)
  t.keys(":clearjumps<CR>")
  t.keys("13G40G90G")
  local buf = api.nvim_get_current_buf()
  t.keys("2<C-o>")
  t.equal({ api.nvim_get_current_buf(), api.nvim_win_get_cursor(0)[1] }, { buf, 13 }, "普通文档支持计数后退")
  t.keys("2<C-i>")
  t.equal({ api.nvim_get_current_buf(), api.nvim_win_get_cursor(0)[1] }, { buf, 90 }, "普通文档支持计数前进")
end

local function breakpoint(t)
  t.keys(":edit probe.lua<CR>")
  t.until_true("打开临时源码", function() return t.path() == t.root .. "/probe.lua" end)
  local buf = api.nvim_get_current_buf()
  local function placed()
    local signs = vim.fn.sign_getplaced(buf, { lnum = 1, group = "*" })[1].signs
    for _, sign in ipairs(signs) do
      if sign.name == "DapBreakpoint" and sign.lnum == 1 then return true end
    end
    return false
  end
  assert(not placed(), "临时项目已有断点")
  t.keys("<Space>db")
  t.until_true("Space db 在当前行设置 DAP 断点标记", placed)
  t.keys("<Space>db")
  t.until_true("再次按 Space db 移除该标记", function() return not placed() end)
end

local function command_line(t)
  vim.cmd.badd("east/same.txt")
  vim.cmd.badd("west/same.txt")
  local before = t.snapshot()
  vim.rpcnotify(1, "editor_test_hit_enter", { '"east/same.txt"', '"west/same.txt"', "Press ENTER" })
  t.keys(":ls<CR>")
  t.until_true("Enter 关闭缓冲区列表", function() return vim.fn.mode() == "n" and not t.find_row(nil, '"west/same.txt"') end)
  t.equal(t.snapshot(), before, "Enter 返回原编辑位置")

  local executed
  api.nvim_create_user_command("FixtureChoice", function(args) executed = args.args end, {
    nargs = 1, complete = function() return { "typedCandidate" } end,
  })
  t.keys(":FixtureCho")
  t.until_true("命令前缀自动展示候选", function() return t.find_row(nil, "FixtureChoice") end)
  t.equal(vim.fn.getcmdline(), "FixtureCho", "显示候选时保留手输前缀")
  t.keys("<Tab>")
  t.until_true("Tab 选中候选命令", function() return vim.fn.getcmdline() == "FixtureChoice" end)
  t.keys(" typed")
  t.until_true("手输参数时显示较长的候选", function() return t.find_row(nil, "typedCandidate") end)
  t.keys("<CR>")
  t.until_true("Enter 直接执行命令", function() return executed end)
  t.equal(executed, "typed", "实际执行参数保留手输内容")
end

local cases = {
  { id = "ui", label = "嵌入式 UI 自检", run = self_test, startup = { restart = { stdin = { "UI stdin" } } },
    restart = function(t) t.equal(api.nvim_get_current_line(), "UI stdin", "嵌入式 UI 的文本管道") end },
  { id = "palette", label = "命令面板的新入口与旧按键", run = palette },
  { id = "command-line", label = "多行命令输出与命令行补全", run = command_line },
  { id = "language", label = "双语选择、切换和重启", run = language, restart = language_after_restart },
  { id = "sidebar", label = "文件树与编辑窗", run = sidebar },
  { id = "cancel", label = "响应式预览与一键取消", run = cancel },
  { id = "duplicates", label = "同名路径与选择方向", run = duplicates },
  { id = "split", label = "右侧分屏共享未保存编辑", run = split },
  { id = "replace-search", label = "重新查询与取消后的焦点", run = replace_search },
  { id = "quickfix-edit", label = "字面搜索与 quickfix 编辑", run = quickfix_edit },
  { id = "result-history", label = "quickfix 来源与原生跳转往返", run = result_history },
  { id = "native-jumps", label = "原生计数跳转", run = native_jumps },
  { id = "breakpoint", label = "DAP 断点切换", run = breakpoint },
}
for _, file in ipairs({ "actions", "search", "lsp", "startup", "sessions", "tasks", "navigation_panels", "analysis_outline_ui", "analysis_documents_ui" }) do
  vim.list_extend(cases, dofile(vim.env.EDITOR_TESTS .. "/" .. file .. ".lua"))
end
return cases
