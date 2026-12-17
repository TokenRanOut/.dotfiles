local api = vim.api
local text = require("editor.i18n").text
local labels = require("editor.catalog.commands")
local actions = {}

local function add(plugin, name, en, zh, when, run)
  local command = not run and name or nil
  local label = labels[name]
  local item = {
    id = command and ("ex:" .. command) or name, en = en or label[1], zh = zh or label[2],
    keywords = plugin .. " " .. name, command = command, run = run, when = when,
    shortcut = command and (":" .. command) or nil,
  }
  actions[plugin] = actions[plugin] or {}
  table.insert(actions[plugin], item)
  return item
end

local function prompt(plugin, line, en, zh, when)
  local item = add(plugin, "ex:" .. line, en, zh, when, function()
    if vim.fn.exists(":" .. line:match("^%w+")) ~= 2 then require("lazy").load({ plugins = { plugin } }) end
    api.nvim_feedkeys(":" .. vim.keycode("<C-u>") .. line .. " ", "ni", false)
  end)
  item.shortcut = ":" .. line .. " …"
end

local function file(ctx)
  local path = api.nvim_buf_get_name(ctx.buf)
  if vim.bo[ctx.buf].buftype == "" and path ~= "" and not path:find("://", 1, true)
    and vim.fn.isdirectory(path) == 0 then return true end
  return false, text("Select a named file in an editor window.", "请先在文档窗口中选择有文件名的文件。")
end

local function git_buffer(ctx)
  if vim.bo[ctx.buf].buftype == "" and vim.b[ctx.buf].gitsigns_status_dict then return true end
  return false, text("Select a buffer attached to Gitsigns.", "请先选择 Gitsigns 已关联的 Git 文件。")
end

local function repository(ctx)
  if (file(ctx) and vim.fs.root(ctx.buf, ".git")) or vim.fs.root(vim.fn.getcwd(ctx.win), ".git") then return true end
  return false, text("Open a file or directory in a Git worktree.", "请先打开 Git 工作树中的文件或目录。")
end

local function hunk(action)
  return function(ctx)
    local ok, reason = git_buffer(ctx)
    if not ok then return false, reason end
    local gs = package.loaded.gitsigns
    local available = gs and api.nvim_win_call(ctx.win, gs.get_actions)
    if available and available[action] then return true end
    return false, text("Place the cursor on a matching Git hunk.", "请将光标置于相应的 Git 变更块中。")
  end
end

for _, row in ipairs({
  { "stage_hunk", nil, nil, git_buffer }, { "stage_buffer", nil, nil, git_buffer },
  { "preview_hunk_inline", nil, nil, git_buffer }, { "blame_line", nil, nil, git_buffer },
  { "reset_hunk", "Git: discard hunk in buffer", "Git：丢弃缓冲区中的变更块", hunk("reset_hunk") },
  { "reset_buffer", "Git: reset all buffer hunks", "Git：还原缓冲区中的所有变更块", function(ctx)
    local ok, reason = git_buffer(ctx)
    if not ok then return false, reason end
    local gs = package.loaded.gitsigns
    if gs and #(gs.get_hunks(ctx.buf) or {}) > 0 then return true end
    return false, text("There are no hunks to reset in this buffer.", "当前缓冲区没有可还原的变更块。")
  end },
  { "reset_buffer_index", "Git: unstage entire file", "Git：撤暂存整个文件", git_buffer },
  { "preview_hunk", "Git: preview hunk in floating window", "Git：在浮窗中预览变更块", hunk("preview_hunk") },
  { "blame", "Git: show line authors for the file", "Git：查看整个文件的逐行归属", git_buffer },
  { "diffthis", "Git: compare buffer with its diff base", "Git：比较缓冲区与差异基准（默认暂存区）", git_buffer },
  { "setqflist", "Git: list buffer hunks in quickfix", "Git：在 quickfix 中列出当前文件的变更块", git_buffer },
  { "setloclist", "Git: list buffer hunks in the location list", "Git：在本窗位置列表中列出变更块", git_buffer },
  { "select_hunk", "Git: select hunk under cursor", "Git：选中光标处的变更块", hunk("select_hunk") },
  { "undo_stage_hunk", "Git: undo last hunk staging (legacy)", "Git：撤销上次变更块暂存（旧命令）", git_buffer },
  { "reset_base", "Git: reset diff base to the index", "Git：将差异基准恢复为暂存区", git_buffer },
  { "refresh", "Git: refresh change signs", "Git：刷新变更标记" },
  { "attach", "Git: attach signs to current file", "Git：为当前文件启用变更标记", function(ctx)
    local ok, reason = file(ctx)
    if not ok then return false, reason end
    if vim.b[ctx.buf].gitsigns_status_dict then return false, text("Gitsigns is already attached.", "Gitsigns 已关联当前文件。") end
    if vim.fs.root(ctx.buf, ".git") then return true end
    return false, text("This file is outside a Git worktree.", "当前文件不在 Git 工作树中。")
  end },
  { "detach", "Git: detach signs from current file", "Git：停用当前文件的变更标记", git_buffer },
  { "detach_all", "Git: detach signs from all buffers", "Git：停用所有缓冲区的变更标记" },
  { "toggle_current_line_blame", "Git: toggle inline blame", "Git：切换行内归属信息" },
  { "toggle_word_diff", "Git: toggle word diff highlighting", "Git：切换词级差异高亮" },
  { "toggle_signs", "Git: toggle change signs", "Git：显示或隐藏变更标记" },
  { "toggle_numhl", "Git: toggle changed-line number highlighting", "Git：切换变更行的行号高亮" },
  { "toggle_linehl", "Git: toggle whole-line change highlighting", "Git：切换变更整行高亮" },
  { "toggle_deleted", "Git: toggle deleted-line text (legacy)", "Git：切换已删除行的显示（旧命令）" },
}) do
  add("gitsigns.nvim", "Gitsigns " .. row[1], row[2], row[3], row[4])
end

prompt("gitsigns.nvim", "Gitsigns change_base", "Git: choose diff base…", "Git：选择差异基准版本…", git_buffer)
prompt("gitsigns.nvim", "Gitsigns show", "Git: show commit or file revision…", "Git：查看提交或指定版本的文件…", repository)
prompt("gitsigns.nvim", "Gitsigns diff", "Git: compare revisions or paths…", "Git：对比指定版本或路径…", repository)
for _, row in ipairs({
  { "first", "first", "第一个" }, { "last", "last", "最后一个" }, { "next", "next", "下一个" }, { "prev", "previous", "上一个" },
}) do
  local item = add("gitsigns.nvim", "Gitsigns nav_hunk " .. row[1], "Git: go to " .. row[2] .. " unstaged hunk",
    "Git：转到" .. row[3] .. "未暂存变更块", git_buffer)
  if row[1] == "next" or row[1] == "prev" then item.keywords = item.keywords .. " Gitsigns " .. row[1] .. "_hunk" end
end

prompt("codediff.nvim", "CodeDiff file", "CodeDiff: compare files or revisions…", "CodeDiff：比较文件或版本…")
prompt("codediff.nvim", "CodeDiff dir", "CodeDiff: compare two directories…", "CodeDiff：比较两个目录…")
prompt("codediff.nvim", "CodeDiff pr", "CodeDiff: review a pull request…", "CodeDiff：审阅拉取请求…", repository)
prompt("codediff.nvim", "CodeDiff pr clean", "CodeDiff: clear cached pull request refs…", "CodeDiff：清理拉取请求的缓存引用…", repository)
prompt("codediff.nvim", "CodeDiff merge", "CodeDiff: resolve conflicts in a file…", "CodeDiff：解决文件中的合并冲突…", repository)
add("codediff.nvim", "CodeDiff install", "Install or update the CodeDiff library", "安装或更新 CodeDiff 本机库")
add("codediff.nvim", "CodeDiff history", nil, nil, repository)
add("codediff.nvim", "CodeDiff --staged", nil, nil, repository)
add("codediff.nvim", "CodeDiff history --reverse", "CodeDiff: browse history oldest first", "CodeDiff：从最早的提交开始浏览历史", repository)

local function quickfix(ctx)
  if vim.bo[ctx.buf].filetype == "qf" then return true end
  return false, text("Select the quickfix or location list window.", "请先选择 quickfix 或位置列表窗口。")
end

add("quicker.nvim", "quicker.refresh", "Quickfix: refresh result lines from buffers", "Quickfix：从源缓冲区刷新结果行",
  function(ctx)
    local ok, reason = quickfix(ctx)
    if not ok then return false, reason end
    if not vim.bo[ctx.buf].modified then return true end
    return false, text("Apply or undo your edits first.", "请先应用改动或撤销编辑。")
  end, function(ctx)
    local owner = vim.fn.getloclist(ctx.win, { filewinid = 0 }).filewinid
    require("quicker").refresh(owner ~= 0 and owner or nil)
  end)
add("quicker.nvim", "quicker.apply", "Quickfix: apply edits to source buffers", "Quickfix：将列表中的编辑应用到源缓冲区",
  function(ctx)
    local ok, reason = quickfix(ctx)
    if not ok then return false, reason end
    if vim.bo[ctx.buf].modified then return true end
    return false, text("Edit a result line first.", "请先编辑结果行。")
  end, function() vim.cmd.write() end)

add("trouble.nvim", "Trouble diagnostics open filter.buf=0", "Trouble: show problems in current buffer", "Trouble：查看当前缓冲区的诊断问题", file)
local qflist = add("trouble.nvim", "Trouble qflist open", "Trouble: show quickfix results", "Trouble：查看 quickfix 结果", function()
  if vim.fn.getqflist({ size = 0 }).size > 0 then return true end
  return false, text("The quickfix list is empty.", "quickfix 列表为空。")
end)
qflist.keywords = qflist.keywords .. " Trouble quickfix open"
add("trouble.nvim", "Trouble loclist open", "Trouble: show window's location list", "Trouble：查看本窗的位置列表", function(ctx)
  if vim.fn.getloclist(ctx.win, { size = 0 }).size > 0 then return true end
  return false, text("This window has no locations.", "此窗口的位置列表为空。")
end)
add("trouble.nvim", "Trouble diagnostics open", "Trouble: open workspace diagnostics", "Trouble：打开工作区诊断列表")
add("trouble.nvim", "Trouble diagnostics toggle", "Show problems", "查看诊断问题")
add("trouble.nvim", "Trouble diagnostics focus", "Focus diagnostics window", "切换到诊断窗口", function()
  local trouble = package.loaded.trouble
  if trouble and trouble.is_open("diagnostics") then return true end
  return false, text("Open the diagnostics window first.", "请先打开诊断窗口。")
end)
for _, row in ipairs({
  { "symbols", "symbol outline", "符号大纲", "textDocument/documentSymbol" },
  { "lsp_document_symbols", "document symbols", "文件符号", "textDocument/documentSymbol" },
  { "lsp_declarations", "declarations", "声明", "textDocument/declaration" },
  { "lsp_definitions", "definitions", "定义", "textDocument/definition" },
  { "lsp_type_definitions", "type definitions", "类型定义", "textDocument/typeDefinition" },
  { "lsp_implementations", "implementations", "实现", "textDocument/implementation" },
  { "lsp_references", "references", "引用", "textDocument/references" },
  { "lsp_incoming_calls", "incoming calls", "调用方", "textDocument/prepareCallHierarchy" },
  { "lsp_outgoing_calls", "outgoing calls", "被调用方", "textDocument/prepareCallHierarchy" },
}) do
  add("trouble.nvim", "Trouble " .. row[1] .. " open", "Trouble: show " .. row[2], "Trouble：查看" .. row[3], function(ctx)
    if #vim.lsp.get_clients({ bufnr = ctx.buf, method = row[4] }) > 0 then return true end
    return false, text("No language server supports this action for this file.", "当前文件没有支持此操作的语言服务。")
  end)
end
add("trouble.nvim", "Trouble lsp open", "Trouble: show related LSP locations", "Trouble：查看语言服务返回的相关位置", function(ctx)
  if #vim.lsp.get_clients({ bufnr = ctx.buf }) > 0 then return true end
  return false, text("No language server attached to this buffer.", "当前缓冲区未连接语言服务。")
end)
prompt("trouble.nvim", "Trouble lsp_command open", "Trouble: show locations from a server command…",
  "Trouble：查看语言服务命令返回的位置…", function(ctx)
    if #vim.lsp.get_clients({ bufnr = ctx.buf, method = "workspace/executeCommand" }) > 0 then return true end
    return false, text("No attached server offers workspace commands.", "当前文件的语言服务未提供工作区命令。")
  end)
local function snacks_results()
  local source = package.loaded["trouble.sources.snacks"]
  if source and #source.items > 0 then return true end
  return false, text("Send Snacks picker results to Trouble first.", "请先将 Snacks 选择器的结果发送到 Trouble。")
end
add("trouble.nvim", "Trouble snacks open", "Trouble: reopen grouped Snacks results", "Trouble：重新打开按文件分组的 Snacks 结果", snacks_results)
add("trouble.nvim", "Trouble snacks_files open", "Trouble: reopen Snacks file list", "Trouble：重新打开 Snacks 文件列表", snacks_results)

local function test_counts(ctx, field, buffer)
  local nt = package.loaded.neotest
  if not nt then return end
  for _, adapter in ipairs(nt.state.adapter_ids()) do
    local counts = nt.state.status_counts(adapter, buffer and { buffer = ctx.buf } or nil)
    if counts and field(counts) then return true end
  end
end

local function test_file(ctx)
  local ok, reason = file(ctx)
  if not ok then return false, reason end
  if test_counts(ctx, function(s) return s.total > 0 end, true) then return true end
  return false, text("No tests have been discovered in this file by neotest.", "neotest 尚未在当前文件中发现测试。")
end

local function test_source(ctx)
  local ok, reason = file(ctx)
  if not ok then return false, reason end
  -- These are the two configured neotest adapters. Let the chosen adapter discover the test.
  local ft = vim.bo[ctx.buf].filetype
  if ft ~= "go" and ft ~= "python" then
    return false, text("Open a Go or Python test file.", "请先打开 Go 或 Python 测试文件。")
  end
  if package.loaded.neotest then return test_file(ctx) end
  return true
end

local function file_results(ctx)
  local ok, reason = file(ctx)
  if not ok then return false, reason end
  if test_counts(ctx, function(s) return s.passed + s.failed + s.skipped > 0 end, true) then return true end
  return false, text("Run a test in this file first.", "请先运行当前文件中的测试。")
end

local function last_test()
  local nt = package.loaded.neotest
  if nt and nt.run.get_last_run() then return true end
  return false, text("No previous neotest run.", "还没有 neotest 测试运行记录。")
end

local function last_case()
  local ok, reason = last_test()
  if not ok then return false, reason end
  local nt = package.loaded.neotest
  local position, opts = nt.run.get_last_run()
  for _, adapter in ipairs(opts and opts.adapter and { opts.adapter } or nt.state.adapter_ids()) do
    local tree = nt.state.positions(adapter)
    local node = tree and tree:get_key(position)
    if node and node:data().type == "test" then return true end
  end
  return false, text("For a file or suite run, open Test output.", "文件或测试套件的运行输出请在“测试输出”面板中查看。")
end

local function running_test(ctx)
  if test_counts(ctx, function(s) return s.running > 0 end) then return true end
  return false, text("No neotest test is running.", "没有正在运行的 neotest 测试。")
end

local function visible_panel(ft, en, zh)
  return function(ctx)
    for _, win in ipairs(api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(ctx.win))) do
      if vim.bo[api.nvim_win_get_buf(win)].filetype == ft then return true end
    end
    return false, text(en, zh)
  end
end

local summary_open = visible_panel("neotest-summary", "Open the test summary first.", "请先打开测试摘要。")
local output_open = visible_panel("neotest-output-panel", "Open the test output panel first.", "请先打开测试输出面板。")
local function marked_tests()
  local nt = package.loaded.neotest
  if nt then
    for _, marked in pairs(nt.summary.marked()) do
      if next(marked) then return true end
    end
  end
  return false, text("Mark a test in the summary first.", "请先在测试摘要中标记用例。")
end

local function test_action(plugin, command, en, zh, when, scope, debugging)
  local item = add(plugin, command, en, zh, when)
  item.run = function(ctx)
    local tools = require("editor.tools")
    local request = { kind = "test", scope = scope, buf = ctx.buf, win = ctx.win }
    if debugging then return tools.debug(request) end
    return tools.run(request)
  end
end

test_action("neotest", "Neotest run", "Neotest: run test at cursor", "Neotest：运行光标处的测试", test_source, "cursor")
test_action("neotest", "Neotest run file", "Neotest: run tests in current file", "Neotest：运行当前文件的测试", test_source, "file")
add("neotest", "Neotest run last", "Rerun last test", "重跑上次测试").run = function()
  return require("editor.tools").run({ kind = "test", last = true })
end
add("neotest", "Neotest jump next", "Go to next test", "转到下一个测试用例", test_source)
add("neotest", "Neotest jump prev", "Go to previous test", "转到上一个测试用例", test_source)
add("neotest", "Neotest output enter=true", "Show test output at cursor", "查看光标处的测试输出", file_results)
add("neotest", "Neotest output-panel open", "Open test output panel", "打开测试输出面板")
add("neotest", "Neotest output-panel close", "Close test output panel", "关闭测试输出面板", output_open)
add("neotest", "Neotest output-panel toggle", "Toggle test output panel", "显示或隐藏测试输出面板")
add("neotest", "Neotest output-panel clear", "Clear test output panel", "清空测试输出面板", output_open)
add("neotest", "Neotest summary open", "Open test summary", "打开测试摘要")
add("neotest", "Neotest summary close", "Close test summary", "关闭测试摘要", summary_open)
add("neotest", "Neotest summary toggle", "Toggle test summary", "显示或隐藏测试摘要")
add("neotest", "Neotest summary mark clear", "Clear marked tests", "清除测试标记", marked_tests)
add("neotest", "Neotest summary mark run", "Run marked tests", "运行已标记的测试", marked_tests)
add("neotest", "neotest.output.last", "Show last test output (individual case)", "查看上次测试输出（单个用例）", last_case,
  function() require("neotest").output.open({ last_run = true, enter = true }) end)
add("neotest", "Neotest attach interactive=true", "Attach to a running test…", "连接到正在运行的测试…", running_test)
add("neotest", "Neotest stop interactive=true", "Stop a running test…", "停止正在运行的测试…", running_test)
add("neotest", "neotest.watch.file", "Toggle watching tests in current file", "切换对当前文件测试的监视", test_file,
  function(ctx) require("neotest").watch.toggle(api.nvim_buf_get_name(ctx.buf)) end)
add("neotest", "neotest.jump.last", "Jump to last test run", "跳到上次运行的测试", last_test,
  function() require("neotest").jump.last() end)

local function session()
  local dap = package.loaded.dap
  if dap and dap.session() then return true end
  return false, text("Start a debug session first.", "请先启动调试。")
end

local function paused()
  local dap = package.loaded.dap
  local s = dap and dap.session()
  if s and s.stopped_thread_id then return true end
  return false, text("Pause at a breakpoint or stop a thread first.", "请先在断点处暂停，或暂停调试线程。")
end

add("nvim-dap", "dap.restart", "Restart active debug session", "重新启动当前调试会话", session, function() require("dap").restart() end)
add("nvim-dap", "dap.run_to_cursor", "Run to cursor", "运行到光标处", function(ctx)
  local ok, reason = file(ctx)
  if not ok then return false, reason end
  return paused()
end, function() require("dap").run_to_cursor() end)
for _, row in ipairs({
  { "up", "Move up the call stack", "移到上一层调用栈帧", paused },
  { "down", "Move down the call stack", "移到下一层调用栈帧", paused },
  { "focus_frame", "Focus current stack frame", "转到当前调用栈帧", session },
  { "list_breakpoints", "List breakpoints in quickfix", "在 quickfix 中列出断点" },
}) do
  add("nvim-dap", "dap." .. row[1], row[2], row[3], row[4], function() require("dap")[row[1]]() end)
end
add("nvim-dap", "DapDisconnect", nil, nil, session)
add("nvim-dap", "DapEval", nil, nil, paused)
add("nvim-dap", "dap.exception_breakpoints", "Choose exception breakpoints…", "选择触发断点的异常类型…", function()
  local ok, reason = session()
  if not ok then return false, reason end
  if #(package.loaded.dap.session().capabilities.exceptionBreakpointFilters or {}) > 0 then return true end
  return false, text("The adapter did not offer exception filters.", "调试适配器未提供异常筛选项。")
end, function() require("dap").set_exception_breakpoints() end)
add("nvim-dap", "DapRestartFrame", nil, nil, function()
  local ok, reason = paused()
  if not ok then return false, reason end
  if package.loaded.dap.session().capabilities.supportsRestartFrame then return true end
  return false, text("This debug adapter cannot restart a frame.", "当前调试适配器不支持重新执行栈帧。")
end)
for _, row in ipairs({
  { "watches", "Show watch expressions", "查看监视表达式" },
  { "breakpoints", "Show breakpoints", "查看断点列表" },
  { "console", "Show debuggee terminal", "查看被调试程序的终端" },
}) do
  add("nvim-dap-view", "dap-view." .. row[1], row[2], row[3], row[1] == "console" and session or nil,
    function() require("editor.integrations.tools_debug").inspect(row[1]) end)
end

add("overseer.nvim", "OverseerTaskAction", nil, nil, function()
  local overseer = package.loaded.overseer
  if overseer and #overseer.list_tasks({ include_ephemeral = true }) > 0 then return true end
  return false, text("Create a task first.", "请先创建任务。")
end)

local function cwd_session()
  local autosession = package.loaded["auto-session"]
  if autosession and autosession.session_exists_for_cwd() then return true end
  return false, text("No saved session for this working directory.", "当前工作目录没有已保存的会话。")
end
add("auto-session", "AutoSession save", nil, nil, function()
  if require("editor.workspace.buffers").session_ready() then return true end
  return false, text("Save edits and drafts, then open a document.", "请先保存修改和草稿，并打开文档。")
end).run = function() return require("editor.workspace").save() end
add("auto-session", "AutoSession search").run = function() return require("editor.workspace").recent() end
for _, row in ipairs({
  { "restore", "Restore session for current directory", "恢复当前目录的会话", function()
    local buffers = require("editor.workspace.buffers")
    for _, buf in ipairs(api.nvim_list_bufs()) do
      if buffers.preserve(buf) then
        return false, text("Save edits and drafts and finish running terminals before restoring the session.",
          "请先保存修改和草稿，并结束正在运行的终端，再恢复会话。")
      end
    end
    return cwd_session()
  end },
  { "delete", "Delete session for current directory", "删除当前目录的会话", cwd_session },
  { "deletePicker", "Choose a saved session to delete", "选择要删除的已保存会话" },
  { "toggle", "Toggle automatic session saving", "切换会话自动保存" },
  { "enable", "Enable automatic session saving", "启用会话自动保存" },
  { "disable", "Disable automatic session saving", "停用会话自动保存" },
  { "purgeOrphaned", "Remove sessions for missing directories", "清理目录已不存在的会话" },
}) do add("auto-session", "AutoSession " .. row[1], row[2], row[3], row[4]) end

local function bookmarks(scope)
  return function(ctx)
    local path = api.nvim_buf_get_name(ctx.buf)
    local line = api.nvim_win_get_cursor(ctx.win)[1]
    local marks = package.loaded.haunt and require("haunt.api").get_bookmarks() or {}
    for _, mark in ipairs(marks) do
      if scope == "project" or mark.file == path and (scope == "file" or mark.line == line and mark.note) then return true end
    end
    if scope == "project" then return false, text("No bookmarks in this project.", "当前项目没有书签。") end
    if scope == "file" then return false, text("No bookmarks in this file.", "当前文件没有书签。") end
    return false, text("Select a line with a bookmark annotation.", "请先选择有书签备注的行。")
  end
end
for _, row in ipairs({
  { "HauntNext", "file" }, { "HauntPrev", "file" }, { "HauntQf", "file" }, { "HauntClear", "file" },
  { "HauntQfAll", "project" }, { "HauntClearAll", "project" }, { "HauntToggle", "line" },
}) do add("haunt.nvim", row[1], nil, nil, bookmarks(row[2])) end
add("haunt.nvim", "haunt.toggle_all_lines", "Show or hide all bookmark annotations", "显示或隐藏所有书签备注",
  bookmarks("project"), function() require("haunt.api").toggle_all_lines() end)

local function document_tab(ctx)
  local bar = package.loaded["vv-bufferline"]
  if bar and not vim.t[api.nvim_win_get_tabpage(ctx.win)].vv_bufferline_ignore and bar.has(ctx.win, ctx.buf) then return true end
  return false, text("Select a document tab in an editor window.", "请先在文档窗口中选择文档标签。")
end
for _, name in ipairs({ "First", "Last", "CloseLeft", "CloseRight", "CloseOthers", "CloseAll", "CloseCurrentForce" }) do
  add("vv-bufferline.nvim", "VVBufferline" .. name, nil, nil, document_tab)
end

for _, row in ipairs({
  { "install", "Install missing plugins", "安装缺失的插件" }, { "check", "Check plugins for updates", "检查插件更新" },
  { "update", "Update plugins and lockfile", "更新插件和锁文件" }, { "sync", "Install, clean and update plugins", "安装、清理并更新插件" },
  { "clean", "Clean unused plugins", "清理不再使用的插件" }, { "restore", "Restore locked plugin versions", "恢复锁文件中的插件版本" },
  { "log", "Show plugin update history", "查看插件更新历史" }, { "profile", "Profile plugin startup", "查看插件启动耗时" },
  { "clear", "Clear completed plugin tasks", "清除已完成的插件任务" },
  { "debug", "Show plugin manager debug information", "查看插件管理器调试信息" },
  { "health", "Check plugin manager health", "检查插件管理器状态" }, { "help", "Show plugin manager help", "查看插件管理器帮助" },
  { "home", "Show plugin list", "查看插件列表", "Lazy show" },
  { "pkg", "Refresh plugin package specifications", "刷新插件的包声明" },
}) do
  local item = add("lazy.nvim", "Lazy " .. row[1], row[2], row[3])
  if row[4] then item.keywords = item.keywords .. " " .. row[4] end
end
prompt("lazy.nvim", "Lazy load", "Load a plugin by name…", "按名称加载插件…")
prompt("lazy.nvim", "Lazy build", "Build a plugin by name…", "按名称构建插件…")
prompt("lazy.nvim", "Lazy reload", "Reload a plugin by name…", "按名称重新加载插件…")

local function intellij(ctx)
  local client = require("editor.analysis").current(ctx.buf)
  if client and client.name == "intellij-server" then return true end
  return false, text("Open a file served by the IntelliJ language server.", "请先打开已连接 IntelliJ 语言服务的文件。")
end
add("intellij-server.nvim", "IntellijServerBuild workspace", "IntelliJ: build the entire workspace", "IntelliJ：构建整个工作区", intellij)
add("intellij-server.nvim", "IntellijServerBuild", "IntelliJ: build current module", "IntelliJ：构建当前模块", intellij)
for _, row in ipairs({
  { "cursor", "test at cursor", "测试光标处的用例" }, { "file", "test current file", "测试当前文件" },
  { "module", "test current module", "测试当前模块" },
  { "cursor", "debug test at cursor", "调试光标处的用例", true },
  { "file", "debug tests in current file", "调试当前文件的测试", true },
  { "module", "debug module tests", "调试当前模块的测试", true },
}) do
  local command = (row[4] and "IntellijServerTest! " or "IntellijServerTest ") .. row[1]
  test_action("intellij-server.nvim", command, "IntelliJ: " .. row[2], "IntelliJ：" .. row[3], intellij,
    row[1] == "module" and "project" or row[1], row[4])
end
for _, row in ipairs({
  { "status", "show license status", "查看授权状态" }, { "login", "sign in to JetBrains Account", "登录 JetBrains 账户" },
  { "logout", "sign out of JetBrains Account", "退出 JetBrains 账户" }, { "subscription", "activate a subscription", "激活订阅" },
  { "trial", "start a trial", "开始试用" }, { "code", "enter activation code", "输入激活码" },
  { "server", "use a license server", "使用许可证服务器" }, { "authorize", "finish license server sign-in", "完成许可证服务器登录" },
}) do add("intellij-server.nvim", "IntellijServerLicense " .. row[1], "IntelliJ: " .. row[2], "IntelliJ：" .. row[3]) end
add("intellij-server.nvim", "IntellijServerStart", nil, nil, function(ctx)
  local ft = vim.bo[ctx.buf].filetype
  if file(ctx) and (ft == "java" or ft == "kotlin") then
    if require("editor.analysis").selection(ctx.buf).name == "intellij-server" then return true end
  end
  return false, text("Open a Java or Kotlin file with the IntelliJ backend enabled.", "请启用 IntelliJ 后端，并打开 Java 或 Kotlin 文件。")
end)
add("intellij-server.nvim", "IntellijServerUpdate", nil, nil)
prompt("intellij-server.nvim", "IntellijServerAttach", "IntelliJ: attach to a JVM port…", "IntelliJ：按端口连接到 JVM…", intellij)
add("intellij-server.nvim", "IntellijServerClean", nil, nil, intellij)
add("intellij-server.nvim", "IntellijServerRestart", nil, nil, intellij)
add("intellij-server.nvim", "IntellijServerStop", nil, nil, function()
  if #vim.lsp.get_clients({ name = "intellij-server" }) > 0 then return true end
  return false, text("No active IntelliJ language server.", "当前没有活动的 IntelliJ 语言服务。")
end)
add("intellij-server.nvim", "IntellijServerBuildLog", nil, nil)
add("intellij-server.nvim", "IntellijServerLogs", nil, nil)
add("intellij-server.nvim", "IntellijServerNewFile", nil, nil, intellij)
add("intellij-server.nvim", "IntellijServerFormat", nil, nil, intellij)
add("intellij-server.nvim", "IntellijServerLibraries", nil, nil, function(ctx)
  if not package.loaded.oil and #api.nvim_get_runtime_file("lua/oil/init.lua", false) == 0 then
    return false, text("This command requires oil.nvim. IntelliJ libraries are also available in the file explorer.",
      "此命令需要 oil.nvim。连接 IntelliJ 后，也可在文件树中浏览外部依赖库。")
  end
  return intellij(ctx)
end)
local function outline_symbols(ctx)
  local aerial = package.loaded.aerial
  if aerial and aerial.num_symbols(ctx.buf) > 0 then return true end
  return false, text("Open an outline with document symbols first.", "请先打开包含文档符号的大纲。")
end
local outline_open = visible_panel("aerial", "Open the document outline first.", "请先打开文件大纲。")
local outline_nav = visible_panel("aerial-nav", "Open outline navigation first.", "请先打开大纲导航窗口。")
for _, row in ipairs({
  { "AerialClose", outline_open }, { "AerialCloseAll", outline_open }, { "AerialOpenAll", file },
  { "AerialNext", outline_symbols }, { "AerialPrev", outline_symbols }, { "AerialNavOpen", file },
  { "AerialNavClose", outline_nav },
}) do add("aerial.nvim", row[1], nil, nil, row[2]) end
add("aerial.nvim", "AerialNavToggle", nil, nil, function(ctx)
  if outline_nav(ctx) then return true end
  return file(ctx)
end)
add("aerial.nvim", "AerialGo", nil, nil, outline_symbols)
add("blink.cmp", "BlinkCmp status", "Show completion sources for this buffer", "查看当前缓冲区的补全来源")
add("blink.cmp", "BlinkCmp build", "Build native completion matcher", "构建补全引擎的本机模糊匹配库")
add("blink.cmp", "BlinkCmp build-log", "Show completion matcher build log", "查看补全匹配库的构建日志")
add("nvim-treesitter", "treesitter.update_current", "Update syntax parser for current file", "更新当前文件所用的语法解析器",
  function(ctx)
    local lang = vim.treesitter.language.get_lang(vim.bo[ctx.buf].filetype)
    if lang and vim.list_contains(require("nvim-treesitter").get_installed("parsers"), lang) then return true end
    return false, text("No parser managed by nvim-treesitter for this filetype.",
      "nvim-treesitter 没有为当前文件类型安装解析器。")
  end, function(ctx)
    vim.cmd.TSUpdate({ args = { vim.treesitter.language.get_lang(vim.bo[ctx.buf].filetype) } })
  end)

return actions
