local api = vim.api

local function theme_picker(t, zh)
  local list = t.open_picker("<Space><Space>")
  -- 先清空候选，确保随后的主题行确实由另一种语言的查询找回，不是默认列表残留。
  local none = "zqzqzqzqzqzq"
  t.keys(none)
  t.until_true("不匹配的查询没有候选", function()
    return t.rows(api.nvim_get_current_win())[1]:match("%f[%d]0/%d+") ~= nil
  end)
  t.select_match(list, ("<BS>"):rep(#none) .. (zh and "theme" or "主题"), function(row)
    local label = row:lower()
    if zh then return label:find("主题", 1, true) and not label:find("背景", 1, true) end
    return (label:match("%f[%a]theme%f[%A]") or label:match("colou?r%s*scheme"))
      and not label:find("background", 1, true)
  end)
  t.keys("<CR>")
  return t.picker("")
end

local function preview(t, list, scheme)
  t.select_match(list, scheme, scheme)
  t.until_true("选择候选后实际预览 " .. scheme, function() return vim.g.colors_name == scheme end)
end

-- 按文件名定位实际绘制的高亮段，不依赖状态栏插件的组名或某个固定 RGB 值。
local function filename_colors(win, winbar)
  local format = winbar and vim.wo[win].winbar or vim.wo[win].statusline
  if format == "" then format = winbar and vim.go.winbar or vim.go.statusline end
  local bar = api.nvim_eval_statusline(format, { winid = win, use_winbar = winbar, highlights = true,
    maxwidth = winbar and api.nvim_win_get_width(win) or vim.o.columns })
  local filename = vim.fs.basename(api.nvim_buf_get_name(api.nvim_win_get_buf(win)))
  local start = bar.str:find(filename, 1, true)
  if not start then return end
  local segment
  for _, hl in ipairs(bar.highlights) do
    if hl.start >= start then break end
    segment = hl
  end
  if not segment then return end
  local color = api.nvim_get_hl(0, { name = "Normal", link = false })
  for _, group in ipairs(segment.groups) do
    for k, v in pairs(api.nvim_get_hl(0, { name = group, link = false })) do color[k] = v end
  end
  if color.reverse then return { fg = color.bg, bg = color.fg } end
  return { fg = color.fg, bg = color.bg }
end

local function bars(left, right)
  local status, a, b = filename_colors(right, false), filename_colors(left, true), filename_colors(right, true)
  return status and a and b and { status, a, b }
end

local function theme(t)
  local left = api.nvim_get_current_win()
  t.keys(":rightbelow vsplit same-note.md<CR>")
  local right = api.nvim_get_current_win()
  local original = t.until_true("状态栏和两侧分屏标签均显示各自的文件名", function() return bars(left, right) end)
  t.equal({ vim.g.colors_name, vim.o.background }, { "graphite", "dark" }, "首次使用深色 graphite")

  local list = theme_picker(t, false)
  preview(t, list, "morning")
  t.keys("<CR>")
  t.closed()
  t.equal({ vim.g.colors_name, vim.o.background }, { "morning", "light" }, "确认内置浅色主题 morning")
  t.until_true("切换后状态栏与分屏标签都采用新配色", function()
    local current = bars(left, right)
    if not current then return end
    for i, color in ipairs(current) do
      if vim.deep_equal(color, original[i]) then return false end
    end
    return true
  end)

  t.keys(":EditorLanguage zh<CR>")
  list = theme_picker(t, true)
  preview(t, list, "retrobox")
  t.keys("<CR>")
  t.closed()
  t.equal({ vim.g.colors_name, vim.o.background }, { "retrobox", "light" }, "确认支持两种背景的 retrobox 浅色版本")

  -- 使用同一个主题的另一背景，把正在预览的状态与上次确认的默认值区分开。
  t.keys(":set background=dark<CR>")
  local before = { vim.g.colors_name, vim.o.background }
  t.equal(before, { "retrobox", "dark" }, "临时使用深色版本")
  list = theme_picker(t, true)
  preview(t, list, "peachpuff")
  t.equal(vim.o.background, "light", "候选确实将编辑器从深色切到浅色")
  t.keys("<Esc>")
  t.closed()
  t.equal({ vim.g.colors_name, vim.o.background }, before, "一次 Esc 恢复进入选择器前的主题和背景")
  t.equal(api.nvim_get_current_win(), right, "主题操作后返回原分屏")
end

local function theme_restart(t)
  t.equal({ vim.g.colors_name, vim.o.background }, { "retrobox", "light" }, "重启采用上次确认的默认主题和背景")
end

local function command(t, name, done)
  local list = t.open_picker("<Space><Space>")
  t.select_match(list, name, function(row) return row:match("%f[%a]" .. name .. "%f[%A]") end)
  t.keys("<CR>")
  t.closed()
  local state = t.until_true("执行或在命令行准备好 :" .. name, function()
    if done() then return "done" end
    if vim.fn.getcmdtype() == ":" and vim.trim(vim.fn.getcmdline()) == name then return "cmdline" end
  end)
  if state == "cmdline" then
    t.keys("<CR>")
    t.until_true("提交 :" .. name .. " 后执行", done)
  end
end

local function commands(t)
  local left = api.nvim_get_current_win()
  t.keys(":rightbelow vsplit probe.lua<CR>2G3|")
  local source = t.snapshot()
  t.open_picker(":Editor<CR>")
  t.keys("<Esc>")
  t.closed()
  t.equal(t.snapshot(), source, "普通模式取消面板后仍在原分屏和位置")

  local seen = {}
  local function record(name)
    return function()
      seen[name] = { api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) }
      api.nvim_set_current_line(name .. " ran here")
    end
  end
  api.nvim_create_user_command("FixtureGlobal", record("FixtureGlobal"), {})
  api.nvim_buf_create_user_command(source.buf, "FixtureLocal", record("FixtureLocal"), {})
  for _, name in ipairs({ "FixtureGlobal", "FixtureLocal" }) do
    t.keys("2G3|")
    command(t, name, function() return seen[name] end)
    t.equal(seen[name], { source.win, source.buf, source.cursor }, ":" .. name .. " 在发起面板的窗口和光标处执行")
    t.equal(api.nvim_get_current_line(), name .. " ran here", "源缓冲区包含命令产生的编辑")
  end
  t.keys(":EditorLanguage zh<CR>")
  command(t, "only", function() return not api.nvim_win_is_valid(left) end)
  t.equal(t.layout_windows(), { source.win }, "从面板运行内置 :only，保留发起面板的分屏")
end

local function step_reason(t, running)
  local source = t.snapshot()
  local list = t.open_picker("<Space><Space>")
  t.select_match(list, "step over", function(row) return row:lower():find("step over", 1, true) end)
  t.until_true("未暂停调试时，面板仍显示单步操作及不可用原因", function()
    local preview = t.preview()
    local screen = (t.selected_text(list) .. " " .. (preview and table.concat(t.rows(preview), " ") or "")):lower()
    return screen:find("paus", 1, true) or screen:find("stopped", 1, true)
      or (not running and (screen:match("no%s+[%a%s]*debug") or screen:find("start a debug session", 1, true)))
  end)
  t.keys("<Esc>")
  t.closed()
  t.equal(t.snapshot(), source, "查看不可用的操作后回到原文档")
end

local function dap_unavailable(t)
  step_reason(t, false)
  local source = api.nvim_get_current_win()
  local dap = require("dap")
  dap.adapters.fixture = { type = "executable", command = vim.v.progpath,
    args = { "--headless", "-u", "NONE", "-i", "NONE", "-n", "-l", vim.env.EDITOR_TESTS .. "/dap-adapter.lua" } }
  dap.run({ name = "Running fixture", type = "fixture", request = "launch" })
  t.until_true("后台调试适配器已完成握手且线程未暂停", function()
    local session = dap.session()
    return session and session.initialized and not session.stopped_thread_id
  end)
  if t.window("dap-view") then t.keys(":DapViewClose!<CR>") end
  t.until_true("调试面板已隐藏，会话仍在后台运行", function() return not t.window("dap-view") and dap.session() end)
  api.nvim_set_current_win(source)
  step_reason(t, true)
  dap.disconnect()
  t.until_true("验收用调试进程已断开", function() return not dap.session() end)
end

local function palette_priority(t)
  local selected
  local actions = require("editor.actions")
  actions.register({ id = "fixture.paused", en = "Fixture priority", zh = "暂停的测试动作",
    when = function() return false, "Fixture paused" end, run = function() selected = "paused" end })
  actions.register({ id = "fixture.ready", en = "Fixture priority ready", zh = "可用的测试动作",
    run = function() selected = "ready" end })
  local list = t.open_picker("<Space><Space>")
  t.keys("Fixture priority")
  t.until_true("可用动作排在精确匹配的禁用动作之前，保留禁用原因", function()
    return t.selected_text(list):find("Fixture priority ready", 1, true)
      and table.concat(t.rows(list), " "):find("Fixture paused", 1, true)
  end)
  t.keys("<CR>")
  t.closed()
  t.until_true("确认默认候选执行业务动作", function() return selected == "ready" end)
end

local function page_actions(t)
  local registry, context = require("editor.actions.registry"), require("editor.actions.context")
  local function first() return registry.items(context.capture())[1] end
  t.equal(vim.fn.maparg("?", "n"), "", "源码保留反向搜索")
  t.equal(first().shortcut, "Space /", "普通文档优先搜索")
  vim.fn.setqflist({ { filename = t.root .. "/anchor.txt", lnum = 12, col = 1, text = "page action" } })
  require("editor.views").show({ kind = "quickfix" })
  t.until_true("结果列表已安装局部操作", function() return vim.fn.maparg("<Space>q+", "n") ~= "" end)
  local win = api.nvim_get_current_win()
  local item = first()
  assert(item.page and not item.reason, item.text)
  local list = t.open_picker("<Space><Space>")
  t.until_true("命令面板优先当前结果列表操作", function() return t.selected_text(list):find(item.label, 1, true) end)
  t.keys("<Esc>")
  t.closed()
  t.equal(api.nvim_get_current_win(), win, "取消回到结果列表")
  vim.bo.modified = true
  local page = registry.items(context.capture(), true)
  local disabled, refresh
  for _, entry in ipairs(page) do
    assert(entry.page and entry.shortcut ~= "Space f", entry.text)
    if entry.shortcut == "Space q+" then disabled = entry.reason end
    if entry.id == "quicker.refresh" then refresh = entry.reason end
  end
  assert(disabled and disabled:find(":w", 1, true), "保留结果列表的编辑保护原因")
  assert(refresh, "保留无快捷键的结果列表操作与禁用原因")
  vim.bo.modified = false
  t.keys(":EditorLanguage zh<CR>:EditorPageActions Open selected result<CR>")
  list = t.picker("Open selected result")
  t.until_true("英文检索中文局部键", function() return t.selected_text(list):find("打开所选结果", 1, true) end)
  t.keys("<CR>")
  t.closed()
  t.until_true("回放原生结果跳转", function() return t.path() == t.root .. "/anchor.txt" and vim.fn.line(".") == 12 end)
end

local function explorer_actions(t)
  local files = t.open_picker("<Space>f")
  t.select_match(files, "anchor", "anchor.txt")
  t.keys("<C-\\><C-n>")
  api.nvim_set_current_win(files)
  t.open_picker("<Space>?")
  t.keys("<Esc>")
  t.until_true("帮助关闭后回到原文件选择器并保留搜索结果", function()
    return api.nvim_get_current_win() == files and t.selected_text(files):find("anchor.txt", 1, true)
  end)
  t.keys("<Esc>")
  t.closed()
  t.keys("<Space>e")
  local tree = t.until_true("文件树已聚焦", function()
    local win = require("editor.views").visible({ kind = "explorer" })
    return win and api.nvim_get_current_win() == win and t.find_row(win, "east") and win
  end)
  local buf = api.nvim_win_get_buf(tree)
  for _, key in ipairs({ "<Esc>", "<CR>" }) do
    t.open_picker("<Space>?")
    local list = Snacks.picker.get({ source = "editor_page_actions" })[1].list.win.win
    t.select_match(list, "上级目录", "Go to parent directory")
    t.keys(key)
    t.until_true("关闭帮助后保留文件树和焦点", function()
      return not api.nvim_win_is_valid(list) and api.nvim_get_current_win() == tree and api.nvim_win_get_buf(tree) == buf
    end)
    local root = key == "<Esc>" and t.root or vim.fs.dirname(t.root)
    t.until_true("仅确认时切换文件树根目录", function()
      return require("editor.views").visible({ kind = "explorer", root = root }) == tree
    end)
  end
end

local function review_actions(t)
  -- 模拟 CodeDiff 在普通文件缓冲区安装的局部键，验证面板按实际映射展示。
  local keys = {
    ["[c"] = "Previous hunk", ["]c"] = "Next hunk", ["[f"] = "Previous file",
    ["]f"] = "Next file", q = "Close codediff tab",
  }
  vim.t.vv_bufferline_ignore = true
  for key, desc in pairs(keys) do vim.keymap.set("n", key, function() end, { buffer = true, desc = desc }) end
  local ctx = require("editor.actions.context").capture()
  local registry = require("editor.actions.registry")
  assert(registry.items(ctx)[1].page, "差异窗格优先局部操作")
  for _, item in ipairs(registry.items(ctx, true)) do
    if not item.reason and item.zh:find("CodeDiff：", 1, true) then keys[item.shortcut] = nil end
  end
  t.equal(keys, {}, "差异导航和退出键均有中文说明")
end

local function mouse_menu(t)
  local source = api.nvim_get_current_win()
  api.nvim_buf_set_lines(0, 0, -1, false, { "alpha omega", "second" })
  local clip = {}
  vim.g.clipboard = { name = "fixture", copy = { ["+"] = function(lines) clip = lines end, ["*"] = function() end },
    paste = { ["+"] = function() return { clip, "v" } end, ["*"] = function() return { {}, "v" } end }, cache_enabled = 0 }
  vim.fn["provider#clipboard#Executable"]()
  local function click(win, line, col, button)
    vim.cmd.redraw()
    local p = vim.fn.screenpos(win, line, col)
    api.nvim_input_mouse(button, "press", "", 0, p.row - 1, p.col - 1)
    api.nvim_input_mouse(button, "release", "", 0, p.row - 1, p.col - 1)
    coroutine.yield()
  end
  local function open(line, col)
    click(source, line, col, "right")
    return t.until_true("右键打开菜单", function()
      local win = api.nvim_get_current_win()
      return win ~= source and vim.fn.getline(1):find('"+y', 1, true) and win
    end)
  end
  t.keys("gg0ve")
  local menu = open(1, 3)
  click(menu, 1, 3, "left")
  t.until_true("复制保留选区", function() return clip[1] == "alpha" end)
  menu = open(2, 2)
  click(menu, 2, 3, "left")
  t.until_true("粘贴使用点击位置", function() return vim.fn.getline(2) == "salphaecond" end)
  menu = open(2, 2)
  local row = vim.fn.search([[^\s*Git\s]], "nw")
  click(menu, row, 3, "left")
  t.until_true("Git 子菜单展示文件差异快捷键", function()
    return vim.fn.search([[Space gd]], "nw") > 0
  end)
  t.keys("<Esc>")
  t.equal(api.nvim_get_current_win(), source, "关闭菜单回到源码")
end

return {
  { id = "page-actions", label = "结果列表局部操作、禁用原因和双语检索", run = page_actions },
  { id = "explorer-actions", label = "文件树嵌套帮助的取消与执行", run = explorer_actions },
  { id = "review-actions", label = "差异窗格按实际局部键展示操作", run = review_actions },
  { id = "mouse-menu", label = "源码右键菜单与系统剪贴板", run = mouse_menu },
  { id = "theme", label = "双语主题搜索、预览、确认与重启", run = theme, restart = theme_restart },
  { id = "commands", label = "内置、全局和缓冲区命令从原窗口执行", run = commands },
  { id = "palette-priority", label = "优先可用动作并保留禁用原因", run = palette_priority },
  { id = "dap-unavailable", label = "保留不可用的单步操作及原因", run = dap_unavailable },
}
