local M = {}
local text = require("editor.i18n").text

local function warn(message)
  vim.notify(message, vim.log.levels.WARN)
end

function M.route(launch, action, scope, debugging, start_test)
  local ft = launch.filetype
  if ft ~= "java" and ft ~= "kotlin" then return false end
  local analysis = require("editor.analysis")
  local selection = analysis.selection(launch.buf)
  local client, pending = analysis.current(launch.buf)
  launch.analysis = selection
  local adapter = require("editor.integrations.tools_jvm")
  local function test(backend, run)
    return true, start_test(backend, function(started)
      local result = run()
      if result then started(run) end
      return result
    end)
  end

  if pending and not client then
    warn(pending .. text(" is initializing. Retry after it attaches; Space tp opens project tasks.",
      " 正在初始化。请稍后重试；Space tp 可打开项目任务。"))
  elseif client and client.name == "intellij-server" then
    local function run() return adapter.intellij(launch, action, scope, debugging) end
    if action == "test" then return test("intellij", run) end
    return true, run()
  elseif action == "run" and debugging then
    require("editor.tools.debug").start(launch, client)
  elseif action == "run" then
    return true, require("editor.tools.tasks").start(launch, "RUN", true)
  elseif scope == "project" then
    return true, start_test("tasks", function(started)
      return require("editor.tools.tasks").start(launch, "TEST", true, function(handle) started(handle.restart) end)
    end)
  elseif client and ft == "java" then
    return test("jdtls", function() return adapter.java_test(launch, client, scope, debugging) end)
  elseif not client then
    warn(text("Attach a JVM language server, or use Space ta for project tests and Space ds for debugging.",
      "请先附着 JVM 语言服务，或用 Space ta 运行项目测试、Space ds 启动调试。"))
  else
    warn(text("Use Space ta for Kotlin project tests or Space ds for debugging.",
      "请用 Space ta 运行 Kotlin 项目测试，或用 Space ds 启动调试。"))
  end
  return true
end

return M
