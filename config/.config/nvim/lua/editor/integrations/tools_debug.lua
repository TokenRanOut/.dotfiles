local M = {}
local text = require("editor.i18n").text

function M.session()
  local dap = package.loaded.dap
  return dap and dap.session()
end

function M.resume()
  require("dap").continue()
end

function M.rerun()
  require("dap").run_last()
end

function M.stop()
  require("dap").terminate()
end

function M.configurations(launch, client, done)
  local dap = require("dap")
  local commands = client and ((client.server_capabilities or {}).executeCommandProvider or {}).commands or {}
  local java_debug = client and client.name == "jdtls" and vim.tbl_contains(commands, "vscode.java.startDebugSession")
  if java_debug and not dap.adapters.java then require("jdtls").setup_dap() end
  local jvm = launch.filetype == "java" or launch.filetype == "kotlin"
  coroutine.wrap(function()
    local configs, choose = {}, false
    for source, provide in vim.spairs(dap.providers.configs) do
      if source ~= "jdtls" or java_debug then
        local provided
        if source == "dap.launch.json" then
          provided = require("editor.tools.context").with_launch(launch, provide, launch.buf)
        else
          provided = provide(launch.buf)
        end
        for _, config in ipairs(provided or {}) do
          local callable = (getmetatable(config) or {}).__call
          if (not jvm or config.type ~= "intellij") and (callable or dap.adapters[config.type]) then
            configs[#configs + 1] = config
            if source == "dap.launch.json" then choose = true end
          end
        end
      end
    end
    done(configs, choose)
  end)()
end

function M.select(configs, callback)
  vim.ui.select(configs, {
    prompt = text("Debug configuration", "调试配置"), format_item = function(config) return config.name end,
  }, callback)
end

function M.start(config, launch)
  require("overseer")
  require("dap").run(config, { filetype = launch.filetype })
end

function M.control(action)
  require("dap")[action]()
end

function M.breakpoint(condition)
  local dap = require("dap")
  if condition then return dap.set_breakpoint(condition) end
  dap.toggle_breakpoint()
end

function M.condition()
  vim.ui.input({ prompt = text("Breakpoint condition: ", "断点条件：") }, function(value)
    if value and value ~= "" then require("editor.tools").debug({ action = "breakpoint", condition = value }) end
  end)
end

function M.inspect(section)
  return require("editor.views").show({ kind = "debug" }, { section = section })
end

function M.toggle(hide_visible)
  return require("editor.views").toggle({ kind = "debug" }, { hide_visible = hide_visible })
end

function M.setup_view()
  local sections = {
    threads = { "Call stack", "调用栈" }, scopes = { "Variables", "变量" },
    breakpoints = { "Breakpoints", "断点" }, watches = { "Watches", "监视" },
    repl = { "REPL", "交互控制台" }, console = { "Terminal", "终端" },
  }
  local labels = {}
  for id, label in pairs(sections) do
    labels[id] = { label = function() return text(unpack(label)) end }
  end
  require("dap-view").setup({
    auto_toggle = false,
    windows = { position = "below", size = 0.25 },
    winbar = {
      sections = { "threads", "scopes", "breakpoints", "watches", "repl", "console" },
      default_section = "threads",
      base_sections = labels,
    },
  })
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("EditorDebugViewLanguage", { clear = true }),
    pattern = "EditorLanguageChanged",
    callback = function()
      if require("editor.views").visible({ kind = "debug" }) then require("dap-view").navigate({ count = 0, wrap = false }) end
    end,
  })
end

return M
