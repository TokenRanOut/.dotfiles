local M = {}
local text = require("editor.i18n").text

function M.available(action)
  local session = require("editor.integrations.tools_debug").session()
  if not session or session.closed then return false, text("Start a debug session first", "请先启动调试") end
  if action == "step" then
    if session.stopped_thread_id then return true end
    for _, thread in pairs(session.threads or {}) do if thread.stopped then return true end end
    return false, text("Pause a thread before stepping", "请先暂停调试线程，再执行单步操作")
  end
  if action == "pause" then
    if session.config and session.config.noDebug then
      return false, text("Start this program in debug mode to pause", "请以调试模式启动当前程序，再暂停运行")
    end
    if session.initialized == false then return false, text("Wait for the debugger to initialize", "请等待调试器初始化") end
    local threads = session.threads or {}
    if not next(threads) and not session.stopped_thread_id then return true end
    for id, thread in pairs(threads) do
      if id ~= session.stopped_thread_id and not thread.stopped then return true end
    end
    return false, text("Resume a thread before pausing", "请先恢复线程运行，再执行暂停")
  end
  return true
end

function M.start(launch, client)
  local adapter = require("editor.integrations.tools_debug")
  adapter.configurations(launch, client, function(configs, choose)
    if #configs == 0 then
      vim.notify(text("Configure a DAP adapter and launch configuration for ", "请配置 DAP 适配器和启动项：")
        .. launch.filetype, vim.log.levels.WARN)
      return
    end
    local function start(config)
      if config then adapter.start(require("editor.tools.context").configuration(config, launch), launch) end
    end
    if #configs == 1 and not choose then return start(configs[1]) end
    adapter.select(configs, start)
  end)
end

function M.stop()
  if M.available("session") then return require("editor.integrations.tools_debug").stop() end
end

function M.control(request)
  local adapter = require("editor.integrations.tools_debug")
  if request.action == "breakpoint" then return adapter.breakpoint(request.condition) end
  local guard = ({ step_over = "step", step_into = "step", step_out = "step", pause = "pause" })[request.action]
  assert(guard, "Choose a debug control action")
  local allowed, reason = M.available(guard)
  if allowed then return adapter.control(request.action) end
  vim.notify(reason, vim.log.levels.INFO)
end

return M
