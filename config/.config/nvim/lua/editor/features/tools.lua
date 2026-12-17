local M = {}

M.plugins = {
  {
    "stevearc/overseer.nvim",
    cmd = { "OverseerRun", "OverseerShell", "OverseerOpen", "OverseerClose", "OverseerToggle", "OverseerTaskAction" },
    config = function() require("editor.integrations.tools_tasks").setup() end,
  },
  {
    "nvim-neotest/neotest",
    cmd = "Neotest",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      { "nvim-treesitter/nvim-treesitter", branch = "main" },
      "fredrikaverpil/neotest-golang",
      "nvim-neotest/neotest-python",
      "stevearc/overseer.nvim",
    },
    config = function() require("editor.integrations.tools_tests").setup() end,
  },
  {
    "mfussenegger/nvim-dap",
    commit = "cfa2d58f4537aca6ca83e2de1a0d9f1491121264", lazy = true,
    dependencies = { "leoluz/nvim-dap-go", "mfussenegger/nvim-dap-python" },
    config = function() require("editor.integrations.tools_adapters").setup() end,
  },
  {
    "igorlfs/nvim-dap-view",
    dependencies = { "mfussenegger/nvim-dap", "stevearc/overseer.nvim" },
    lazy = false,
    config = function() require("editor.integrations.tools_debug").setup_view() end,
  },
}

function M.setup()
  local bindings = require("editor.bindings")
  local map = bindings.map
  local tools = require("editor.tools")
  local tasks = require("editor.integrations.tools_tasks")
  local debug = require("editor.integrations.tools_debug")
  local panels = require("editor.integrations.tools_panels")

  map("<leader>tp", "Choose a project task", "选择项目任务", function() tools.run({ kind = "task" }) end,
    { id = "tools.task.choose" })
  map("<leader>tb", "Build project", "构建项目", function() tools.run({ kind = "build" }) end, { id = "tools.build" })
  map("<leader>tr", "Run program", "运行程序", function() tools.run({ kind = "program" }) end, { id = "tools.run" })
  map("<leader>th", "Task history and output", "任务历史与输出", tasks.history, { id = "tools.task.history" })
  map("<leader>tR", "Restart task", "重跑任务", function() tools.run({ restart = true }) end, { id = "tools.task.restart" })
  map("<leader>ts", "Stop task", "停止任务", function() tools.stop() end, { id = "tools.task.stop" })
  map("<leader>tl", "Open quickfix locations", "查看 quickfix 位置", require("editor.integrations.tools_results").open,
    { id = "tools.results.open" })

  map("<leader>tt", "Test at cursor", "测试光标处的用例", function() tools.run({ kind = "test", scope = "cursor" }) end,
    { id = "tools.test.cursor" })
  map("<leader>tT", "Test current file", "测试当前文件", function() tools.run({ kind = "test", scope = "file" }) end,
    { id = "tools.test.file" })
  map("<leader>ta", "Test project", "测试项目", function() tools.run({ kind = "test", scope = "project" }) end,
    { id = "tools.test.project" })
  map("<leader>tL", "Rerun last test", "重跑上次测试", function() tools.run({ kind = "test", last = true }) end,
    { id = "tools.test.last" })
  map("<leader>tS", "Test summary", "测试摘要", tools.test_summary, { id = "tools.test.summary" })
  map("<leader>to", "Test output", "测试输出", tools.test_output, { id = "tools.test.output" })
  bindings.action("Show failed tests", "查看失败测试", tools.show_failed_tests, { id = "tools.test.failed" })
  map("<leader>tn", "Next failed test", "下一个失败用例", function() tools.jump_failed_test("next") end,
    { id = "tools.test.next_failed" })
  map("<leader>tN", "Previous failed test", "上一个失败用例", function() tools.jump_failed_test("previous") end,
    { id = "tools.test.previous_failed" })
  map("<leader>`", "Project terminal", "项目终端", panels.terminal, { id = "tools.terminal" })
  map("<leader>wp", "Toggle last bottom tool", "切换最近使用的底部工具窗口", panels.toggle, { id = "tools.view.last" })

  map("<leader>ds", "Start or continue debugging", "启动或继续调试", function() tools.debug() end, { id = "tools.debug.start" })
  map("<leader>db", "Toggle breakpoint", "切换断点", function() tools.debug({ action = "breakpoint" }) end,
    { id = "tools.debug.breakpoint" })
  map("<leader>dc", "Conditional breakpoint", "设置条件断点", debug.condition, { id = "tools.debug.condition" })
  map("<leader>dT", "Debug test at cursor", "调试光标处的用例", function() tools.debug({ kind = "test", scope = "cursor" }) end,
    { id = "tools.debug.test" })
  bindings.action("Pause debugging", "暂停调试", function() tools.debug({ action = "pause" }) end,
    { id = "tools.debug.pause", when = function() return tools.available("pause") end })
  map("<leader>dr", "Rerun last debug session", "重跑上次调试", function() tools.debug({ last = true }) end,
    { id = "tools.debug.last" })
  map("<leader>du", "Show or hide debugger", "显示或隐藏调试面板", debug.toggle, { id = "tools.debug.view" })
  map("<leader>do", "Debug console (REPL)", "调试控制台（REPL）", function() debug.inspect("repl") end,
    { id = "tools.debug.repl" })

  -- Keep unavailable actions searchable, but only bind their keys during a debug session.
  local function session() return tools.available("session") end
  local function stopped() return tools.available("step") end
  local function session_keys()
    local active = session()
    local function bind(key, id, en, zh, run, when)
      map(active and "<leader>d" .. key or nil, en, zh, run,
        { id = "tools.debug." .. id, mode = "n", when = when or session })
    end
    bind("n", "step_over", "Step over", "单步跳过", function() tools.debug({ action = "step_over" }) end, stopped)
    bind("i", "step_into", "Step into", "单步进入", function() tools.debug({ action = "step_into" }) end, stopped)
    bind("O", "step_out", "Step out", "单步跳出", function() tools.debug({ action = "step_out" }) end, stopped)
    bind("t", "stop", "Stop debugging", "停止调试", function() tools.stop({ kind = "debug" }) end)
    bind("f", "threads", "Call stack", "调用栈", function() debug.inspect("threads") end)
    bind("v", "scopes", "Variables", "变量", function() debug.inspect("scopes") end)
  end
  require("dap").listeners.on_session["editor.keys"] = function(old, new)
    if not old or not new then vim.schedule(session_keys) end
  end
  session_keys()

  panels.setup()
  require("editor.integrations.tools_jvm").setup()
end

return M
