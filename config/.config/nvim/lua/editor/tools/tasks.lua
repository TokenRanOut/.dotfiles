local M = {}
local text = require("editor.i18n").text
local runs = {}
local handles = setmetatable({}, { __mode = "k" })

local function operate(run, action)
  local task = run.task
  if not task or task.status == "DISPOSED" or action == "stop" and task.status ~= "RUNNING" then return false end
  require("editor.integrations.tools_tasks").action(task, action)
  run.status = task.status
  return true
end

local function new_run(launch)
  local run = { kind = "task", context = vim.deepcopy(launch), status = "PENDING" }
  local handle = {
    snapshot = function()
      return vim.deepcopy({ kind = run.kind, id = run.id, context = run.context, status = run.status, error = run.error })
    end,
    stop = function() return operate(run, "stop") end,
    restart = function() return operate(run, "restart") end,
  }
  handles[handle] = run
  return run, handle
end

local function track(run, task, handle)
  run.id, run.task = task.id, task
  runs[task.id] = handle
  task:subscribe("on_status", function(_, status) run.status = status end)
  task:subscribe("on_complete", function(_, outcome) run.status = outcome end)
  task:subscribe("on_reset", function() run.status = "PENDING" end)
  task:subscribe("on_dispose", function()
    run.status, run.task, runs[task.id] = "DISPOSED", nil, nil
  end)
end

function M.start(launch, tag, jvm, on_start)
  local adapter = require("editor.integrations.tools_tasks")
  local dir = launch.cwd
  if jvm then
    dir = adapter.jvm_directory(launch, tag)
    if not dir then
      local reason = tag == "TEST"
          and text("Choose a Maven, Gradle, or .vscode test task for this project.",
            "请为当前项目配置 Maven、Gradle 或 .vscode 测试任务。")
        or text('Define a project run task in .vscode/tasks.json or choose one with Space tp.',
          "请在 .vscode/tasks.json 定义项目运行任务，或用 Space tp 选择。")
      vim.notify(reason, vim.log.levels.WARN)
      return
    end
  end

  local run, handle = new_run(launch)
  adapter.create(run.context, tag, dir, function(task, err)
    if not task then
      run.status, run.error = err and "FAILURE" or "CANCELED", err
      if err then vim.notify(err, vim.log.levels.WARN) end
      return
    end
    track(run, task, handle)
    if on_start then
      task:subscribe("on_start", function() on_start(handle) end)
    end
    adapter.start(task)
    run.status = task.status
  end)
  return handle
end

function M.current(id)
  return runs[id]
end

function M.is_handle(value)
  return handles[value] ~= nil
end

function M.has_errors(items)
  return vim.iter(items or {}):any(function(item)
    return not item.type or item.type == "" or item.type:upper() == "E"
  end)
end

local function await_prelaunch(launch, config)
  local adapter = require("editor.integrations.tools_tasks")
  local waiting = coroutine.running()
  local function finish(ready)
    local thread = waiting
    waiting = nil
    if ready and thread then vim.schedule(function() assert(coroutine.resume(thread)) end) end
    return true
  end
  adapter.debug_task(launch, config.preLaunchTask, config, function(task)
    if not task then
      vim.notify(text("Choose an available pre-launch task", "请选择可用的调试前任务"), vim.log.levels.WARN)
      return
    end
    local run, handle = new_run(launch)
    track(run, task, handle)
    task:subscribe("on_result", function(_, result)
      if task:is_running() then return finish(not M.has_errors(result.diagnostics)) end
      return true
    end)
    task:subscribe("on_complete", function(_, outcome) return finish(outcome == "SUCCESS") end)
    adapter.start(task)
  end)
  coroutine.yield()
end

function M.before_debug(config, prepare)
  local context = require("editor.tools.context")
  local launch = vim.tbl_extend("force", {}, config.__editor_launch or context.current())
  launch.cwd = context.launch_cwd(launch.project, config.cwd)
  config = vim.tbl_extend("force", {}, config)
  local post = config.postDebugTask
  config.__editor_launch, config.postDebugTask = nil, nil
  if config.preLaunchTask then await_prelaunch(launch, config) end
  config.preLaunchTask = nil
  local ready = prepare(config)
  if post then ready.__editor_post_task = { launch = launch, name = post } end
  return ready
end

function M.after_debug(launch, name, config)
  local adapter = require("editor.integrations.tools_tasks")
  adapter.debug_task(launch, name, config, function(task, err)
    if not task then
      if err then vim.notify(err, vim.log.levels.WARN) end
      return
    end
    local run, handle = new_run(launch)
    track(run, task, handle)
    adapter.start(task)
  end)
end

function M.action(action, target)
  if handles[target] then return operate(handles[target], action) end
  local adapter = require("editor.integrations.tools_tasks")
  local tasks = adapter.list(action == "stop")
  local function apply(task)
    if not task then return end
    for _, current in ipairs(adapter.list(action == "stop")) do
      if current.id == task.id then
        local handle = runs[current.id]
        if handle then return operate(handles[handle], action) end
        adapter.action(current, action)
        return true
      end
    end
  end
  if target then
    for _, task in ipairs(tasks) do if task.id == target then return apply(task) end end
    return false
  end
  if #tasks == 0 then
    return vim.notify(action == "stop" and text("No running tasks", "没有正在运行的任务")
      or text("No task history", "还没有任务记录"))
  end
  if #tasks == 1 then return apply(tasks[1]) end
  adapter.select(tasks, action, apply)
end

return M
