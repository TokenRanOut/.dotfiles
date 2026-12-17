local M = {}
local text = require("editor.i18n").text
local python_runtime = require("editor.tools.python_runtime")
local context = require("editor.tools.context")

local function executable(name)
  if not name or name == "" then return end
  local path = vim.fn.exepath(name)
  if path ~= "" then return path end
end

M.python = python_runtime.interpreter

local function lldb()
  local command = executable("lldb-dap") or executable("lldb-vscode")
  if not command and vim.fn.has("mac") == 1 and executable("xcrun") then
    local result = vim.system({ "xcrun", "--find", "lldb-dap" }, { text = true }):wait(2000)
    if result.code == 0 then command = executable(vim.trim(result.stdout)) end
  end
  return command
end

function M.available(ft, cwd)
  local message
  if ft == "go" then
    if executable("dlv") then return true end
    message = text("Install Delve (dlv) for Go debugging", "请安装 Delve（dlv）以调试 Go")
  elseif ft == "python" then
    if M.python(cwd) and python_runtime.debug_adapter(cwd) then return true end
    message = text("Python and debugpy-adapter are required for test debugging.",
      "调试测试需要 Python 解释器和 debugpy-adapter。")
  else
    message = text("Open a Go or Python test file", "请先打开 Go 或 Python 测试文件")
  end
  vim.notify(message, vim.log.levels.WARN)
  return false
end

local function pick_executable(launch)
  return coroutine.create(function(co)
    vim.ui.input({ prompt = text("Executable: ", "可执行文件："), default = launch.cwd .. "/", completion = "file" }, function(input)
      local program = require("dap").ABORT
      if input and input ~= "" then
        local path = context.launch_cwd(launch.project, input)
        if vim.fn.filereadable(path) == 1 and vim.fn.executable(path) == 1 then
          program = path
        else
          vim.notify(text("Choose an executable file: ", "请选择可执行文件：") .. path, vim.log.levels.WARN)
        end
      end
      coroutine.resume(co, program)
    end)
  end)
end

local native = { c = true, cpp = true, objc = true, objcpp = true, rust = true, swift = true, zig = true }

local function configurations(buf)
  if not native[vim.bo[buf].filetype] then return {} end
  local launch = context.current(buf)
  return { { type = "lldb", name = text("LLDB: launch executable", "LLDB：调试可执行文件"), request = "launch",
    program = function() return pick_executable(launch) end, cwd = launch.cwd } }
end

function M.setup()
  local dap = require("dap")
  dap.listeners.on_config["editor.intellij-console"] = function(config)
    if config.type == "intellij" and config.request == "launch"
      and (config.console == nil or config.console == "integratedTerminal") then
      return vim.tbl_extend("force", {}, config, { console = "internalConsole" })
    end
    return config
  end
  require("dap-go").setup()
  local python = require("dap-python")
  python.setup("debugpy-adapter", { console = "internalConsole" })
  python.resolve_python = M.python
  local adapter = dap.adapters.python
  dap.adapters.python = function(callback, config)
    local launch = context.current()
    local root = context.launch_cwd(launch.project, config.cwd)
    if config.request == "launch" and not config.pythonPath and not config.python then
      config.pythonPath = assert(python_runtime.interpreter(root), "Python debugging requires a project interpreter")
    end
    adapter(function(resolved)
      if resolved.type == "executable" then
        resolved.command = assert(python_runtime.debug_adapter(root),
          "Python debugging requires debugpy-adapter")
      end
      callback(resolved)
    end, config)
  end
  dap.adapters.debugpy = dap.adapters.python
  dap.adapters.lldb = dap.adapters.lldb or function(callback)
    local command = lldb()
    if command then
      callback({ type = "executable", command = command })
    else
      vim.notify(text("Install an LLDB DAP adapter", "请安装 LLDB 调试适配器"), vim.log.levels.WARN)
    end
  end
  dap.providers.configs["editor.tools"] = configurations
  dap.defaults.fallback.switchbuf = "usevisible,useopen,uselast"
end

return M
