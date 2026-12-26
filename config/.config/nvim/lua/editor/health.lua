local M = {}

local locale = require("editor.i18n")
local text = locale.text
local config = vim.fn.stdpath("config")
local data = vim.fn.stdpath("data")
local source = debug.getinfo(1, "S").source:sub(2)
local root = vim.fn.fnamemodify(vim.uv.fs_realpath(source) or source, ":h:h:h")

function M.missing_links()
  local missing = {}
  for _, name in ipairs({ "init.lua", "editor-lock.json", "lua/editor/init.lua", "lua/editor/health.lua", "lua/editor/plugins.lua" }) do
    local target = vim.uv.fs_realpath(config .. "/" .. name)
    if not target or target ~= vim.uv.fs_realpath(root .. "/" .. name) then
      missing[#missing + 1] = name
    end
  end
  return missing
end

local function check_plugins(health, git)
  local path = root .. "/editor-lock.json"
  local ok, lock = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(path), "\n")) end)
  if not ok or type(lock) ~= "table" or not lock["lazy.nvim"] then
    health.error(text("Invalid or missing lockfile: ", "锁文件缺失或无效：") .. path)
    return
  end
  local missing, mismatched, matched = {}, {}, 0
  local names = vim.tbl_keys(lock)
  table.sort(names)
  for _, name in ipairs(names) do
    local dir = data .. "/lazy/" .. name
    local commit = type(lock[name]) == "table" and lock[name].commit
    if type(commit) ~= "string" or #commit ~= 40 or not commit:match("^%x+$") then
      health.error("editor-lock.json: " .. name .. text(" invalid commit", " 提交无效"))
    elseif not vim.uv.fs_stat(dir .. "/.git") then
      missing[#missing + 1] = name
    elseif git then
      local started, process = pcall(vim.system, { git, "-C", dir, "rev-parse", "HEAD" }, { text = true })
      local result = started and process:wait()
      local head = result and result.code == 0 and vim.trim(result.stdout) or "?"
      if head == commit then matched = matched + 1
      else mismatched[#mismatched + 1] = ("%s %s → %s"):format(name, head:sub(1, 8), commit:sub(1, 8)) end
    end
  end
  if #missing > 0 then
    health.error(text("Missing plugins (dotfile install nvim): ", "缺少插件（dotfile install nvim）：") .. table.concat(missing, ", "))
  end
  if #mismatched > 0 then
    health.error("HEAD → editor-lock.json (dotfile sync nvim): " .. table.concat(mismatched, ", "))
  end
  if matched == #names then
    health.ok(("editor-lock.json: %d "):format(matched) .. text("plugin revisions match", "个插件版本一致"))
  end
end

local function check_tools(health)
  local found, missing = {}, {}
  local catalog = require("editor.language.catalog")
  for name, command in pairs(catalog.commands) do
    local available = vim.fn.executable(command) == 1 or vim.fn.executable(data .. "/mason/bin/" .. command) == 1
    local list = available and found or missing
    list[#list + 1] = name
  end
  local kotlin = catalog.get("kotlin_lsp").binary() and found or missing
  kotlin[#kotlin + 1] = "kotlin_lsp"
  table.sort(found)
  table.sort(missing)
  if #found > 0 then health.info(text("LSP (PATH/Mason): ", "语言服务（PATH/Mason）：") .. table.concat(found, ", ")) end
  if #missing > 0 then
    health.info(text("Optional LSPs (:Mason): ", "按需安装语言服务（:Mason）：") .. table.concat(missing, ", "))
  end
end

local function diagnose(health)
  health.start(text("Reading editor", "代码阅读编辑器"))
  if vim.fn.has("nvim-0.12") == 1 then health.ok("Neovim " .. tostring(vim.version()))
  else health.error(text("Neovim 0.12 or newer is required.", "需要 Neovim 0.12 或更高版本。")) end
  health.info(vim.uv.os_uname().sysname .. " · TERM=" .. (vim.env.TERM or "?") .. " · data=" .. data)
  local missing = M.missing_links()
  if #missing == 0 then health.ok(text("Config: ", "配置：") .. config)
  else health.error("dotfile install nvim: " .. config .. ": " .. table.concat(missing, ", ")) end

  local function tool(label, alternatives)
    for _, executable in ipairs(alternatives) do
      local path = vim.fn.exepath(executable)
      if path ~= "" then health.ok(label .. ": " .. path); return path end
    end
    health.error(label .. ": " .. text("missing ", "找不到 ") .. table.concat(alternatives, " / "))
  end
  local git = tool(text("Repository and plugin management", "仓库与插件管理"), { "git" })
  tool(text("Project text search", "项目文本搜索"), { "rg" })
  tool(text("Search in the file tree", "文件树搜索"), { "fd", "fdfind" })
  check_plugins(health, git)
  health.start(text("Parser dependencies", "语法解析器依赖"))
  tool("curl", { "curl" })
  tool("tar", { "tar" })
  tool(text("C compiler", "C 编译器"), { "cc", "gcc", "clang" })
  local cli = vim.fn.exepath("tree-sitter")
  local version
  if cli ~= "" then
    local ok, result = pcall(function() return vim.system({ cli, "--version" }, { text = true }):wait(5000) end)
    if ok and result.code == 0 then version = vim.version.parse(result.stdout) end
  end
  if version and not vim.version.lt(version, "0.26.1") then
    health.ok("Tree-sitter CLI " .. tostring(version) .. ": " .. cli)
  else
    health.error("Tree-sitter CLI >= 0.26.1: " .. (version and tostring(version) or "missing or invalid"))
  end
  health.start(text("Optional tools", "按需工具"))
  check_tools(health)
end

function M.doctor()
  local success = true
  local function report(level)
    return function(message)
      if level == "ERROR" then success = false end
      io.stdout:write("[", level, "] ", message, "\n")
    end
  end
  diagnose({ start = report("INFO"), info = report("INFO"), ok = report("OK"),
    warn = report("WARN"), error = report("ERROR") })
  return success
end

function M.check()
  local health = vim.health
  diagnose(health)
  health.start(text("Current session", "当前会话"))
  health.info(text("Interface language: ", "界面语言：") .. locale.get())

  if package.loaded.lazy then
    local missing = {}
    for _, plugin in ipairs(require("lazy").plugins()) do
      if vim.fn.isdirectory(plugin.dir) == 0 then missing[#missing + 1] = plugin.name end
    end
    table.sort(missing)
    if #missing == 0 then health.ok(text("Editor plugins installed.", "编辑器插件已安装。"))
    else health.warn(text("Choose Install editor plugins: ", "请选择「安装编辑器插件」：") .. table.concat(missing, ", ")) end
  else
    health.info(text("Press Space twice and choose Install editor plugins to set up the workspace.",
      "连按两次空格，选择「安装编辑器插件」即可安装工作区插件。"))
  end
  health.start(text("Language services", "语言服务"))
  local clients = vim.tbl_map(function(client) return client.name end, vim.lsp.get_clients())
  health.info(#clients > 0 and table.concat(clients, ", ")
    or text("No language server attached. Open a source file and run :checkhealth vim.lsp.",
      "没有已连接的语言服务。打开源码文件后运行 :checkhealth vim.lsp。"))
  health.info(text("Manage language servers and debug adapters with :Mason. Install syntax parsers with :TSInstall.",
    "在 :Mason 管理语言服务和调试适配器，用 :TSInstall 安装语法解析器。"))
end

return M
