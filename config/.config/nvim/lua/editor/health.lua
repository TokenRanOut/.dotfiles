local M = {}

function M.check()
  local health, locale = vim.health, require("editor.i18n")
  local text = locale.text
  health.start(text("Reading editor", "代码阅读编辑器"))
  if vim.fn.has("nvim-0.12") == 1 then health.ok("Neovim " .. tostring(vim.version()))
  else health.error(text("Neovim 0.12 or newer is required.", "需要 Neovim 0.12 或更高版本。")) end
  health.info(text("Interface language: ", "界面语言：") .. locale.get())

  local function tool(label, alternatives)
    for _, executable in ipairs(alternatives) do
      local path = vim.fn.exepath(executable)
      if path ~= "" then health.ok(label .. ": " .. path); return end
    end
    health.warn(label .. ": " .. text("missing ", "找不到 ") .. table.concat(alternatives, " / "))
  end
  tool(text("Repository and plugin management", "仓库与插件管理"), { "git" })
  tool(text("Project text search", "项目文本搜索"), { "rg" })
  tool(text("Search in the file tree", "文件树搜索"), { "fd", "fdfind" })
  tool(text("Install language parsers", "安装语法解析器"), { "tree-sitter" })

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
