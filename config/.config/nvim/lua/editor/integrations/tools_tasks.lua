local M = {}
local text = require("editor.i18n").text
local results = require("editor.integrations.tools_results")
local project = require("editor.project.context")

local statuses = {
  PENDING = { "Pending", "等待中" }, RUNNING = { "Running", "运行中" },
  SUCCESS = { "Succeeded", "已成功" }, FAILURE = { "Failed", "已失败" },
  CANCELED = { "Canceled", "已取消" }, DISPOSED = { "Disposed", "已移除" },
}

local function status(task)
  local label = statuses[task.status]
  return label and text(unpack(label)) or task.status
end

local function render_task(task)
  local render = require("overseer.render")
  local name = render.join({ { status(task), "Overseer" .. task.status } }, render.name(task), "  ")
  return { render.join(name, render.duration(task, { hl_group = "Comment" })) }
end

local function jvm_root(dir)
  return project.jvm_build(dir, project.worktree_at(dir) or "/")
end

local function jvm_templates(search)
  local ret = {}
  local cwd = jvm_root(search.dir)
  if not cwd then return ret end
  for _, build in ipairs({
    { name = "Maven", markers = { "pom.xml" }, wrapper = "mvnw", bin = "mvn", build = "package" },
    { name = "Gradle", markers = { "settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts" },
      wrapper = "gradlew", bin = "gradle", build = "build" },
  }) do
    if vim.iter(build.markers):any(function(marker)
      return vim.fn.filereadable(vim.fs.joinpath(cwd, marker)) == 1
    end) then
      local wrapper = vim.fs.joinpath(cwd, build.wrapper)
      local cmd = vim.fn.executable(wrapper) == 1 and wrapper or vim.fn.exepath(build.bin)
      if cmd ~= "" then
        local function task(goal, tag)
          ret[#ret + 1] = {
            name = build.name .. ": " .. goal, tags = { tag },
            builder = function() return { cmd = { cmd, goal }, cwd = cwd } end,
          }
        end
        task("test", "TEST")
        task(build.build, "BUILD")
        if build.bin == "gradle" then task("run", "RUN") end
      end
    end
  end
  return ret
end

local function parse_output(task, params)
  if task:has_component("on_output_parse") then return end
  local buf = task:get_bufnr()
  if not buf or not vim.api.nvim_buf_is_valid(buf) then return end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  -- %D supplies the task's working directory to errorformat without changing any window's cwd.
  table.insert(lines, 1, "Task directory: " .. (params.relative_file_root or task.cwd))
  local efm = "%-DTask directory: %f," .. params.errorformat
  local parsed = vim.fn.getqflist({ lines = lines, efm = efm }).items
  return { diagnostics = vim.tbl_filter(function(item) return item.valid == 1 end, parsed) }
end

local function has_errors(items)
  return require("editor.tools.tasks").has_errors(items)
end

local function task_report()
  local function failed()
    vim.notify(text("Task failed. See task history.", "任务失败，可查看任务历史。"), vim.log.levels.WARN)
  end
  return {
    desc = "Record task results",
    params = {
      errorformat = { type = "string", optional = true, default_from_task = true },
      relative_file_root = { type = "string", optional = true, default_from_task = true },
    },
    constructor = function(params)
      params.errorformat = params.errorformat or vim.o.errorformat
      return {
        on_pre_result = function(_, task) return parse_output(task, params) end,
        on_result = function(self, task, result)
          local items = result.diagnostics or {}
          results.publish(task.name, items)
          if task:is_running() then
            local errors = has_errors(items)
            if errors and not self.reported then failed() end
            self.reported = errors
          end
        end,
        on_complete = function(self, _, outcome)
          if outcome == "FAILURE" and not self.reported then failed() end
        end,
        on_reset = function(self) self.reported = false end,
      }
    end,
  }
end

local function configure_template(defn, util)
  local report = { "editor.report" }
  for _, component in ipairs(defn.components) do
    if type(component) == "table" and component[1] == "on_output_quickfix" then
      report.errorformat, report.relative_file_root = component.errorformat, component.relative_file_root
    end
  end
  -- VS Code presentation settings can add these even when the default alias never opens a window.
  util.remove_component(defn, "open_output", "on_output_quickfix", "on_result_diagnostics_quickfix",
    "on_result_diagnostics_trouble", "on_output_notify", "on_result_notify", "on_complete_notify")
  if not util.has_component(defn, "on_result_diagnostics") then util.add_component(defn, "on_result_diagnostics") end
  util.add_component(defn, report)
end

local function set_task_cwd(launch, defn)
  defn.cwd = require("editor.tools.context").launch_cwd(launch.project, defn.cwd or launch.cwd)
end

function M.debug_task(launch, name, config, callback)
  local opts = {
    autostart = false, params = { [require("overseer.vscode").LAUNCH_CONFIG_KEY] = config },
    search_params = { dir = launch.cwd, filetype = launch.filetype },
    on_build = function(defn) set_task_cwd(launch, defn) end,
  }
  if name == "${defaultBuildTask}" then opts.tags = { "BUILD" } else opts.name = name end
  require("editor.tools.context").with_launch(launch, require("overseer").run_task, opts, callback)
end

local function configure_dap_tasks()
  local listeners = require("dap").listeners
  local prepare = listeners.on_config.overseer
  listeners.on_config.overseer = function(config)
    return require("editor.tools.tasks").before_debug(config, prepare)
  end
  listeners.on_session["editor.tasks"] = function(_, session)
    if not session then return end
    local post = session.config.__editor_post_task
    if not post then return end
    session.config.__editor_post_task = nil
    local config = vim.deepcopy(session.config)
    session.on_close["editor.tasks"] = function()
      local pending = post
      post = nil
      if pending then vim.schedule(function()
        require("editor.tools.tasks").after_debug(pending.launch, pending.name, config)
      end) end
    end
  end
end

function M.setup()
  local overseer = require("overseer")
  package.preload["overseer.component.editor.report"] = task_report
  overseer.setup({
    output = { use_terminal = false },
    actions = {
      ["editor.restart"] = {
        desc = text("Restart task", "重跑任务"),
        run = function(task) require("editor.tools").run({ restart = true, id = task.id }) end,
      },
      ["editor.stop"] = {
        desc = text("Stop task", "停止任务"),
        run = function(task) require("editor.tools").stop({ id = task.id }) end,
      },
    },
    task_list = {
      direction = "bottom",
      render = render_task,
      -- Appending new runs keeps the selected task and its output in place.
      sort = function(a, b) return a.id < b.id end,
      keymaps = {
        ["<leader>tR"] = { "keymap.run_action", opts = { action = "editor.restart" }, desc = text("Restart task", "重跑任务") },
        ["<leader>ts"] = { "keymap.run_action", opts = { action = "editor.stop" }, desc = text("Stop task", "停止任务") },
      },
    },
    component_aliases = {
      -- Keep completed tasks in Overseer's list until the user disposes them.
      default = { "on_exit_set_status", "editor.report", "on_result_diagnostics" },
      default_neotest = { "on_exit_set_status" },
    },
  })
  overseer.register_template({ name = "Maven / Gradle", generator = jvm_templates })
  overseer.add_template_hook(nil, configure_template)
  configure_dap_tasks()
end

function M.jvm_directory(launch, tag)
  local root = launch.cwd
  local dir = launch.project.build_root
  local source = vim.fs.dirname(launch.file)
  if not launch.project.worktree and source then dir = jvm_root(source) end
  dir = dir or root
  if vim.iter(jvm_templates({ dir = dir })):any(function(task) return task.tags[1] == tag end) then return dir end
  for _, path in ipairs({ dir, root, source }) do
    if vim.fn.filereadable(vim.fs.joinpath(path, ".vscode", "tasks.json")) == 1 then return path end
  end
end

function M.create(launch, tag, dir, callback)
  -- Overseer's run_task skips its callback for empty lists and canceled selections.
  local template = require("overseer.template")
  local search = { dir = dir, filetype = launch.filetype, tags = tag and { tag } or nil }
  local function build(choice)
    if not choice then return callback(nil) end
    template.build_task(choice, {
      params = {}, search = search,
      on_build = function(defn) set_task_cwd(launch, defn) end,
    }, function(err, task) callback(task, err) end)
  end
  require("editor.tools.context").with_launch(launch, template.list, search, function(templates)
    local choices = vim.tbl_filter(function(item) return not item.hide end, templates)
    if #choices == 0 then return callback(nil, text("No matching task templates", "没有匹配的任务模板")) end
    if #choices == 1 then return build(choices[1]) end
    vim.ui.select(choices, {
      prompt = text("Task template:", "任务模板："), kind = "overseer_template",
      format_item = function(item) return item.desc and ("%s (%s)"):format(item.name, item.desc) or item.name end,
    }, build)
  end)
end

function M.start(task)
  task:start()
end

function M.history()
  return require("editor.views").toggle({ kind = "tasks" })
end

function M.list(running)
  local overseer = require("overseer")
  return overseer.list_tasks({ include_ephemeral = true, status = running and overseer.STATUS.RUNNING or nil })
end

function M.action(task, action)
  require("overseer").run_action(task, action)
end

function M.select(tasks, action, apply)
  vim.ui.select(tasks, {
    prompt = action == "stop" and text("Stop task", "停止任务") or text("Restart task", "重跑任务"),
    format_item = function(task) return ("%s  %s"):format(status(task), task.name) end,
  }, apply)
end

return M
