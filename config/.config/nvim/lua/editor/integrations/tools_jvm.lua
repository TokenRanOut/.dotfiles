local M = {}
local text = require("editor.i18n").text
local quickfix = require("editor.integrations.tools_results")

local function warn(message)
  vim.notify(message, vim.log.levels.WARN)
end

local function has(client, command)
  local provider = (client.server_capabilities or {}).executeCommandProvider
  return type(provider) == "table" and vim.tbl_contains(provider.commands or {}, command)
end

local function test_diagnostics(buf, names)
  local items, namespaces = {}, vim.api.nvim_get_namespaces()
  for _, name in ipairs(names) do
    if namespaces[name] then
      local diagnostics = vim.diagnostic.get(buf, { namespace = namespaces[name], severity = vim.diagnostic.severity.ERROR })
      vim.list_extend(items, vim.diagnostic.toqflist(diagnostics))
    end
  end
  return items
end

function M.failed_tests()
  return test_diagnostics(nil, { "junit", "testng", "intellij-server.tests" })
end

local function compile(buf, mode)
  local client = require("editor.analysis").current(buf)
  if not client or client.name ~= "jdtls" then return warn(text("Attach jdtls to compile Java", "请先附着 jdtls，再编译 Java")) end
  client:request("java/buildWorkspace", mode == "full", function(err, status)
    -- jdtls CompileWorkspaceStatus: 1 = succeeded, 3 = canceled.
    if not err and (status == 1 or status == 3) then return end
    local ns = vim.lsp.diagnostic.get_namespace(client.id)
    local diagnostics = vim.diagnostic.get(nil, { namespace = ns, severity = vim.diagnostic.severity.ERROR })
    quickfix.publish(text("Java build", "Java 编译"), vim.diagnostic.toqflist(diagnostics))
    warn(text("Java build failed. See problems.", "Java 编译失败，可查看问题。"))
  end, buf)
end

function M.setup()
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("EditorJavaBuild", { clear = true }),
    callback = function(ev)
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if not client or client.name ~= "jdtls" then return end
      -- Install after jdtls's buffer-local command, whose completion handler replaces even a visible quickfix.
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(ev.buf) then return end
        require("editor.actions").register({
          id = "tools.java.compile", buffer = ev.buf, en = "Compile Java workspace", zh = "编译 Java 工作区",
          command = { name = "JdtCompile", nargs = "?", force = true,
            complete = function() return { "full", "incremental" } end },
          run = function(ctx) compile(ctx.buf, ctx.ex.args ~= "" and ctx.ex.args or "incremental") end,
        })
      end)
    end,
  })
end

local junit_configured = false
local function configure_junit()
  if junit_configured then return end
  local junit = require("jdtls.junit")
  local create = junit.mk_test_results
  junit.mk_test_results = function(buf)
    local report = create(buf)
    -- jdtls writes the active quickfix and prints *before* after_test. Route only this reporter's two sinks.
    local fn = setmetatable({ setqflist = function(_, _, list)
      local items = #list.items > 0 and list.items or test_diagnostics(buf, { "junit" })
      require("editor.tools.test_results").report("jdtls", items)
      return 0
    end }, { __index = vim.fn })
    local env = { vim = setmetatable({ fn = fn }, { __index = vim }), print = function() end }
    setfenv(report.show, setmetatable(env, { __index = getfenv(report.show) }))
    return report
  end
  junit_configured = true
end

function M.java_test(launch, client, scope, debugging)
  local hint = text(" Use Space ta for project tests.", " 可用 Space ta 运行项目测试。")
  if not has(client, "vscode.java.startDebugSession") then
    return warn(text("jdtls has not loaded java-debug.", "jdtls 未加载 java-debug。") .. hint)
  end
  if not (has(client, "vscode.java.test.findTestTypesAndMethods") or has(client, "vscode.java.test.search.codelens"))
    or not has(client, "vscode.java.test.junit.argument") or not has(client, "java.project.getClasspaths") then
    return warn(text("jdtls does not provide the Java test commands. Check vscode-java-test in init_options.bundles.",
      "jdtls 未提供所需测试命令，请检查 init_options.bundles 中的 vscode-java-test。") .. hint)
  end
  local jdtls = require("jdtls")
  jdtls.setup_dap()
  configure_junit()
  local buf = launch.buf
  local run = scope == "file" and jdtls.test_class or jdtls.test_nearest_method
  require("editor.tools.context").with_launch(launch, run, {
    bufnr = buf, lnum = launch.row + 1,
    config_overrides = { noDebug = not debugging, console = "internalConsole", cwd = launch.cwd },
    after_test = function(_, junit_tests)
      if junit_tests then return end
      local items = test_diagnostics(buf, { "testng" })
      if #items > 0 then require("editor.tools.test_results").report("jdtls", items) end
    end,
  })
  return true
end

function M.intellij(launch, action, scope, debugging)
  local cmd = action == "test" and "IntellijServerTest" or "IntellijServerRun"
  local arg = scope == "project" and "module" or scope
  require("editor.tools.context").with_launch(launch, function()
    vim.api.nvim_cmd({ cmd = cmd, bang = debugging == true, args = arg and { arg } or {} }, {})
  end)
  return true
end

return M
