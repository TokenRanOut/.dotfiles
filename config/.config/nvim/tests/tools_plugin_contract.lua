-- nvim -u NONE -i NONE -n -l tests/tools_plugin_contract.lua
local api = vim.api
local source = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local root = vim.fs.dirname(vim.fs.dirname(source))
vim.opt.rtp:prepend(root)
local store = vim.fn.stdpath("data") .. "/lazy"
for _, plugin in ipairs({ "overseer.nvim", "nvim-dap" }) do
  assert(vim.fn.isdirectory(store .. "/" .. plugin) == 1, "requires " .. plugin)
  vim.opt.rtp:append(store .. "/" .. plugin)
end
local box, original = vim.fn.tempname(), vim.fn.getcwd()
for _, path in ipairs({ "/a/.git", "/a/src", "/b/.git", "/b/src", "/state", "/cache" }) do
  vim.fn.mkdir(box .. path, "p")
end
box = assert(vim.uv.fs_realpath(box))
vim.env.XDG_STATE_HOME, vim.env.XDG_CACHE_HOME = box .. "/state", box .. "/cache"
vim.g.mapleader = " "
local dap, overseer = require("dap"), require("overseer")
local native_input, native_result, editor_result
local setup = overseer.setup
overseer.setup = function(opts)
  setup(opts)
  local prepare = assert(dap.listeners.on_config.overseer)
  dap.listeners.on_config.overseer = function(config)
    native_input = config
    native_result = prepare(config)
    return native_result
  end
end
require("editor.integrations.tools_tasks").setup()
overseer.setup = setup
local listener = dap.listeners.on_config.overseer
dap.listeners.on_config.overseer = function(config)
  editor_result = listener(config)
  return editor_result
end

local function suite()
  local a, b = box .. "/a", box .. "/b"
  local before, after, capture = box .. "/before.pwd", box .. "/after.pwd", box .. "/launch.json"
  local wrong = box .. "/other-project.pwd"
  local test_output = box .. "/tests.log"
  overseer.register_template({
    name = "Capability prelaunch",
    builder = function()
      return { name = "Capability prelaunch", cmd = { "/bin/sh", "-c", 'pwd > "$1"', "contract", before }, cwd = "src",
        components = { "on_exit_set_status" } }
    end,
  })
  for _, project in ipairs({ { dir = a, output = after }, { dir = b, output = wrong } }) do
    vim.fn.mkdir(project.dir .. "/.vscode", "p")
    vim.fn.writefile({ vim.json.encode({ version = "2.0.0", tasks = {
      { label = "Capability post-debug", type = "process", command = "/bin/sh",
        args = { "-c", 'pwd > "$1"', "contract", project.output }, options = { cwd = "src" }, problemMatcher = {} },
      { label = "Capability tests", type = "process", command = "/bin/sh", group = "test",
        args = { "-c", [[printf '%s:%s\n' "$TEST_TARGET" "$PWD" >> "$1"]], "contract", test_output },
        options = { cwd = "src", env = { TEST_TARGET = project.dir } }, problemMatcher = {} },
    } }) }, project.dir .. "/.vscode/tasks.json")
  end
  local function buffer(path, ft)
    local buf = api.nvim_create_buf(true, false)
    api.nvim_buf_set_name(buf, path)
    vim.bo[buf].filetype = ft
    return buf
  end
  local first, second = buffer(a .. "/main.lua", "lua"), buffer(b .. "/main.py", "python")
  api.nvim_set_current_dir(a)
  api.nvim_set_current_buf(first)
  local origin = api.nvim_get_current_win()
  local dynamic = setmetatable({ name = "Protocol launch" }, {
    __call = function(self)
      assert(self.cwd == a and vim.fn.getcwd() == a and api.nvim_get_current_win() == origin)
      assert(api.nvim_buf_get_name(0) == a .. "/main.lua", "callable configuration reads the launch environment")
      return { name = self.name, type = "contract", request = "launch",
        cwd = function() return vim.fn.getcwd() end,
        program = function() return api.nvim_buf_get_name(0) end, capture = capture,
        preLaunchTask = "Capability prelaunch", postDebugTask = "Capability post-debug" }
    end,
  })
  dap.adapters.contract = { type = "executable", command = vim.v.progpath,
    args = { "--headless", "-u", "NONE", "-i", "NONE", "-n", "-l", root .. "/tests/tools_protocol_adapter.lua" } }
  local launch_provider = assert(dap.providers.configs["dap.launch.json"])
  dap.providers.configs = { ["dap.launch.json"] = function(buf)
    assert(buf == first)
    return { dynamic }
  end }
  local choose, choices
  vim.ui.select = function(items, _, callback) choices, choose = items, callback end
  local tools = require("editor.tools")
  tools.debug()
  assert(choose)
  vim.cmd("rightbelow vsplit")
  api.nvim_set_current_buf(second)
  api.nvim_set_current_dir(b)
  local other = api.nvim_get_current_win()
  choose(dynamic)
  assert(vim.wait(10000, function() return dap.session() and dap.session().initialized end), "DAP handshake completes")
  assert(vim.fn.readfile(before)[1] == a .. "/src", "pre-launch process runs from the original project's relative cwd")
  local arguments = vim.json.decode(vim.fn.readfile(capture)[1])
  assert(arguments.cwd == a and arguments.program == a .. "/main.lua")
  assert(arguments.__editor_launch == nil and arguments.__editor_post_task == nil and arguments.preLaunchTask == nil)
  assert(type(native_result) == "table" and editor_result == native_result, "return the real Overseer listener result")
  assert(native_input.preLaunchTask == nil and native_input.postDebugTask == nil)
  local prelaunch
  for _, task in ipairs(overseer.list_tasks({ include_ephemeral = true })) do
    if task.name == "Capability prelaunch" then prelaunch = task end
  end
  assert(prelaunch, "pre-launch task retains its identity in Overseer")
  local snapshot = assert(require("editor.tools.tasks").current(prelaunch.id), "pre-launch capability handle").snapshot()
  assert(snapshot.context.buf == first and snapshot.context.win == origin and snapshot.context.filetype == "lua")
  assert(snapshot.context.project.worktree == a and prelaunch.cwd == a .. "/src")
  dap.disconnect()
  assert(vim.wait(10000, function() return vim.fn.filereadable(after) == 1 or vim.fn.filereadable(wrong) == 1 end),
    "project-local post-debug task executes")
  assert(vim.fn.filereadable(wrong) == 0, "post-debug task keeps the launch project")
  assert(vim.fn.readfile(after)[1] == a .. "/src")
  assert(vim.wait(3000, function() return dap.session() == nil end))
  assert(api.nvim_get_current_win() == other and vim.fn.getcwd() == b)
  local postlaunch
  for _, task in ipairs(overseer.list_tasks({ include_ephemeral = true })) do
    if task.name == "Capability post-debug" then postlaunch = task end
  end
  local post_snapshot = assert(require("editor.tools.tasks").current(assert(postlaunch).id)).snapshot()
  assert(post_snapshot.context.win == origin and post_snapshot.context.buf == first and postlaunch.cwd == a .. "/src")

  local input_capture = box .. "/inputs.json"
  vim.fn.writefile({ vim.json.encode({
    inputs = {
      { id = "message", type = "promptString", description = "Message" },
      { id = "mode", type = "pickString", options = { "slow", "fast" } },
    },
    configurations = { { name = "Project A", type = "contract", request = "launch", capture = input_capture,
      program = "${file}", args = { "${input:message}:${input:mode}", "${workspaceFolder}" } } },
  }) }, a .. "/.vscode/launch.json")
  dap.providers.configs = { ["dap.launch.json"] = launch_provider }
  api.nvim_set_current_win(origin)
  assert(vim.fn.getcwd() == b)
  choose = nil
  tools.debug()
  assert(choose and #choices == 1 and choices[1].name == "Project A", "provider uses the launch project")
  assert(vim.fn.getcwd() == b)
  api.nvim_set_current_win(other)
  local input, submit = vim.ui.input
  vim.ui.input = function(_, callback) submit = callback end
  choose(choices[1])
  vim.ui.input = input
  assert(submit and api.nvim_get_current_win() == other and vim.fn.getcwd() == b)
  submit("hello")
  assert(vim.wait(2000, function() return choices[2] == "fast" end), "pickString follows promptString")
  choose(choices[2])
  assert(vim.wait(5000, function() return dap.session() and dap.session().initialized end))
  local prompted = vim.json.decode(vim.fn.readfile(input_capture)[1])
  assert(prompted.cwd == a and prompted.program == a .. "/main.lua")
  assert(vim.deep_equal(prompted.args, { "hello:fast", a }))
  dap.disconnect()
  assert(vim.wait(3000, function() return dap.session() == nil end))
  assert(api.nvim_get_current_win() == other and vim.fn.getcwd() == b)

  local function select_after_switch(config)
    dap.providers.configs = { ["dap.launch.json"] = function() return { config } end }
    api.nvim_set_current_win(origin)
    api.nvim_set_current_buf(first)
    tools.debug()
    api.nvim_set_current_buf(second)
    api.nvim_set_current_win(other)
    choose(config)
  end
  local async_capture, resolve = box .. "/async.json", nil
  local async = { name = "Async launch", type = "contract", request = "launch", capture = async_capture,
    program = function()
      assert(api.nvim_buf_get_name(0) == a .. "/main.lua" and vim.fn.getcwd() == a)
      return coroutine.create(function(dap_run)
        assert(api.nvim_get_current_win() == origin and api.nvim_buf_get_name(0) == a .. "/main.lua")
        assert(vim.fn.getcwd() == a, "coroutine entry reads the captured project")
        local file = api.nvim_buf_get_name(0)
        resolve = function() assert(coroutine.resume(dap_run, file)) end
      end)
    end,
    args = function()
      return coroutine.create(function(dap_run)
        vim.schedule(function() assert(coroutine.resume(dap_run, { "${file}", "${workspaceFolder}" })) end)
      end)
    end,
    cwd = function() return vim.fn.getcwd() end }
  select_after_switch(async)
  assert(vim.wait(3000, function() return resolve ~= nil end))
  assert(dap.session() == nil and api.nvim_get_current_win() == other and vim.fn.getcwd() == b)
  assert(api.nvim_win_get_buf(origin) == second, "dynamic evaluation restores the source window's displayed buffer")
  resolve()
  assert(vim.wait(5000, function() return dap.session() and dap.session().initialized end))
  local async_arguments = vim.json.decode(vim.fn.readfile(async_capture)[1])
  assert(async_arguments.program == a .. "/main.lua" and async_arguments.cwd == a, "DAP consumes the coroutine result")
  assert(vim.deep_equal(async_arguments.args, { a .. "/main.lua", a }), "coroutine result variables retain the launch identity")
  dap.disconnect()
  assert(vim.wait(3000, function() return dap.session() == nil end))

  local direct_capture = box .. "/direct.json"
  select_after_switch({ name = "Immediate coroutine", type = "contract", request = "launch", capture = direct_capture,
    program = function()
      return coroutine.create(function(dap_run)
        assert(coroutine.resume(dap_run, api.nvim_buf_get_name(0)))
      end)
    end })
  assert(vim.wait(5000, function() return dap.session() and dap.session().initialized end))
  assert(vim.json.decode(vim.fn.readfile(direct_capture)[1]).program == a .. "/main.lua")
  dap.disconnect()
  assert(vim.wait(3000, function() return dap.session() == nil end))

  for _, asynchronous in ipairs({ false, true }) do
    local canceled, resumed = box .. "/cancel.json", false
    select_after_switch({ name = "Cancel launch", type = "contract", request = "launch", capture = canceled,
      program = function()
        assert(api.nvim_buf_get_name(0) == a .. "/main.lua")
        if asynchronous then
          return coroutine.create(function(dap_run)
            vim.schedule(function()
              assert(coroutine.resume(dap_run, dap.ABORT))
              vim.schedule(function() resumed = true end)
            end)
          end)
        end
        vim.schedule(function() resumed = true end)
        return dap.ABORT
      end })
    assert(vim.wait(3000, function() return resumed end))
    assert(dap.session() == nil and vim.fn.filereadable(canceled) == 0, "DAP cancellation keeps its sentinel identity")
    assert(api.nvim_get_current_win() == other and vim.fn.getcwd() == b)
  end

  api.nvim_set_current_win(origin)
  api.nvim_set_current_buf(first)
  choose = nil
  local test_handle = tools.run({ kind = "test", scope = "project" })
  api.nvim_set_current_win(other)
  assert(vim.wait(3000, function() return choose or test_handle.snapshot().status ~= "PENDING" end))
  if choose then choose(choices[1]) end
  assert(vim.wait(5000, function() return test_handle.snapshot().status == "SUCCESS" end))
  local test_id, task_count = test_handle.snapshot().id, #overseer.list_tasks({ include_ephemeral = true })
  assert(vim.fn.readfile(test_output)[1] == a .. ":" .. a .. "/src")
  assert(tools.run({ last = true }))
  assert(vim.wait(5000, function() return test_handle.snapshot().status == "SUCCESS" end))
  assert(vim.deep_equal(vim.fn.readfile(test_output), { a .. ":" .. a .. "/src", a .. ":" .. a .. "/src" }))
  assert(test_handle.snapshot().id == test_id and #overseer.list_tasks({ include_ephemeral = true }) == task_count,
    "real project test replay preserves the task ID, selected template and environment")

  local panel_tasks = {}
  for _, name in ipairs({ "Panel first", "Panel selected" }) do
    local task = overseer.new_task({ name = name, cmd = { "/bin/sleep", "30" }, cwd = a, components = { "on_exit_set_status" } })
    task:start()
    panel_tasks[#panel_tasks + 1] = task
  end
  local stopped, restarted
  local stop, run = tools.stop, tools.run
  tools.stop = function(request) stopped = request.id; return stop(request) end
  tools.run = function(request) restarted = request.id; return run(request) end
  overseer.open({ enter = true })
  local panel = api.nvim_get_current_win()
  local function selected()
    for row, line in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(panel), 0, -1, false)) do
      if line:find("Panel selected", 1, true) then
        api.nvim_win_set_cursor(panel, { row, 0 })
        return true
      end
    end
  end
  assert(vim.wait(3000, selected), "task list renders the selected task")
  api.nvim_feedkeys(vim.keycode("<Space>ts"), "xt", false)
  assert(vim.wait(3000, function() return panel_tasks[2].status == "CANCELED" end))
  assert(stopped == panel_tasks[2].id and panel_tasks[1]:is_running(), "panel stop reaches the capability with one task ID")
  assert(vim.wait(3000, selected))
  api.nvim_feedkeys(vim.keycode("<Space>tR"), "xt", false)
  assert(vim.wait(3000, function() return panel_tasks[2]:is_running() end))
  assert(restarted == panel_tasks[2].id and panel_tasks[1]:is_running(), "panel restart preserves selected identity")
  tools.stop, tools.run = stop, run
end

local ok, err = xpcall(suite, debug.traceback)
if dap.session() then
  dap.disconnect()
  vim.wait(2000, function() return dap.session() == nil end)
end
for _, task in ipairs(overseer.list_tasks({ include_ephemeral = true })) do
  if task:is_running() then overseer.run_action(task, "stop") end
  task:dispose()
end
api.nvim_set_current_dir(original)
vim.fn.delete(box, "rf")
assert(ok, err)
print("tools_plugin_contract: dynamic context, coroutine cancellation, project-local tasks, test replay and panel requests passed")
