local api = vim.api
local width = assert(tonumber(vim.env.EDITOR_TEST_WIDTH))
local root = assert(vim.uv.fs_realpath(vim.env.EDITOR_TEST_ROOT))
local t = { root = root, width = width }

function t.equal(actual, expected, what)
  assert(vim.deep_equal(actual, expected), ("%s\n期望：%s\n实际：%s"):format(
    what, vim.inspect(expected), vim.inspect(actual)))
end

function t.until_true(what, check)
  local deadline = vim.uv.hrtime() + 3e9
  repeat
    if check() then return end
    coroutine.yield()
  until vim.uv.hrtime() >= deadline
  error("等待超时：" .. what, 2)
end

function t.keys(keys)
  assert(api.nvim_input(keys) == #keys, "按键未完整入队：" .. keys)
  coroutine.yield()
end

function t.windows(role)
  return vim.tbl_filter(function(win) return vim.w[win].editor_role == role end, api.nvim_tabpage_list_wins(0))
end

-- 读取已经合成的 UI 网格，包含浮窗、截断后的文字和虚拟文本。
function t.rows(role)
  vim.cmd.redraw()
  local rows = {}
  local function rect(top, left, height, columns)
    for r = top, math.min(top + height - 1, vim.o.lines) do
      local row = {}
      for c = left, math.min(left + columns - 1, vim.o.columns) do
        row[#row + 1] = vim.fn.screenstring(r, c)
      end
      rows[#rows + 1] = table.concat(row)
    end
  end
  if role then
    for _, win in ipairs(t.windows(role)) do
      local info = vim.fn.getwininfo(win)[1]
      rect(info.winrow, info.wincol, info.height, info.width)
    end
  else
    rect(1, 1, vim.o.lines, vim.o.columns)
  end
  return rows
end

function t.visible(role, text)
  return table.concat(t.rows(role), "\n"):find(text, 1, true) ~= nil
end

function t.snapshot()
  vim.cmd.redraw()
  local view = vim.fn.winsaveview()
  return { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(),
    cursor = api.nvim_win_get_cursor(0), top = view.topline, left = view.leftcol,
    topfill = view.topfill, skipcol = view.skipcol }
end

function t.origin()
  vim.wo.wrap = false
  vim.fn.winrestview({ lnum = 96, col = 165, topline = 88, leftcol = 135 })
  local state = t.snapshot()
  assert(state.top > 1 and state.left > 0, "起点必须具有纵向和横向滚动")
  return state
end

function t.path()
  return vim.uv.fs_realpath(api.nvim_buf_get_name(0))
end

local cases = dofile(vim.env.EDITOR_TESTS .. "/cases.lua")
local name = vim.env.EDITOR_TEST_CASE
local function run()
  for _, kind in ipairs({ "config", "data", "state", "cache", "run" }) do
    assert(vim.fs.relpath(vim.env.EDITOR_TEST_BOX, vim.fn.stdpath(kind)), "XDG 路径不在临时目录：" .. kind)
  end
  assert(vim.fn.executable("git") == 0, "验收进程不应使用宿主的 Git")
  local ui = api.nvim_list_uis()
  t.equal(#ui, 1, "真实 UI 连接数")
  t.equal({ ui[1].width, ui[1].height, vim.o.columns }, { width, 34, width }, "实际 UI 尺寸")
  t.equal(t.path(), root .. "/anchor.txt", "启动文件")
  t.equal(vim.uv.fs_realpath(vim.fn.getcwd()), root, "项目工作目录")
  if name ~= "ui" then
    t.equal(vim.fn.exists(":Editor"), 2, "编辑器入口必须注册 :Editor")
    t.equal(vim.uv.fs_realpath(require("editor.nav").root()), root, "导航根目录")
  end
  for _, case in ipairs(cases) do
    if case.name == name then case.run(t); return end
  end
  error("未知用例：" .. name)
end

-- 每次让出事件循环后再继续测试，真实按键、TextChangedI 和异步回调均可正常执行。
api.nvim_create_autocmd("VimEnter", { once = true, callback = function()
  local co = coroutine.create(run)
  local function step()
    local ok, err = coroutine.resume(co)
    if not ok then
      local trace = debug.traceback(co, tostring(err))
      local messages = api.nvim_exec2("messages", { output = true }).output
      vim.rpcnotify(1, "editor_test_done", false,
        trace .. "\n" .. table.concat(t.rows(), "\n") .. "\n:messages\n" .. messages)
    elseif coroutine.status(co) == "dead" then
      vim.rpcnotify(1, "editor_test_done", true)
    else
      vim.defer_fn(step, 10)
    end
  end
  vim.schedule(step)
end })
