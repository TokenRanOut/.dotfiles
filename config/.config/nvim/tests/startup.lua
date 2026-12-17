local api = vim.api
local pipe = { "piped input: 项目", "second line [.*]" }

local function directory(t)
  local function editing()
    local name = api.nvim_buf_get_name(0)
    return #t.layout_windows() == 1 and vim.bo.buftype == "" and vim.bo.modifiable and vim.fn.isdirectory(name) == 0
      and not t.window("snacks_picker_list")
  end
  t.until_true("无会话的 nvim . 进入普通编辑窗口", editing)
  t.remains("目录启动后保留编辑焦点", 250, function() assert(editing(), "工具取代了初始编辑区") end)
  t.keys("iEditable project<Esc>")
  t.equal(api.nvim_get_current_line(), "Editable project", "能直接输入文本")
  t.keys("u:edit east/same.txt<CR>:rightbelow vsplit probe.lua<CR>")
  vim.fn.setqflist({ { filename = t.root .. "/probe.lua", lnum = 2, col = 1, text = "session tool" } })
  t.keys(":copen<CR>")
  t.until_true("保存前已打开可编辑的 quickfix 结果行", function()
    local qf = vim.fn.getqflist({ size = 0, winid = 0 })
    return vim.bo.buftype == "quickfix" and vim.bo.modifiable and qf.winid == api.nvim_get_current_win() and qf.size == 1
  end)
end

local function no_quickfix_files()
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local name = api.nvim_buf_get_name(buf)
    if vim.bo[buf].buftype == "" then
      assert(not vim.fs.basename(name):match("^quickfix%-%d+$"), "会话把 quickfix 恢复成了普通文件：" .. name)
    end
  end
end

local function restored(t)
  local function documents()
    local files = {}
    for _, win in ipairs(t.layout_windows()) do
      local buf = api.nvim_win_get_buf(win)
      files[#files + 1] = vim.bo[buf].buftype == "" and (t.path(buf) or "") or ("tool:" .. vim.bo[buf].filetype)
    end
    table.sort(files)
    return files
  end
  local expected = { t.root .. "/east/same.txt", t.root .. "/probe.lua" }
  t.until_true("从 nvim . 恢复会话中的两个源码分屏", function() return vim.deep_equal(documents(), expected) end)
  t.remains("恢复后不重开先前的工具窗口", 250, function()
    t.equal(documents(), expected, "恢复的布局只包含源码分屏")
    no_quickfix_files()
    assert(vim.list_contains(expected, t.path()) and not t.window("snacks_picker_list"), "当前焦点未留在源码")
  end)
end

local function previous_session(t)
  t.keys(":edit west/same.txt<CR>")
end

local function explicit_files(t)
  local first, second = t.root .. "/probe.lua", t.root .. "/same-note.md"
  t.equal({ t.path(), vim.fn.argc() }, { first, 2 }, "有旧会话时仍打开第一个显式文件")
  t.keys(":next<CR>")
  t.equal(t.path(), second, ":next 进入第二个显式文件")
  t.keys(":previous<CR>")
  t.equal(t.path(), first, ":previous 回到第一个显式文件")
  t.equal(#t.layout_windows(), 1, "显式文件未叠加旧会话布局")
end

local function stdin(t)
  t.remains("有旧会话时保留标准输入", 250, function()
    t.equal(api.nvim_buf_get_lines(0, 0, -1, false), pipe, "管道的两行原文完整保留")
    t.equal({ api.nvim_buf_get_name(0), vim.bo.buftype, vim.bo.modifiable, vim.bo.modified },
      { "", "", true, true }, "焦点位于可编辑、未保存的标准输入缓冲区")
  end)
end

local function original_session(t)
  t.until_true("特殊启动退出后仍保留原项目会话", function() return t.path() == t.root .. "/west/same.txt" end)
end

return {
  { id = "auto-directory", label = "目录启动实际 q 退出后自动恢复文件",
    startup = { run = { args = { "." } }, restart = { args = { "." } } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":edit east/same.txt<CR>")
      t.equal(t.path(), t.root .. "/east/same.txt", "退出前正在编辑文件")
    end,
    restart = function(t)
      t.until_true("目录启动 q 自动保存并恢复原文件", function() return t.path() == t.root .. "/east/same.txt" end)
    end },
  { id = "auto-quit", label = "实际 q 退出后自动恢复文件",
    startup = { run = { args = {} }, restart = { args = {} } }, exit = { run = ":q<CR>" },
    run = function(t)
      t.keys(":edit east/same.txt<CR>")
      t.equal(t.path(), t.root .. "/east/same.txt", "退出前正在编辑文件")
    end,
    restart = function(t)
      t.until_true("q 自动保存并恢复原文件", function() return t.path() == t.root .. "/east/same.txt" end)
    end },
  { id = "directory", label = "目录启动与仅恢复源码的会话", run = directory, restart = restored,
    startup = { run = { args = { "." } }, restart = { args = { "." } } }, exit = { run = ":qa<CR>" } },
  { id = "explicit-files", label = "显式文件列表优先于旧会话", run = previous_session, restart = explicit_files,
    phases = { "run", "restart", "verify" }, verify = original_session,
    startup = { run = { args = {} }, restart = { args = { "probe.lua", "same-note.md" } }, verify = { args = {} } },
    exit = { run = ":q<CR>", restart = ":qa<CR>" } },
  { id = "stdin", label = "标准输入优先于旧会话", run = previous_session, restart = stdin,
    phases = { "run", "restart", "verify" }, verify = original_session,
    startup = { run = { args = {} }, restart = { stdin = pipe }, verify = { args = { "." } } },
    exit = { run = ":q<CR>" } },
}
