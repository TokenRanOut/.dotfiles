local api = vim.api

local function restored(t, file)
  t.until_true("恢复项目文档 " .. file, function() return t.path() == t.root .. "/" .. file end)
end

local function layout(t)
  local function split_tree(node)
    if node[1] == "leaf" then return { "leaf", t.path(api.nvim_win_get_buf(node[2])) } end
    local children = {}
    for _, child in ipairs(node[2]) do children[#children + 1] = split_tree(child) end
    return { node[1], children }
  end
  local tabs = {}
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    local windows = {}
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
      if api.nvim_win_get_config(win).relative == "" then
        windows[#windows + 1] = api.nvim_win_call(win, function()
          local view = vim.fn.winsaveview()
          return { file = t.path(), cursor = api.nvim_win_get_cursor(0), top = view.topline, left = view.leftcol,
            position = api.nvim_win_get_position(win), width = api.nvim_win_get_width(win), height = api.nvim_win_get_height(win) }
        end)
      end
    end
    tabs[#tabs + 1] = { windows = windows, splits = split_tree(vim.fn.winlayout(api.nvim_tabpage_get_number(tab))) }
  end
  return tabs
end

local function capture(t)
  vim.cmd.redraw()
  vim.fn.writefile({ vim.json.encode(layout(t)) }, vim.fs.dirname(t.root) .. "/layout.json")
end

local function check_layout(t)
  local expected = vim.json.decode(table.concat(vim.fn.readfile(vim.fs.dirname(t.root) .. "/layout.json"), "\n"))
  t.remains("恢复布局稳定", 250, function() end)
  t.equal(layout(t), expected, "恢复文件、分屏方向与尺寸、标签页、光标与双向滚动")
  t.equal(t.path(), t.root .. "/west/same.txt", "恢复活动标签页")
end

local function arrange(t)
  t.keys(":edit anchor.txt<CR>")
  t.origin()
  t.keys(":vsplit east/same.txt<CR>:vertical resize 27<CR>25Gzt:split probe.lua<CR>:resize 9<CR>")
  t.keys(":tabedit west/same.txt<CR>35Gzt")
  capture(t)
end

local function quickfix(t)
  vim.fn.setqflist({ { filename = t.root .. "/east/same.txt", lnum = 11, text = "session fixture" } })
  t.keys(":copen<CR>")
end

local function other_project(t)
  local dir = t.root .. "/second"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "second project", "independent session" }, dir .. "/second.txt")
  return dir
end

local function switch(t, dir, file)
  local ok, reason = require("editor.workspace").open(dir)
  assert(ok, reason)
  t.equal(vim.fn.getcwd(), dir, "切换到指定项目")
  if file then t.until_true("目标项目恢复原文档", function() return t.path() == dir .. "/" .. file end) end
end

local function alternate(t)
  local second = other_project(t)
  t.keys(":edit east/same.txt<CR>23G")
  switch(t, second)
  t.keys(":edit second.txt<CR>2G")
  switch(t, t.root, "east/same.txt")
  t.equal(api.nvim_win_get_cursor(0)[1], 23, "项目 A 的阅读位置")
  switch(t, second, "second.txt")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "项目 B 的阅读位置")
end

local function alternate_restored(t)
  restored(t, "east/same.txt")
  t.equal(api.nvim_win_get_cursor(0)[1], 23, "重启后项目 A 的阅读位置")
  switch(t, t.root .. "/second", "second.txt")
  t.equal(api.nvim_win_get_cursor(0)[1], 2, "重启后项目 B 的阅读位置")
  switch(t, t.root, "east/same.txt")
end

local function protected(t)
  t.keys(":set cmdheight=4<CR>")
  local second = other_project(t)
  t.keys(":edit east/same.txt<CR>")
  switch(t, second)
  switch(t, t.root, "east/same.txt")
  local session = vim.v.this_session
  local before = vim.fn.readfile(session)
  local function blocked(buf)
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    local ok, reason = require("editor.workspace").open(second)
    assert(not ok and reason, "资源保护返回原因")
    t.equal(vim.fn.getcwd(), t.root, "保护当前项目目录")
    t.equal(api.nvim_buf_get_lines(buf, 0, -1, false), lines, "保护资源原文")
    t.equal(vim.fn.readfile(session), before, "保护已保存会话")
    t.keys("<Ignore>")
  end
  t.keys("iunsaved <Esc>")
  local source = api.nvim_get_current_buf()
  blocked(source)
  t.keys("u")
  quickfix(t)
  local result = api.nvim_get_current_buf()
  t.keys("iupdated <Esc>")
  blocked(result)
  t.keys("u:cclose<CR>")
  for _, kind in ipairs({ "nofile", "nowrite", "prompt" }) do
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = kind
    api.nvim_buf_set_lines(buf, 0, -1, false, { "draft " .. kind })
    blocked(buf)
    api.nvim_buf_delete(buf, { force = true })
  end
  t.keys(":botright new<CR>")
  local terminal = api.nvim_get_current_buf()
  local job = vim.fn.jobstart({ "sh", "-c", "read answer" }, { term = true })
  assert(job > 0, "启动受保护终端")
  blocked(terminal)
  vim.fn.jobstop(job)
  t.until_true("终端任务已结束", function() return vim.fn.jobwait({ job }, 0)[1] ~= -1 end)
  api.nvim_buf_delete(terminal, { force = true })
  local log = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(log, "intellij://build-log")
  vim.bo[log].bufhidden = "hide"
  vim.bo[log].filetype = "intellij-build-log"
  api.nvim_buf_set_lines(log, 0, -1, false, { "Build complete" })
  switch(t, second)
  assert(not api.nvim_buf_is_loaded(log), "隐藏的 IntelliJ 构建日志随旧项目清理")
  switch(t, t.root, "east/same.txt")
end

local function panels(t)
  t.keys(":edit east/same.txt<CR>")
  local source = api.nvim_get_current_win()
  local views = require("editor.views")
  t.keys("<Space>e")
  t.until_true("实际文件树已打开", function() return #Snacks.picker.get({ source = "explorer" }) > 0 end)
  api.nvim_set_current_win(source)
  local ns = api.nvim_create_namespace("session.diagnostics")
  vim.diagnostic.set(ns, api.nvim_get_current_buf(), {
    { lnum = 10, col = 0, message = "session diagnostic", severity = vim.diagnostic.severity.WARN },
  })
  views.show({ kind = "diagnostics" })
  t.until_true("诊断面板显示内容", function()
    local win = t.window("trouble")
    return win and t.find_row(win, "session diagnostic")
  end)
  api.nvim_set_current_win(source)
  views.show({ kind = "tasks" })
  t.until_true("任务列表已打开", function() return t.window("OverseerList") end)
end

local function clean_restored(t)
  restored(t, "east/same.txt")
  t.equal(#t.layout_windows(), 1, "恢复源码布局")
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local name = api.nvim_buf_get_name(buf)
    assert(not name:match("quickfix%-%d+") and not name:match("^codediff://"), "工具资源保持临时身份")
  end
end

local function panels_restored(t)
  clean_restored(t)
  panels(t)
  local second = other_project(t)
  switch(t, second)
  t.keys(":edit second.txt<CR>")
  switch(t, t.root, "east/same.txt")
  clean_restored(t)
end

local function dirty_exit(t)
  local second = other_project(t)
  t.keys(":edit east/same.txt<CR>")
  switch(t, second)
  t.keys(":edit second.txt<CR>")
  switch(t, t.root, "east/same.txt")
  t.keys(":edit west/same.txt<CR>iunsaved <Esc>")
  assert(vim.bo.modified, "强制退出前存在用户编辑")
end

local function review(t)
  t.keys(":edit east/same.txt<CR>")
  for _, args in ipairs({
    { "init" }, { "add", "." },
    { "-c", "user.name=Acceptance", "-c", "user.email=acceptance@example.test", "commit", "-m", "session fixture" },
  }) do
    local command = { "git", "-C", t.root }
    vim.list_extend(command, args)
    local result = vim.system(command, { text = true }):wait()
    assert(result.code == 0, result.stderr)
  end
  local lines = vim.fn.readfile(t.root .. "/east/same.txt")
  lines[11] = "changed for review"
  vim.fn.writefile(lines, t.root .. "/east/same.txt")
  t.keys(":edit<CR>:CodeDiff --side-by-side<CR>")
  t.until_true("实际 Diff 历史侧与工作树侧已打开", function()
    local historical, document
    for _, win in ipairs(t.layout_windows()) do
      local buf = api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "nowrite" and api.nvim_buf_line_count(buf) > 1 then historical = true end
      if t.path(buf) == t.root .. "/east/same.txt" then document = true end
    end
    return historical and document
  end)
end

local function review_saved(t)
  review(t)
  local before = {}
  for _, win in ipairs(t.layout_windows()) do
    local buf = api.nvim_win_get_buf(win)
    before[win] = { buf = buf, type = vim.bo[buf].buftype, modifiable = vim.bo[buf].modifiable,
      diff = vim.wo[win].diff, scrollbind = vim.wo[win].scrollbind, winfixbuf = vim.wo[win].winfixbuf }
  end
  t.keys(":silent lua require('editor.workspace').save()<CR>")
  for win, expected in pairs(before) do
    local buf = api.nvim_win_get_buf(win)
    t.equal({ buf = buf, type = vim.bo[buf].buftype, modifiable = vim.bo[buf].modifiable,
      diff = vim.wo[win].diff, scrollbind = vim.wo[win].scrollbind, winfixbuf = vim.wo[win].winfixbuf },
      expected, "保存会话后保留现场 Diff 窗口与保护选项")
  end
end

local function review_restored(t)
  restored(t, "east/same.txt")
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
      local buf = api.nvim_win_get_buf(win)
      t.equal({ vim.bo[buf].buftype, t.path(buf), vim.bo[buf].modifiable },
        { "", t.root .. "/east/same.txt", true }, "Diff 重启只恢复可编辑工作树文档")
    end
  end
end

local function historical_project(t)
  for _, args in ipairs({
    { "init" }, { "add", "." },
    { "-c", "user.name=Acceptance", "-c", "user.email=acceptance@example.test", "commit", "-m", "first revision" },
  }) do
    local command = { "git", "-C", t.root }
    vim.list_extend(command, args)
    local result = vim.system(command, { text = true }):wait()
    assert(result.code == 0, result.stderr)
  end
  local lines = vim.fn.readfile(t.root .. "/east/same.txt")
  lines[11] = "historical second revision"
  vim.fn.writefile(lines, t.root .. "/east/same.txt")
  local result = vim.system({ "git", "-C", t.root, "-c", "user.name=Acceptance",
    "-c", "user.email=acceptance@example.test", "commit", "-am", "second revision" }, { text = true }):wait()
  assert(result.code == 0, result.stderr)
  t.keys(":edit east/same.txt<CR>23G")
end

local function historical_only(t)
  clean_restored(t)
  t.keys(":CodeDiff file HEAD~1 HEAD --side-by-side<CR>")
  t.until_true("两个历史版本均加载为临时只读文档", function()
    local versions = {}
    for _, win in ipairs(t.layout_windows()) do
      local buf = api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype ~= "nowrite" or vim.bo[buf].modifiable
        or not api.nvim_buf_get_name(buf):match("^codediff://") then return false end
      versions[#versions + 1] = api.nvim_buf_get_lines(buf, 10, 11, false)[1]
    end
    return vim.deep_equal(versions, { "word: PickerToken east", "historical second revision" })
  end)
  t.keys(":tabprevious<CR>:q<CR>")
  t.equal(#api.nvim_list_tabpages(), 1, "退出源码标签后仅余历史比较")
  t.equal(#t.layout_windows(), 2, "历史比较保留双侧窗口")
  for _, win in ipairs(t.layout_windows()) do
    t.equal(vim.bo[api.nvim_win_get_buf(win)].buftype, "nowrite", "退出前全为历史窗口")
  end
  local session = vim.fn.readfile(vim.v.this_session)
  local saved, reason = require("editor.workspace").save()
  assert(saved == false and reason, "仅余工具窗口时拒绝手动保存")
  t.equal(vim.fn.readfile(vim.v.this_session), session, "空文档布局保留原会话")
  assert(not table.concat(session, "\n"):find("codediff://", 1, true), "有效会话仅持久化源码身份")
  vim.fn.writefile(session, vim.fs.dirname(t.root) .. "/historical-session.vim")
end

local function historical_restored(t)
  clean_restored(t)
  t.equal(api.nvim_win_get_cursor(0)[1], 23, "恢复历史比较前的源码阅读位置")
  t.equal(vim.fn.readfile(vim.v.this_session),
    vim.fn.readfile(vim.fs.dirname(t.root) .. "/historical-session.vim"), "纯历史窗口退出保留有效源码会话")
end

return {
  { id = "session-diff-historical", label = "纯历史比较退出与重启保留有效源码会话",
    phases = { "run", "restart", "verify" }, run = historical_project, restart = historical_only, verify = historical_restored,
    startup = { run = { args = {} }, restart = { args = {} }, verify = { args = { "." } } },
    exit = { run = ":q<CR>", restart = ":qa<CR>" } },
  { id = "session-dirty-exit", label = "强制退出含修改文档时保留已保存会话",
    startup = { run = { args = {} }, restart = { args = {} } }, exit = { run = ":q!<CR>" },
    run = dirty_exit, restart = clean_restored },
  { id = "session-diff-live", label = "保存会话保留现场 Diff 布局与保护选项",
    startup = { run = { args = {} } }, run = review_saved },
  { id = "session-diff", label = "Diff 审阅退出后恢复工作树文档",
    startup = { run = { args = {} }, restart = { args = { "." } } }, exit = { run = ":qa<CR>" },
    run = review, restart = review_restored },
  { id = "session-projects", label = "两个项目交替切换并重启各自会话",
    startup = { run = { args = {} }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = alternate, restart = alternate_restored },
  { id = "session-protection", label = "会话切换保护修改、草稿与运行终端",
    startup = { run = { args = {} }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = protected, restart = clean_restored },
  { id = "session-panels", label = "文件树诊断任务面板与自动会话协作",
    startup = { run = { args = { "." } }, restart = { args = {} } }, exit = { run = ":qa<CR>" },
    run = panels, restart = panels_restored },
  { id = "session-layout", label = "qa 自动保存分屏标签与阅读位置", run = arrange, restart = check_layout,
    startup = { run = { args = {} }, restart = { args = { "." } } }, exit = { run = ":qa<CR>" } },
  { id = "session-windows", label = "逐窗 q 后恢复最后文档与已访问文件",
    startup = { run = { args = { "." } }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":edit east/same.txt<CR>:vsplit west/same.txt<CR>:q<CR>")
      t.equal(t.path(), t.root .. "/east/same.txt", "逐窗退出保留最后文档")
    end,
    restart = function(t)
      restored(t, "east/same.txt")
      t.equal(#t.layout_windows(), 1, "恢复最后编辑布局")
      assert(vim.fn.buflisted(t.root .. "/west/same.txt") == 1, "保留已访问文档")
    end },
  { id = "session-dirty-results", label = "源码窗口退出时保留未应用的结果编辑",
    run = function(t)
      local path = t.root .. "/east/same.txt"
      local line = vim.fn.readfile(path)[11]
      vim.fn.setqflist({ { filename = path, lnum = 11, text = line } })
      t.keys(":copen<CR>")
      t.until_true("结果已可编辑", function()
        return vim.bo.buftype == "quickfix" and vim.bo.modifiable and api.nvim_get_current_line():find(line, 1, true)
      end)
      local results = api.nvim_get_current_buf()
      t.keys("A pending<Esc>")
      t.equal(vim.bo.modified, true, "结果已修改")
      t.keys("<C-w>p:q<CR>")
      t.equal(api.nvim_get_current_buf(), results, "保留结果窗口")
      assert(vim.bo.modified and api.nvim_get_current_line():find("pending", 1, true), "结果修改仍在")
    end },
  { id = "session-tool-last", label = "一次 q 退出源码和结果列表并恢复文档",
    startup = { run = { args = {} }, restart = { args = { "." } } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":edit east/same.txt<CR>")
      quickfix(t)
      t.keys("<C-w>p")
      t.equal(t.path(), t.root .. "/east/same.txt", "从源码窗口退出")
      t.equal(#t.layout_windows(), 2, "保留结果列表直到退出")
    end,
    restart = function(t) restored(t, "east/same.txt") end },
  { id = "session-placeholder", label = "一次 q 清理启动占位页，保留主动新建的文档",
    startup = { run = { args = { "." } }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":vsplit east/same.txt<CR>")
      t.equal(#t.layout_windows(), 2, "启动空页旁打开文档")
    end,
    restart = function(t)
      restored(t, "east/same.txt")
      t.equal(#t.layout_windows(), 1, "恢复时仅保留文档")
      t.keys(":vnew<CR><C-w>p:q<CR>")
      t.equal(api.nvim_buf_get_name(0), "", "新建空文档仍可编辑")
    end },
  { id = "session-tree-last", label = "文件树打开时一次 q 退出并恢复源码",
    startup = { run = { args = {} }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":edit anchor.txt<CR>")
      local source = api.nvim_get_current_win()
      t.keys("<Space>e")
      t.until_true("文件树打开", function() return t.window("snacks_picker_list") end)
      api.nvim_set_current_win(source)
    end,
    restart = function(t)
      restored(t, "anchor.txt")
      t.equal(#t.layout_windows(), 1, "恢复源码窗口")
    end },
}
