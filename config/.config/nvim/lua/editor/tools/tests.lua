local M = {}
local api = vim.api
local text = require("editor.i18n").text
local adapters = { go = "neotest-golang", python = "neotest-python" }
local output_backends = {}
local cleanup_registered = false
local last_test

local function select_output(tab, backend)
  if not api.nvim_tabpage_is_valid(tab) then return end
  if not cleanup_registered then
    api.nvim_create_autocmd("TabClosed", { callback = function()
      for tracked in pairs(output_backends) do
        if not api.nvim_tabpage_is_valid(tracked) then output_backends[tracked] = nil end
      end
    end })
    cleanup_registered = true
  end
  output_backends[tab] = backend
end

local function start(launch, backend, run)
  select_output(launch.tab, backend)
  return run(function(rerun)
    last_test = { tab = launch.tab, backend = backend, run = rerun }
  end)
end

function M.task(launch)
  return start(launch, "tasks", function(started)
    return require("editor.tools.tasks").start(launch, "TEST", false, function(handle)
      started(handle.restart)
    end)
  end)
end

function M.start(launch, scope, debugging)
  launch = vim.deepcopy(launch)
  local handled, run = require("editor.tools.jvm").route(launch, "test", scope, debugging, function(backend, execute)
    return start(launch, backend, execute)
  end)
  if handled then return run end
  if scope == "project" and not adapters[launch.filetype] then return M.task(launch) end
  if debugging and not require("editor.integrations.tools_adapters").available(launch.filetype, launch.cwd) then return end
  local adapter = require("editor.integrations.tools_tests")
  return start(launch, "neotest", function(started)
    return adapter.start(launch, scope or "cursor", debugging, adapters[launch.filetype], function(args)
      started(function() return adapter.rerun(args) end)
    end)
  end)
end

function M.rerun()
  if not last_test then return vim.notify(text("No test history", "还没有测试记录")) end
  select_output(last_test.tab, last_test.backend)
  return last_test.run()
end

function M.stop(request)
  return require("editor.integrations.tools_tests").stop(request.id, request.adapter)
end

function M.summary()
  return require("editor.views").toggle({ kind = "neotest-summary" })
end

function M.output()
  local backend = output_backends[api.nvim_get_current_tabpage()]
  local views = require("editor.views")
  if backend == "intellij" then return views.show_intellij_build_log() end
  if backend == "tasks" then return views.toggle({ kind = "tasks" }) end
  if backend == "jdtls" then return views.show({ kind = "debug" }, { section = "repl" }) end
  return views.toggle({ kind = "neotest-output-panel" })
end

return M
