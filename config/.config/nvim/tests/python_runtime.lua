-- nvim -u NONE -i NONE -n -l tests/python_runtime.lua
local source = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.rtp:prepend(vim.fs.dirname(vim.fs.dirname(source)))
local box, original = vim.fn.tempname(), vim.fn.getcwd()
local env = vim.env.VIRTUAL_ENV
local function suite()
  vim.env.VIRTUAL_ENV = nil
  local runtime = require("editor.tools.python_runtime")
  for _, name in ipairs({ "a", "b" }) do
    local bin = box .. "/" .. name .. "/.venv/bin"
    vim.fn.mkdir(bin, "p")
    for _, tool in ipairs({ "python", "debugpy-adapter" }) do
      vim.fn.writefile({ "#!/bin/sh", "exit 0" }, bin .. "/" .. tool)
      assert(vim.uv.fs_chmod(bin .. "/" .. tool, 493))
    end
  end
  box = assert(vim.uv.fs_realpath(box))
  local a, b = box .. "/a", box .. "/b"
  assert(runtime.debug_adapter(a) == a .. "/.venv/bin/debugpy-adapter")
  assert(runtime.debug_adapter(b) == b .. "/.venv/bin/debugpy-adapter")
  vim.fn.delete(a, "rf")
  assert(runtime.debug_adapter(b) == b .. "/.venv/bin/debugpy-adapter")
  local selected = a
  package.loaded["editor.workspace"] = { current = function()
    return { buf = vim.api.nvim_get_current_buf(), worktree = selected, session_directory = selected }
  end }
  local dap = { listeners = { on_config = {} }, adapters = {}, providers = { configs = {} }, defaults = { fallback = {} } }
  package.loaded.dap = dap
  package.loaded["dap-go"] = { setup = function() end }
  package.loaded["dap-python"] = { setup = function()
    dap.adapters.python = function(cb, config)
      cb(config.request == "attach" and { type = "server", port = 1234 } or { type = "executable", command = "debugpy-adapter" })
    end
  end }
  require("editor.integrations.tools_adapters").setup()
  selected = b
  dap.adapters.python(function(adapter) assert(adapter.command == b .. "/.venv/bin/debugpy-adapter") end, { request = "launch" })
  selected = a
  local launch = { request = "launch", cwd = b }
  dap.adapters.python(function(adapter) assert(adapter.command == b .. "/.venv/bin/debugpy-adapter") end, launch)
  assert(launch.pythonPath == b .. "/.venv/bin/python", "interpreter and adapter use launch cwd")
  local explicit = { request = "launch", cwd = b, python = "/custom/python" }
  dap.adapters.python(function() end, explicit)
  assert(explicit.python == "/custom/python" and explicit.pythonPath == nil, "preserve explicit interpreter")
  local explicit_path = { request = "launch", cwd = b, pythonPath = "/custom/python-path" }
  dap.adapters.python(function() end, explicit_path)
  assert(explicit_path.pythonPath == "/custom/python-path", "preserve explicit pythonPath")
  dap.adapters.python(function(adapter) assert(adapter.type == "server" and adapter.port == 1234) end, { request = "attach" })
  local store = vim.fn.stdpath("data") .. "/lazy"
  for _, plugin in ipairs({ "nvim-dap", "nvim-dap-python", "neotest", "neotest-python", "nvim-nio", "plenary.nvim" }) do
    assert(vim.fn.isdirectory(store .. "/" .. plugin) == 1, "requires " .. plugin)
    vim.opt.rtp:append(store .. "/" .. plugin)
  end
  package.loaded.dap, package.loaded["dap-python"] = nil, nil
  require("editor.integrations.tools_adapters").setup()
  local real = require("dap")
  local enriched
  local cfg = { request = "launch", cwd = b }
  real.adapters.python(function(adapter)
    assert(adapter.command == b .. "/.venv/bin/debugpy-adapter")
    adapter.enrich_config(cfg, function(result) enriched = result end)
  end, cfg)
  assert(enriched.pythonPath == b .. "/.venv/bin/python", "real dap-python enrich preserves launch identity")

  vim.fn.mkdir(a, "p")
  vim.api.nvim_set_current_dir(a)
  local adapter
  package.loaded.neotest = { setup = function(opts) adapter = opts.adapters[2] end }
  package.loaded["neotest-golang"] = function() return {} end
  package.loaded["neotest.consumers.overseer"] = {}
  require("editor.integrations.tools_tests").setup()
  local finished, failure
  require("nio").run(function()
    local file = b .. "/test_main.py"
    local tree = { data = function() return { id = file, path = file } end }
    local spec = adapter.build_spec({ tree = tree, cwd = b, strategy = "dap" })
    spec.context.stop_stream()
    assert(spec.strategy.cwd == b and vim.fn.getcwd() == a, "neotest DAP cwd follows the test launch")
    assert(spec.command[1] == b .. "/.venv/bin/python" and spec.strategy.python[1] == spec.command[1])
    local command
    real.adapters.python(function(resolved) command = resolved.command end, spec.strategy)
    assert(command == b .. "/.venv/bin/debugpy-adapter", "test runner and debugpy share the launch environment")
  end, function(success, err)
    finished = true
    if not success then failure = err end
  end)
  assert(vim.wait(5000, function() return finished end), "neotest spec timed out")
  assert(not failure, failure)
end
local ok, err = xpcall(suite, debug.traceback)
vim.api.nvim_set_current_dir(original)
vim.env.VIRTUAL_ENV = env
vim.fn.delete(box, "rf")
assert(ok, err)
print("python_runtime: project selection, removed environment and launch-time adapter passed")
