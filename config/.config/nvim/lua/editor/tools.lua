local M = {}
local context = require("editor.tools.context")

function M.run(request)
  request = request or {}
  if request.restart then return require("editor.tools.tasks").action("restart", request.id) end
  if request.last then return require("editor.tools.tests").rerun() end
  local launch = context.current(request.buf, request.win)
  if request.kind == "test" then return require("editor.tools.tests").start(launch, request.scope, false) end
  if request.kind == "program" then
    local handled, run = require("editor.tools.jvm").route(launch, "run", request.scope, false)
    if handled then return run end
  end
  local tag = request.tag or ({ build = "BUILD", program = "RUN" })[request.kind]
  if tag == "TEST" then return require("editor.tools.tests").task(launch) end
  return require("editor.tools.tasks").start(launch, tag)
end

function M.available(action)
  return require("editor.tools.debug").available(action)
end

function M.debug(request)
  request = request or {}
  if request.action then return require("editor.tools.debug").control(request) end
  local adapter = require("editor.integrations.tools_debug")
  if request.last then return adapter.rerun() end
  if request.kind ~= "test" and M.available("session") then return adapter.resume() end
  local launch = context.current(request.buf, request.win)
  if request.kind == "test" then return require("editor.tools.tests").start(launch, request.scope, true) end
  local handled, run = require("editor.tools.jvm").route(launch, "run", request.scope, true)
  if handled then return run end
  return require("editor.tools.debug").start(launch)
end

function M.stop(request)
  local tasks = require("editor.tools.tasks")
  if tasks.is_handle(request) then return tasks.action("stop", request) end
  request = request or {}
  if request.kind == "debug" then return require("editor.tools.debug").stop() end
  if request.kind == "test" then return require("editor.tools.tests").stop(request) end
  return tasks.action("stop", request.id)
end

function M.test_summary()
  return require("editor.tools.tests").summary()
end

function M.test_output()
  return require("editor.tools.tests").output()
end

function M.show_failed_tests()
  return require("editor.tools.test_results").show()
end

function M.jump_failed_test(direction)
  return require("editor.tools.test_results").jump(direction)
end

return M
