-- nvim -u NONE -i NONE -n -l tests/tools_capability.lua
local api = vim.api
local source = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.rtp:prepend(vim.fs.dirname(vim.fs.dirname(source)))
local box, original = vim.fn.tempname(), vim.fn.getcwd()
local warnings = {}
vim.notify = function(message) warnings[#warnings + 1] = message end

local function suite()
  for _, name in ipairs({ "session", "a/.git", "a/module/src", "b/.git" }) do
    vim.fn.mkdir(box .. "/" .. name, "p")
  end
  box = assert(vim.uv.fs_realpath(box))
  local a, b = box .. "/a", box .. "/b"
  vim.fn.writefile({ "<project/>" }, a .. "/module/pom.xml")
  vim.fn.writefile({ "#!/bin/sh" }, a .. "/module/mvnw")
  assert(vim.fn.setfperm(a .. "/module/mvnw", "rwx------") == 1)
  vim.fn.writefile({ "source" }, a .. "/module/src/same.lua")
  api.nvim_set_current_dir(box .. "/session")
  local function buffer(path, ft)
    local buf = api.nvim_create_buf(true, false)
    api.nvim_buf_set_name(buf, path)
    vim.bo[buf].filetype = ft
    return buf
  end
  local first, second = buffer(a .. "/module/src/main.lua", "lua"), buffer(b .. "/test_main.py", "python")
  api.nvim_set_current_buf(first)

  local refreshed
  package.loaded["editor.project.discovery"] = {
    snapshot = function(repo) return { worktree = repo, revision = 4 } end,
    refresh = function(repo) refreshed = repo end,
  }
  local workspace = require("editor.workspace")
  local identity = workspace.current(first)
  assert(identity.buf == first and identity.worktree == a and identity.build_root == a .. "/module")
  assert(identity.session_directory == box .. "/session" and identity.discovery.revision == 4)
  workspace.refresh(first)
  assert(refreshed == a, "refresh follows source identity while the session directory stays separate")

  local pending, task_list, acted, setup_options, generator = {}, {}, {}, nil, nil
  local candidates = { { name = "Shared build name" } }
  package.loaded["overseer.template"] = {
    list = function(_, callback) callback(candidates) end,
    build_task = function(choice, opts, callback)
      pending[#pending + 1] = { choice = choice, opts = opts, callback = callback }
    end,
  }
  local overseer = {
    STATUS = { RUNNING = "RUNNING" },
    run_task = function(opts, callback) pending[#pending + 1] = { opts = opts, callback = callback } end,
    list_tasks = function(opts)
      return vim.tbl_filter(function(task) return not opts.status or task.status == opts.status end, task_list)
    end,
    run_action = function(task, action)
      acted[#acted + 1] = { task.id, action }
      task.status = action == "stop" and "CANCELED" or "RUNNING"
    end,
    setup = function(opts) setup_options = opts end,
    register_template = function(defn) generator = defn.generator end, add_template_hook = function() end,
  }
  package.loaded.overseer = overseer
  local function task(id, cwd)
    local current = { id = id, name = "Shared build name", cwd = cwd, status = "PENDING", events = {} }
    function current:subscribe(event, callback) self.events[event] = callback end
    function current:start()
      self.status = "RUNNING"
      if self.events.on_status then self.events.on_status(self, self.status) end
      if self.events.on_start then self.events.on_start(self) end
      return true
    end
    task_list[#task_list + 1] = current
    return current
  end

  local tools = require("editor.tools")
  local unrelated = task(90, b)
  unrelated:start()
  local execution = tools.run({ kind = "build", buf = first })
  assert(execution.task == nil and execution.context == nil and execution.status == nil)
  local waiting = execution.snapshot()
  assert(waiting.status == "PENDING" and waiting.id == nil and waiting.task == nil)
  waiting.status, waiting.context.cwd = "SUCCESS", b
  waiting.context.project.worktree, waiting.context.project.discovery.revision = b, 99
  local fresh = execution.snapshot()
  assert(fresh.status == "PENDING" and fresh.context.cwd == a .. "/module")
  assert(fresh.context.project.worktree == a and fresh.context.project.discovery.revision == 4,
    "each snapshot isolates nested launch identity")
  assert(tools.stop(execution) == false and execution.restart() == false)
  assert(unrelated.status == "RUNNING" and #acted == 0, "pending handles retain their own identity")
  table.remove(task_list, 1)
  local creation = pending[1]
  assert(creation.opts.search.tags[1] == "BUILD")
  assert(creation.opts.search.dir == a .. "/module" and creation.opts.search.filetype == "lua")
  api.nvim_set_current_buf(second)
  api.nvim_set_current_dir(b)
  local definition = {}
  creation.opts.on_build(definition)
  assert(definition.cwd == a .. "/module", "task picker completion retains its launch cwd")
  local relative = { cwd = "src" }
  creation.opts.on_build(relative)
  assert(relative.cwd == a .. "/module/src", "relative task cwd belongs to the captured build")
  local first_task = task(101, definition.cwd)
  creation.callback(nil, first_task)
  local started_task = execution.snapshot()
  assert(first_task.status == "RUNNING" and started_task.id == 101 and started_task.context.project.worktree == a)
  assert(started_task.task == nil and require("editor.tools.tasks").current(101) == execution)
  started_task.status, started_task.context.project.worktree = "DISPOSED", b
  assert(execution.snapshot().status == "RUNNING" and execution.snapshot().context.project.worktree == a)
  assert(tools.stop(execution))
  assert(vim.deep_equal(acted[1], { 101, "stop" }) and execution.snapshot().status == "CANCELED")
  assert(execution.restart())
  assert(vim.deep_equal(acted[2], { 101, "restart" }) and execution.snapshot().context.project.worktree == a)
  first_task.status = "FAILURE"
  first_task.events.on_complete(first_task, "FAILURE")
  assert(execution.snapshot().status == "FAILURE" and started_task.status == "DISPOSED",
    "live state advances while caller snapshots stay detached")
  assert(execution.restart())

  local second_task = task(102, b)
  second_task:start()
  local selection
  vim.ui.select = function(items, _, callback) selection = { items = items, callback = callback } end
  tools.stop()
  assert(selection and #selection.items == 2)
  api.nvim_set_current_buf(first)
  selection.callback(second_task)
  assert(vim.deep_equal(acted[4], { 102, "stop" }), "selected task identity survives a source switch")

  candidates = { { name = "hidden", hide = true } }
  local empty = tools.run({ kind = "task", buf = first })
  assert(empty.snapshot().status == "FAILURE" and empty.snapshot().error and not empty.restart())
  local before = #pending
  candidates = { { name = "same" }, { name = "same" }, { hide = true } }
  local canceled = tools.run({ kind = "task", buf = first })
  assert(canceled.snapshot().status == "PENDING" and #selection.items == 2)
  selection.callback(nil)
  assert(canceled.snapshot().status == "CANCELED" and canceled.stop() == false)
  assert(#pending == before)
  local failed = tools.run({ kind = "task", buf = first })
  selection.callback(selection.items[2])
  assert(pending[#pending].choice == candidates[2])
  pending[#pending].callback("template build failed")
  assert(failed.snapshot().status == "FAILURE" and failed.snapshot().error == "template build failed")
  candidates = { { name = "Shared build name" } }

  local dap = {
    listeners = { on_config = { overseer = function(config) return config end }, on_session = {} }, adapters = { python = {} },
    providers = { configs = {} }, session = function() end,
  }
  package.loaded.dap = dap
  require("editor.integrations.tools_tasks").setup()
  do
    local adapter = require("editor.integrations.tools_tasks")
    local function gradle(dir)
      vim.fn.writefile({}, dir .. "/settings.gradle.kts")
      vim.fn.writefile({ "#!/bin/sh" }, dir .. "/gradlew")
      assert(vim.fn.setfperm(dir .. "/gradlew", "rwx------") == 1)
    end
    gradle(box)
    assert(#generator({ dir = b }) == 0, "a parent wrapper outside the worktree is excluded")
    assert(not adapter.jvm_directory(require("editor.tools.context").current(second), "RUN"))
    gradle(a)
    local module = generator({ dir = a .. "/module/src" })
    assert(#module == 2 and module[1].builder().cmd[1] == a .. "/module/mvnw",
      "a nested Maven build excludes the unrelated Gradle parent")
    vim.fn.mkdir(b .. "/child/src", "p")
    vim.fn.writefile({ "<project><modules><module>child</module></modules></project>" }, b .. "/pom.xml")
    vim.fn.writefile({ "<project/>" }, b .. "/child/pom.xml")
    vim.fn.writefile({ "#!/bin/sh" }, b .. "/mvnw")
    assert(vim.fn.setfperm(b .. "/mvnw", "rwx------") == 1)
    local aggregate = generator({ dir = b .. "/child/src" })[1].builder()
    assert(aggregate.cwd == b and aggregate.cmd[1] == b .. "/mvnw", "the Maven aggregator owns its declared module")
    vim.fn.mkdir(box .. "/standalone/sub/src", "p")
    gradle(box .. "/standalone")
    vim.fn.writefile({}, box .. "/standalone/sub/build.gradle")
    local standalone = buffer(box .. "/standalone/sub/src/Main.kt", "kotlin")
    local launch = require("editor.tools.context").current(standalone)
    assert(not launch.project.worktree and adapter.jvm_directory(launch, "RUN") == box .. "/standalone")
    local run = generator({ dir = box .. "/standalone/sub/src" })[3].builder()
    assert(run.cwd == box .. "/standalone" and run.cmd[1] == run.cwd .. "/gradlew")
  end
  local keymaps = setup_options.task_list.keymaps
  setup_options.actions[keymaps["<leader>tR"].opts.action].run(second_task)
  setup_options.actions[keymaps["<leader>ts"].opts.action].run(second_task)
  assert(vim.deep_equal(acted[#acted - 1], { 102, "restart" }) and vim.deep_equal(acted[#acted], { 102, "stop" }),
    "panel actions submit the selected identity through the tools capability")
  local report = package.preload["overseer.component.editor.report"]().constructor({ errorformat = "%f:%l:%c: %m" })
  local output = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(output, 0, -1, false, { "src/same.lua:7:3: expected name" })
  function first_task:has_component() return false end
  function first_task:get_bufnr() return output end
  local parsed = report.on_pre_result({}, first_task).diagnostics
  assert(#parsed == 1 and api.nvim_buf_get_name(parsed[1].bufnr) == a .. "/module/src/same.lua", vim.inspect(parsed))
  assert(vim.fn.getcwd() == b, "errorformat uses the task cwd while preserving the editor cwd")
  first_task.status = "DISPOSED"
  first_task.events.on_dispose(first_task)
  assert(execution.snapshot().status == "DISPOSED" and require("editor.tools.tasks").current(101) == nil)
  assert(tools.stop(execution) == false and execution.restart() == false,
    "disposed handles retain their snapshot and release execution control")

  package.loaded["overseer.vscode"] = { LAUNCH_CONFIG_KEY = "launch" }
  local prepared, continued
  local captured = require("editor.tools.context").current(first)
  api.nvim_set_current_buf(second)
  local thread = coroutine.create(function()
    continued = require("editor.tools.tasks").before_debug({
      preLaunchTask = "prepare", cwd = a .. "/module", __editor_launch = captured,
    }, function(config)
      prepared = config
      coroutine.yield()
      return vim.tbl_extend("force", {}, config, { listener_result = true })
    end)
  end)
  assert(coroutine.resume(thread))
  local prelaunch = pending[#pending]
  assert(prelaunch.opts.name == "prepare" and prelaunch.opts.search_params.dir == a .. "/module")
  assert(prelaunch.opts.search_params.filetype == "lua")
  local relative_prelaunch = { cwd = "src" }
  prelaunch.opts.on_build(relative_prelaunch)
  assert(relative_prelaunch.cwd == a .. "/module/src", "pre-launch templates share launch-relative cwd resolution")
  local watch = task(103, a .. "/module")
  function watch:is_running() return self.status == "RUNNING" end
  prelaunch.callback(watch)
  assert(prepared == nil, "debug launch waits for the pre-launch task")
  watch.events.on_result(watch, { diagnostics = {} })
  assert(vim.wait(1000, function() return prepared ~= nil end))
  assert(prepared.cwd == a .. "/module" and prepared.preLaunchTask == nil and prepared.__editor_launch == nil)
  assert(continued == nil and coroutine.status(thread) == "suspended")
  assert(coroutine.resume(thread))
  assert(continued.listener_result and continued.preLaunchTask == nil, "listener return and coroutine suspension survive")

  local debug_config = { name = "Captured launch", type = "python", request = "launch",
    cwd = "${workspaceFolder}", program = "${file}", args = { "${fileBasename}", "${relativeFile}" } }
  dap.providers.configs["dap.launch.json"] = function(buf)
    assert(buf == second)
    return { debug_config }
  end
  local started
  dap.run = function(config, opts) started = { config = config, opts = opts } end
  api.nvim_set_current_buf(second)
  tools.debug()
  api.nvim_set_current_buf(first)
  api.nvim_set_current_dir(a)
  selection.callback(debug_config)
  assert(started.config.cwd == b and started.config.program == b .. "/test_main.py")
  assert(started.config.args[1] == "test_main.py" and started.config.args[2] == "test_main.py")
  assert(debug_config.cwd == "${workspaceFolder}" and started.opts.filetype == "python")

  local nested = { __index = { marker = "nested metadata" } }
  local dynamic = setmetatable({ name = "Dynamic launch" }, {
    __index = { marker = "configuration metadata" },
    __call = function(self)
      assert(self.cwd == b and self.marker == "configuration metadata")
      return { name = self.name, type = "python", request = "launch", cwd = "src", program = "${file}",
        options = setmetatable({ root = "${workspaceFolder}" }, nested) }
    end,
  })
  dap.providers.configs["dap.launch.json"] = function() return { dynamic } end
  api.nvim_set_current_buf(second)
  tools.debug()
  api.nvim_set_current_buf(first)
  selection.callback(dynamic)
  local generated = started.config()
  assert(generated.cwd == b .. "/src" and generated.program == b .. "/test_main.py")
  assert(generated.options.root == b and generated.options.marker == "nested metadata")
  assert(getmetatable(generated.options) == nested and generated.__editor_launch.buf == second)
  assert(dynamic.cwd == nil, "dynamic configuration binding keeps the source definition intact")

  local session, steps, stops = nil, 0, 0
  dap.session = function() return session end
  dap.step_over = function() steps = steps + 1 end
  dap.terminate = function() stops = stops + 1 end
  tools.debug({ action = "step_over" })
  assert(steps == 0)
  session = { initialized = true, threads = { [1] = { stopped = false } } }
  assert(tools.available("pause") and not tools.available("step"))
  session.threads[1].stopped = true
  tools.debug({ action = "step_over" })
  assert(steps == 1 and not tools.available("pause"))
  tools.stop({ kind = "debug" })
  session.closed = true
  tools.stop({ kind = "debug" })
  assert(stops == 1, "stop applies to an active debug session")
  session = nil

  local nearest, queued, test_run, test_stop, options
  local test_runs = 0
  local nio = { scheduler = function() end, create = function(fn)
    return function(...) queued = { run = fn, args = { ... } } end
  end }
  package.loaded.nio = nio
  package.loaded["neotest.lib"] = { ui = {} }
  package.loaded["neotest-golang"] = function() return {} end
  package.loaded["neotest-python"] = function() return {} end
  package.loaded["neotest.consumers.overseer"] = {}
  local neotest = {
    setup = function(opts) options = opts end,
    run = { run = function(args) test_run = args; test_runs = test_runs + 1 end, stop = function(args) test_stop = args end },
  }
  package.loaded.neotest = neotest
  local client = { listeners = {} }
  function client:get_nearest(file, row)
    nearest = { file, row }
    return { data = function() return { id = "test-case" } end }, "neotest-python:" .. b
  end
  function client:get_adapters() return { "neotest-golang:" .. b, "neotest-python:" .. b } end
  function client:get_position() return { data = function() return { path = b } end } end
  local tests = require("editor.integrations.tools_tests")
  tests.setup()
  neotest.editor_project = options.consumers.editor_project(client)
  local views = require("editor.views")
  local show, toggle, show_intellij_build_log = views.show, views.toggle, views.show_intellij_build_log
  views.show = function(ref, opts) return { ref.kind, opts.section } end
  views.toggle = function(ref) return ref.kind end
  local build_log = 0
  views.show_intellij_build_log = function() build_log = build_log + 1 end
  assert(tools.test_summary() == "neotest-summary" and tools.test_output() == "neotest-output-panel")
  api.nvim_buf_set_lines(second, 0, -1, false, { "", "", "", "", "", "def test_example(): pass" })
  api.nvim_set_current_buf(second)
  local first_window = api.nvim_get_current_win()
  api.nvim_win_set_cursor(first_window, { 1, 0 })
  vim.cmd("rightbelow vsplit")
  local launch_window = api.nvim_get_current_win()
  api.nvim_win_set_cursor(0, { 6, 0 })
  assert(vim.fn.bufwinid(second) == first_window, "fixture presents the same buffer in two windows")
  tools.run({ kind = "test", scope = "cursor" })
  assert(queued.args[1].win == launch_window and queued.args[1].row == 5)
  api.nvim_set_current_win(first_window)
  api.nvim_set_current_buf(first)
  queued.run(unpack(queued.args))
  assert(vim.deep_equal(nearest, { b .. "/test_main.py", 5 }), "async nearest test keeps the source and cursor")
  assert(test_run[1] == "test-case" and test_run.cwd == b and test_run.adapter == "neotest-python:" .. b)
  tools.run({ kind = "test", scope = "cursor", buf = second, win = launch_window })
  assert(queued.args[1].win == launch_window and queued.args[1].row == 5, "an explicit origin window retains its cursor")
  api.nvim_win_close(launch_window, true)
  tools.run({ kind = "test", scope = "project", buf = second })
  queued.run(unpack(queued.args))
  assert(test_run[1] == b and test_run.adapter == "neotest-python:" .. b, "mixed-language suites select the source adapter")
  tools.stop({ kind = "test", id = "test-case", adapter = test_run.adapter })
  assert(test_stop[1] == "test-case" and test_stop.adapter == "neotest-python:" .. b)
  test_run.cwd = a
  tools.run({ last = true })
  assert(test_run[1] == b and test_run.cwd == b and test_run.adapter == "neotest-python:" .. b,
    "Neotest replay retains its resolved test identity and launch options")
  local neotest_runs = test_runs

  local selected, current, dispatched
  local backend = { name = "intellij-server" }
  package.loaded["editor.analysis"] = {
    selection = function(buf) selected = buf; return { name = backend.name } end,
    current = function(buf) current = buf; return backend end,
  }
  vim.bo[first].filetype = "java"
  api.nvim_buf_set_lines(first, 0, -1, false, { "", "", "", "", "", "", "", "", "", "" })
  api.nvim_set_current_buf(first)
  local java_window = api.nvim_get_current_win()
  api.nvim_win_set_cursor(java_window, { 6, 0 })
  vim.cmd("rightbelow vsplit")
  local other_window = api.nvim_get_current_win()
  api.nvim_win_set_cursor(other_window, { 2, 0 })
  api.nvim_buf_create_user_command(first, "IntellijServerTest", function(opts)
    dispatched = { buf = api.nvim_get_current_buf(), win = api.nvim_get_current_win(),
      row = api.nvim_win_get_cursor(0)[1], cwd = vim.fn.getcwd(), args = opts.args, bang = opts.bang }
  end, { nargs = "?", bang = true })
  tools.debug({ kind = "test", scope = "cursor", buf = first, win = java_window })
  tools.test_output()
  assert(build_log == 1, "IntelliJ test output reaches the public views operation")
  assert(selected == first and current == first and dispatched.buf == first)
  assert(dispatched.win == java_window and dispatched.row == 6 and dispatched.cwd == a .. "/module")
  assert(dispatched.args == "cursor" and dispatched.bang, "the real IntelliJ adapter calls its command in the captured window")
  assert(api.nvim_get_current_win() == other_window and api.nvim_win_get_cursor(other_window)[1] == 2)
  local initial = vim.deepcopy(dispatched)
  api.nvim_win_set_cursor(java_window, { 10, 0 })
  api.nvim_set_current_buf(second)
  api.nvim_set_current_dir(b)
  backend = { name = "jdtls", server_capabilities = { executeCommandProvider = { commands = {
    "vscode.java.startDebugSession", "vscode.java.test.search.codelens",
    "vscode.java.test.junit.argument", "java.project.getClasspaths",
  } } } }
  tools.run({ last = true })
  assert(vim.deep_equal(dispatched, initial) and test_runs == neotest_runs,
    "a JVM test replaces the earlier Neotest replay and retains its debug route")
  assert(api.nvim_win_get_cursor(java_window)[1] == 10 and api.nvim_get_current_win() == other_window and vim.fn.getcwd() == b)

  local java_calls, java_opts = 0, nil
  package.loaded["jdtls.junit"] = { mk_test_results = function() return { show = function() end } end }
  package.loaded.jdtls = {
    setup_dap = function() end,
    test_class = function(opts)
      java_calls, java_opts = java_calls + 1, opts
      assert(api.nvim_get_current_win() == java_window and api.nvim_get_current_buf() == first and vim.fn.getcwd() == a .. "/module")
    end,
  }
  tools.run({ kind = "test", scope = "file", buf = first, win = java_window })
  assert(vim.deep_equal(tools.test_output(), { "debug", "repl" }), "JDT tests use the debug console")
  assert(java_opts.bufnr == first and java_opts.lnum == 10 and java_opts.config_overrides.noDebug)
  backend = { name = "intellij-server" }
  tools.run({ last = true })
  assert(java_calls == 2 and test_runs == neotest_runs, "JDT replay keeps its original backend")

  backend = { name = "jdtls" }
  local rejected = task(105, a .. "/module")
  function rejected:start() return false end
  tools.run({ tag = "TEST", buf = first })
  pending[#pending].callback(nil, rejected)
  tools.run({ last = true })
  assert(java_calls == 3, "a failed start preserves the last executed test")
  local project_test = tools.run({ kind = "test", scope = "project", buf = first, win = java_window })
  assert(tools.test_output() == "tasks", "project test output follows the original task view")
  local test_creation = pending[#pending]
  assert(test_creation.opts.search.tags[1] == "TEST" and test_creation.opts.search.dir == a .. "/module")
  local project_task = task(104, a .. "/module")
  project_task.env = { TEST_TARGET = "selected-suite" }
  local start_now = project_task.start
  function project_task:start() return false end
  test_creation.callback(nil, project_task)
  assert(project_test.snapshot().status == "PENDING")
  tools.run({ last = true })
  assert(java_calls == 4, "a delayed task becomes replayable only on start")
  start_now(project_task)
  assert(project_test.snapshot().status == "RUNNING")
  local task_count = #pending
  tools.run({ last = true })
  assert(vim.deep_equal(acted[#acted], { 104, "restart" }) and #pending == task_count)
  assert(project_test.snapshot().context.win == java_window and project_test.snapshot().context.buf == first)
  assert(project_task.cwd == a .. "/module" and project_task.env.TEST_TARGET == "selected-suite" and test_runs == neotest_runs,
    "project test replay restarts the selected task ID with its environment")
  local canceled_test = tools.run({ kind = "test", scope = "project", buf = first, win = java_window })
  pending[#pending].callback(nil)
  assert(canceled_test.snapshot().status == "CANCELED")
  tools.run({ last = true })
  assert(vim.deep_equal(acted[#acted], { 104, "restart" }), "a canceled task picker retains the latest executed test")
  api.nvim_win_close(other_window, true)

  local context = require("editor.tools.context")
  local source_context = context.current(first, java_window)
  api.nvim_set_current_buf(second)
  local changed = 0
  api.nvim_create_autocmd("DirChanged", { callback = function() changed = changed + 1 end })
  for _, scope in ipairs({ "cd", "tcd", "lcd" }) do
    api.nvim_cmd({ cmd = scope, args = { b }, mods = { noautocmd = true } }, {})
    local locality, view = vim.fn.haslocaldir(), vim.fn.winsaveview()
    local ok, err = pcall(context.with_launch, source_context, function()
      assert(api.nvim_get_current_buf() == first and vim.fn.getcwd() == a .. "/module")
      error("dynamic evaluation failed")
    end)
    assert(not ok and err:find("dynamic evaluation failed", 1, true))
    assert(vim.fn.getcwd() == b and vim.fn.haslocaldir() == locality and api.nvim_get_current_buf() == second)
    assert(vim.deep_equal(vim.fn.winsaveview(), view) and changed == 0,
      "failed evaluation restores the buffer, view and directory scope without directory events")
  end

  local origin_tab = api.nvim_get_current_tabpage()
  vim.cmd("tab split")
  local visiting_tab = api.nvim_get_current_tabpage()
  vim.t.editor_test_output = "intellij"
  assert(tools.test_output() == "neotest-output-panel", "output selection is private and starts fresh in each tab")
  tools.run({ kind = "test", scope = "project", buf = first })
  pending[#pending].callback(nil)
  assert(tools.test_output() == "tasks")
  api.nvim_set_current_tabpage(origin_tab)
  tools.run({ kind = "test", scope = "cursor", buf = second })
  api.nvim_set_current_tabpage(visiting_tab)
  queued.run(unpack(queued.args))
  assert(tools.test_output() == "tasks", "async test completion leaves the active tab's output source intact")
  api.nvim_set_current_tabpage(origin_tab)
  assert(tools.test_output() == "neotest-output-panel")
  tools.run({ kind = "test", scope = "project", buf = first })
  pending[#pending].callback(nil)
  assert(tools.test_output() == "tasks")
  api.nvim_set_current_tabpage(visiting_tab)
  tools.run({ last = true })
  assert(tools.test_output() == "tasks", "replaying from another tab leaves that tab's output source intact")
  api.nvim_set_current_tabpage(origin_tab)
  assert(tools.test_output() == "neotest-output-panel", "replay restores the backend of the original launch tab")
  views.show, views.toggle, views.show_intellij_build_log = show, toggle, show_intellij_build_log

  local namespaces = {
    junit = api.nvim_create_namespace("junit"),
    intellij = api.nvim_create_namespace("intellij-server.tests"),
    irrelevant = api.nvim_create_namespace("unrelated.errors"),
  }
  for name, ns in pairs(namespaces) do
    local line = ({ junit = 2, intellij = 4, irrelevant = 1 })[name]
    vim.diagnostic.set(ns, first, { { lnum = line, col = 1, message = name, severity = vim.diagnostic.severity.ERROR } })
  end
  local positions = {
    python_case = { path = b .. "/test_main.py", type = "test", name = "Python case", range = { 1, 0 } },
    python_file = { path = b .. "/test_main.py", type = "file", name = "Python file" },
    go_case = { path = a .. "/module/src/main.lua", type = "test", name = "Go case", range = { 6, 0 } },
    passed = { path = a .. "/module/src/main.lua", type = "test", name = "Passing case", range = { 0, 0 } },
  }
  local result_sets = {
    ["neotest-python:" .. b] = {
      python_case = { status = "failed", errors = { { line = 3, message = "assertion" } } },
      python_file = { status = "failed" },
    },
    ["neotest-golang:" .. b] = { go_case = { status = "failed" }, passed = { status = "passed" } },
  }
  function client:get_position(_, opts)
    assert(result_sets[opts.adapter])
    return { get_key = function(_, id)
      return positions[id] and { data = function() return positions[id] end } or nil
    end }
  end
  function client:get_results(adapter) return result_sets[adapter] end
  local saved_results = vim.deepcopy(result_sets)
  local function resolve_results()
    queued.run(unpack(queued.args))
  end

  api.nvim_set_current_buf(first)
  api.nvim_win_set_cursor(0, { 1, 0 })
  tools.show_failed_tests()
  resolve_results()
  local failures = vim.fn.getqflist()
  assert(vim.deep_equal(vim.tbl_map(function(item) return { item.bufnr, item.lnum, item.text } end, failures), {
    { first, 3, "junit" }, { first, 5, "intellij" }, { first, 7, "Go case" }, { second, 4, "Python case: assertion" },
  }), "failure list merges adapters and JVM namespaces in source order")
  local failure_list = vim.fn.getqflist({ id = 0 }).id
  local warning_count = #warnings
  client.listeners.results("neotest-python:" .. b, result_sets["neotest-python:" .. b], true)
  assert(#warnings == warning_count, "partial results wait for the complete report")
  client.listeners.results("neotest-python:" .. b, result_sets["neotest-python:" .. b], false)
  assert(#warnings == warning_count + 1 and vim.fn.getqflist({ id = 0 }).id == failure_list,
    "reports preserve the quickfix list currently being read")
  vim.cmd("cclose")
  local function jump(direction, buf, row, col)
    tools.jump_failed_test(direction)
    resolve_results()
    local cursor = api.nvim_win_get_cursor(0)
    assert(api.nvim_get_current_buf() == buf and cursor[1] == row and (col == nil or cursor[2] == col),
      vim.inspect({ direction = direction, expected = { buf, row, col }, actual = { api.nvim_get_current_buf(), cursor } }))
  end
  jump("next", first, 3)
  jump("next", first, 5)
  jump("next", first, 7)
  jump("next", second, 4)
  jump("next", second, 4)
  jump("previous", first, 7)
  jump("previous", first, 5)
  jump("previous", first, 3)
  jump("previous", first, 3)
  assert(vim.deep_equal(result_sets, saved_results), "listing and traversal preserve adapter-owned results")
  tools.jump_failed_test("next")
  api.nvim_set_current_tabpage(visiting_tab)
  resolve_results()
  api.nvim_set_current_tabpage(origin_tab)
  assert(api.nvim_get_current_buf() == first and api.nvim_win_get_cursor(0)[1] == 3,
    "leaving the source tab cancels asynchronous failure navigation")

  tools.show_failed_tests()
  api.nvim_set_current_tabpage(visiting_tab)
  local visiting_win = api.nvim_get_current_win()
  resolve_results()
  assert(api.nvim_get_current_win() == visiting_win and vim.fn.getqflist({ id = 0 }).id == failure_list,
    "a failed test response leaves the new tab and quickfix list intact")
  api.nvim_set_current_tabpage(origin_tab)
  tools.show_failed_tests()
  api.nvim_set_current_tabpage(visiting_tab)
  api.nvim_set_current_tabpage(origin_tab)
  resolve_results()
  assert(vim.fn.getqflist({ id = 0 }).id == failure_list, "returning to the origin tab leaves a canceled result expired")

  api.nvim_buf_set_lines(first, 9, -1, false, { "  abcdefghij" })
  api.nvim_buf_set_lines(second, 3, 4, false, { "    file failure" })
  positions.later_right = { path = positions.go_case.path, type = "test", name = "Stale right", range = { 10, 7 } }
  positions.later_left = { path = positions.go_case.path, type = "test", name = "Stale left", range = { 11, 2 } }
  positions.same_line = { path = positions.go_case.path, type = "test", name = "Same line", range = { 9, 4 } }
  positions.past_end = { path = positions.go_case.path, type = "test", name = "Past end", range = { 12, 30 } }
  local go = result_sets["neotest-golang:" .. b]
  for _, id in ipairs({ "later_right", "later_left", "same_line", "past_end" }) do go[id] = { status = "failed" } end
  result_sets["neotest-python:" .. b] = { python_file = { status = "failed", errors = { { line = 3 } } } }
  api.nvim_win_set_cursor(0, { 10, 0 })
  jump("next", first, 10, 2)
  jump("next", first, 10, 4)
  jump("next", first, 10, 7)
  jump("next", first, 10, 11)
  jump("next", second, 4, 4)
  jump("previous", first, 10, 11)
  jump("previous", first, 10, 7)
  jump("previous", first, 10, 4)
  jump("previous", first, 10, 2)
  jump("previous", first, 7, 0)
  tools.show_failed_tests()
  resolve_results()
  local last_failure = #vim.fn.getqflist()
  vim.cmd.cc({ args = { tostring(last_failure) } })
  assert(api.nvim_get_current_buf() == second and vim.deep_equal(api.nvim_win_get_cursor(0), { 4, 4 }),
    "a file failure without a column reaches the same indented position through quickfix")
  vim.cmd("cclose")

  package.loaded.neotest = nil
  tools.show_failed_tests()
  assert(#vim.fn.getqflist() == 2 and package.loaded.neotest == nil, "JVM-only failures need no Neotest load")
  vim.cmd("cclose")
end

local ok, err = xpcall(suite, debug.traceback)
api.nvim_set_current_dir(original)
vim.fn.delete(box, "rf")
assert(ok, err)
print("tools_capability: async launches, task lifecycle, output routing and multi-source test results passed")
