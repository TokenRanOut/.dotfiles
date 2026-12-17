local api = vim.api
local name = "Acceptance build"
local diagnostic = "expected an identifier"

local function project_task(t, multiple)
  assert(vim.fn.mkdir(t.root .. "/.vscode", "p") == 1)
  local task = { type = "process", label = name, command = "sh", args = { "check.sh" }, group = "build" }
  local tasks = { task }
  if multiple then tasks[2] = vim.tbl_extend("force", task, { label = "Alternate build" }) end
  assert(vim.fn.writefile({ vim.json.encode({ version = "2.0.0", tasks = tasks }) }, t.root .. "/.vscode/tasks.json") == 0)
  -- 由用例在切换编辑窗口后放行；子进程实际输出文件、行列并以 7 退出。
  assert(vim.fn.writefile({
    ": > .task-running",
    "tries=0",
    'while [ ! -f .task-release ] && [ "$tries" -lt 120 ]; do sleep 0.05; tries=$((tries+1)); done',
    "[ -f .task-release ] || exit 70",
    "printf '%s\\n' 'west/same.txt:37:10: " .. diagnostic .. "' >&2",
    "exit 7",
  }, t.root .. "/check.sh") == 0)
end

local function selection(t)
  project_task(t, true)
  local tools = require("editor.tools")
  local handle = tools.run({ kind = "build" })
  t.picker()
  t.equal(handle.snapshot().status, "PENDING", "等待用户选择构建模板")
  t.keys("<Esc>")
  t.closed()
  t.until_true("取消真实任务选择器后句柄已取消", function() return handle.snapshot().status == "CANCELED" end)
  local empty = tools.run({ tag = "ACCEPTANCE_MISSING" })
  t.until_true("零候选时句柄报告失败原因", function()
    local snapshot = empty.snapshot()
    return snapshot.status == "FAILURE" and snapshot.error
  end)
  t.equal(vim.fn.filereadable(t.root .. "/.task-running"), 0, "取消和空列表均未启动构建")
end

local function messages()
  return api.nvim_exec2("messages", { output = true }).output
end

local function notified(t, before)
  local recent = messages()
  if vim.startswith(recent, before) then recent = recent:sub(#before + 1) end
  for line in vim.gsplit(recent .. "\n" .. table.concat(t.rows(), "\n"), "\n", { plain = true }) do
    local s = line:lower()
    local task = s:find("task", 1, true) or s:find("任务", 1, true) or s:find(name:lower(), 1, true)
    if task and (s:find("fail", 1, true) or s:find("失败", 1, true)) then return true end
  end
end

local function failure(t)
  project_task(t)
  local list = t.open_picker("<Space><Space>")
  t.select_match(list, "Build project", function(row) return row:lower():find("build project", 1, true) end)
  t.keys("<CR>")
  t.closed()
  t.until_true("临时项目的真实构建任务正在运行", function() return vim.fn.filereadable(t.root .. "/.task-running") == 1 end)
  t.equal(#t.layout_windows(), 1, "启动后台任务后仍只有原文档窗口")
  t.keys(":rightbelow vsplit same-note.md<CR>")
  local editing, windows, before = t.snapshot(), t.layout_windows(), messages()
  local entered = {}
  local watch = api.nvim_create_autocmd("WinEnter", { callback = function() entered[#entered + 1] = api.nvim_get_current_win() end })
  assert(vim.fn.writefile({}, t.root .. "/.task-release") == 0)
  local function undisturbed()
    t.equal(t.layout_windows(), windows, "失败任务不能打开结果或任务窗口")
    t.equal(t.snapshot(), editing, "失败通知没有改变正在编辑的文档、焦点或视口")
    t.equal(entered, {}, "任务完成期间焦点没有短暂离开源码窗口")
  end
  t.until_true("收到失败通知，quickfix 保存了输出中的源码位置", function()
    undisturbed()
    for _, item in ipairs(vim.fn.getqflist()) do
      if item.valid == 1 and t.path(item.bufnr) == t.root .. "/west/same.txt" and item.lnum == 37 and item.col == 10
        and item.text:find(diagnostic, 1, true) then return notified(t, before) end
    end
  end)
  t.remains("处理失败后的延迟刷新也不抢焦点", 200, undisturbed)
  api.nvim_del_autocmd(watch)
  t.keys(":copen<CR>")
  t.until_true("用户能主动打开保留的失败位置", function()
    return vim.bo.buftype == "quickfix" and t.find_row(api.nvim_get_current_win(), "same.txt")
  end)
  t.equal(vim.fn.maparg("q", "n"), "", "可编辑列表保留原生 q")
  t.keys("<Space>wh")
  t.until_true("隐藏结果后回到文档", function() return vim.bo.buftype == "" and not t.window("qf") end)
  for _, key in ipairs({ "<Space>wh", "<Space>q+", "<Space>q-" }) do
    t.equal(vim.fn.maparg(key, "n"), "", "正文没有列表专属键 " .. key)
  end
  t.keys("<Space>th")
  t.until_true("聚焦任务列表", function() return vim.bo.filetype == "OverseerList" end)
  local preview = t.window("OverseerOutput")
  t.keys("<C-s>")
  t.until_true("任务原生分屏键打开输出", function() return vim.bo.filetype == "OverseerOutput" end)
  local output = api.nvim_get_current_win()
  t.keys("q")
  t.until_true("隐藏独立输出分屏并保留任务预览", function()
    return not api.nvim_win_is_valid(output) and t.window("OverseerOutput") == preview
  end)
  api.nvim_set_current_win(t.window("OverseerList"))
  t.keys("q")
  t.until_true("任务原生 q 关闭列表", function() return not t.window("OverseerList") end)
end

return {
  { id = "task-selection", label = "任务模板取消与零候选", run = selection },
  { id = "task-failure", label = "失败任务通知、后台结果与编辑焦点", run = failure },
}
