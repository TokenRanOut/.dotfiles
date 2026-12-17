local api = vim.api
local width = assert(tonumber(vim.env.EDITOR_TEST_WIDTH))
local root = assert(vim.uv.fs_realpath(vim.env.EDITOR_TEST_ROOT))
local t = { root = root, width = width }

function t.equal(actual, expected, what)
  if not vim.deep_equal(actual, expected) then
    error(("%s\n期望：%s\n实际：%s"):format(what, vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function t.until_true(what, check)
  local deadline = vim.uv.hrtime() + 4e9
  repeat
    local value = check()
    if value then return value end
    coroutine.yield()
  until vim.uv.hrtime() >= deadline
  error("等待超时：" .. what, 2)
end

function t.remains(what, ms, check)
  local deadline = vim.uv.hrtime() + ms * 1e6
  t.until_true(what, function()
    check()
    return vim.uv.hrtime() >= deadline
  end)
end

function t.keys(keys)
  assert(api.nvim_input(keys) == #keys, "按键未完整入队：" .. keys)
  coroutine.yield()
end

function t.path(buf)
  return vim.uv.fs_realpath(api.nvim_buf_get_name(buf or 0))
end

function t.snapshot()
  vim.cmd.redraw()
  local view = vim.fn.winsaveview()
  return { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(), cursor = api.nvim_win_get_cursor(0),
    top = view.topline, left = view.leftcol, topfill = view.topfill, skipcol = view.skipcol }
end

function t.origin()
  vim.wo.wrap = false
  vim.fn.winrestview({ lnum = 96, col = 165, topline = 88, leftcol = 135 })
  local state = t.snapshot()
  assert(state.top > 1 and state.left > 0, "起点必须具有纵向和横向滚动")
  return state
end

function t.window(ft)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.bo[api.nvim_win_get_buf(win)].filetype == ft then return win end
  end
end

function t.preview()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].snacks_picker_preview or vim.bo[api.nvim_win_get_buf(win)].filetype == "snacks_picker_preview" then
      return win
    end
  end
end

function t.rect(win)
  if not win then return { y = 1, x = 1, h = vim.o.lines, w = vim.o.columns } end
  local info = vim.fn.getwininfo(win)[1]
  -- winrow/wincol 包含浮窗边框；width/height 是正文尺寸。
  local border = api.nvim_win_get_config(win).border
  local function edge(index)
    if type(border) ~= "table" then return 0 end
    local char = border[index]
    if type(char) == "table" then char = char[1] end
    return char and char ~= "" and 1 or 0
  end
  return { y = info.winrow + info.winbar + edge(2), x = info.wincol + edge(8), h = info.height, w = info.width }
end

local function screen_line(row, col, width_)
  local chars, last = {}, col + width_ - 1
  while col <= last do
    local ch = vim.fn.screenstring(row, col)
    chars[#chars + 1] = ch
    col = col + (ch ~= "" and ch:byte() >= 128 and math.max(vim.fn.strdisplaywidth(ch), 1) or 1)
  end
  return table.concat(chars)
end

-- 仅读取合成后的屏幕单元；候选行的截断、虚拟文字和浮窗遮挡均会反映在结果中。
function t.rows(win)
  vim.cmd.redraw()
  local r, rows = t.rect(win), {}
  for y = r.y, math.min(r.y + r.h - 1, vim.o.lines) do
    rows[#rows + 1] = screen_line(y, r.x, math.min(r.w, vim.o.columns - r.x + 1))
  end
  return rows, r.y
end

function t.find_row(win, text)
  local rows, top = t.rows(win)
  for i, row in ipairs(rows) do
    if row:find(text, 1, true) then return i + top - 1 end
  end
end

function t.cursor_row(win)
  vim.cmd.redraw()
  local pos = api.nvim_win_get_cursor(win)
  local row = vim.fn.screenpos(win, pos[1], pos[2] + 1).row
  assert(row and row > 0, "列表光标不在屏幕上")
  return row
end

function t.selected_text(win)
  local rows, top = t.rows(win)
  return rows[t.cursor_row(win) - top + 1] or ""
end

function t.picker(query)
  return t.until_true("Snacks 列表出现，焦点位于插入模式的查询框", function()
    local list = t.window("snacks_picker_list")
    return vim.bo.filetype == "snacks_picker_input" and api.nvim_get_mode().mode:sub(1, 1) == "i"
      and (query == nil or api.nvim_get_current_line() == query) and list
  end)
end

function t.open_picker(keys)
  t.keys(keys)
  return t.picker()
end

function t.closed()
  t.until_true("选择器、查询框和预览均已关闭", function()
    return not (t.window("snacks_picker_input") or t.window("snacks_picker_list") or t.preview())
  end)
end

function t.select_row(list, target, down, up)
  for _ = 1, vim.o.lines do
    local here = t.cursor_row(list)
    if here == target then return end
    t.keys(here < target and (down or "<C-n>") or (up or "<C-p>"))
    local next_row = t.until_true("选择行发生移动", function()
      local row = t.cursor_row(list)
      return row ~= here and row
    end)
    assert(math.abs(next_row - target) < math.abs(here - target), "选择行移动方向错误")
  end
  error("未选中目标行：" .. target)
end

function t.select_match(list, query, match)
  t.keys(query)
  local selected, since
  local function matches(row)
    if type(match) == "function" then return match(row) end
    return row:find(match, 1, true)
  end
  t.until_true("选中与 " .. query .. " 匹配的可见候选", function()
    local rows, top = t.rows(list)
    local target
    for i, row in ipairs(rows) do
      if matches(row) then target = top + i - 1; break end
    end
    if not target then selected = nil; return end
    local here = t.cursor_row(list)
    local current = rows[here - top + 1] or ""
    if matches(current) then
      if current ~= selected then selected, since = current, vim.uv.hrtime() end
      return vim.uv.hrtime() - since >= 8e7
    end
    selected = nil
    t.keys(here < target and "<C-n>" or "<C-p>")
  end)
end

function t.layout_windows()
  return vim.tbl_filter(function(win) return api.nvim_win_get_config(win).relative == "" end, api.nvim_tabpage_list_wins(0))
end

local function run()
  local dir = vim.fs.dirname(root)
  for _, kind in ipairs({ "config", "data", "cache", "state", "run" }) do
    assert(vim.fs.relpath(dir, vim.fn.stdpath(kind)), "XDG 路径未按用例隔离：" .. kind)
  end
  t.equal(vim.env.HOME, dir .. "/home", "临时 HOME")
  t.equal(vim.env.TMPDIR, dir .. "/tmp", "临时 TMPDIR")
  for _, path in ipairs(vim.v.oldfiles) do
    assert(vim.fs.relpath(vim.env.EDITOR_TEST_BOX, vim.fs.abspath(path)), "文件历史越过临时目录：" .. path)
  end
  if vim.env.EDITOR_TEST_MODE == "acceptance" then
    t.equal(vim.fn.exepath("git"), vim.env.EDITOR_TEST_BOX .. "/bin/git", "Git 来自验收工具目录")
    t.equal(vim.env.GIT_CONFIG_GLOBAL, "/dev/null", "不读取用户 Git 配置")
    t.equal(vim.env.GIT_CEILING_DIRECTORIES, dir, "Git 只在临时项目内查找仓库")
  end
  local ui = api.nvim_list_uis()
  t.equal(#ui, 1, "真实 UI 连接数")
  t.equal({ ui[1].width, ui[1].height, vim.o.columns }, { width, 34, width }, "实际 UI 尺寸")
  t.equal(vim.uv.fs_realpath(vim.fn.getcwd()), root, "临时项目工作目录")
  local phase = vim.env.EDITOR_TEST_PHASE
  if vim.env.EDITOR_TEST_MODE == "acceptance" then
    t.equal(vim.uv.fs_realpath(vim.env.MYVIMRC or ""), dir .. "/config/nvim/init.lua", "真实默认入口")
    if phase == "run" then t.equal(vim.g.colors_name, "graphite", "全新状态的主题") end
    t.equal(vim.fn.exists(":Editor"), 2, ":Editor 命令")
  end
  for _, case in ipairs(dofile(vim.env.EDITOR_TESTS .. "/cases.lua")) do
    if case.id == vim.env.EDITOR_TEST_CASE then
      if not (case.startup or {})[phase] then t.equal(t.path(), root .. "/anchor.txt", "启动文件") end
      return case[phase](t)
    end
  end
  error("未知用例：" .. vim.env.EDITOR_TEST_CASE)
end

api.nvim_create_autocmd("VimEnter", { once = true, callback = function()
  vim.rpcnotify(1, "editor_test_started")
  local co = coroutine.create(run)
  local function step()
    local ok, err = coroutine.resume(co)
    if not ok then
      local trace = debug.traceback(co, tostring(err))
      local messages = api.nvim_exec2("messages", { output = true }).output
      local rows = t.rows()
      local cursor = api.nvim_win_get_cursor(0)
      local current = ("%s:%d:%d | %s | %s | win %d"):format(api.nvim_buf_get_name(0), cursor[1], cursor[2] + 1,
        vim.bo.filetype, api.nvim_get_mode().mode, api.nvim_get_current_win())
      vim.rpcnotify(1, "editor_test_done", false,
        trace .. "\n" .. current .. "\n" .. table.concat(rows, "\n") .. "\n:messages\n" .. messages)
    elseif coroutine.status(co) == "dead" then
      vim.rpcnotify(1, "editor_test_done", true)
    else
      vim.defer_fn(step, 10)
    end
  end
  vim.schedule(step)
end })
