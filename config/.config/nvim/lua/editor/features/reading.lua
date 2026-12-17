local picker = require("editor.reading.picker")
local panels = require("editor.reading.panels")
local supers = require("editor.reading.super_declarations")
local supports = require("editor.analysis").supports
local actions = require("editor.actions")

local M = {
  plugins = {
    { "folke/snacks.nvim", tag = "v2.31.0", lazy = false, priority = 1000, opts = picker.options },
    { "folke/trouble.nvim", commit = "20189f0e0cb87c543f1948d62e9d09169d1b2dcb", cmd = "Trouble",
      opts = panels.trouble_options },
    { "stevearc/quicker.nvim", tag = "v1.5.1", ft = "qf", opts = panels.quicker_options },
    { "stevearc/aerial.nvim", tag = "v4.0.0", cmd = { "AerialOpen", "AerialToggle", "AerialInfo" },
      opts = function() return require("editor.integrations.analysis_outline").options(panels.aerial_options()) end },
  },
}

local function register(id, key, en, zh, run, opts)
  return actions.register(vim.tbl_extend("force", {
    id = "reading." .. id, keys = key, en = en, zh = zh, run = run,
  }, opts or {}))
end

local function lsp_method(method, keywords, order)
  return { keywords = keywords, when = supports(method), palette_order = order }
end

local function enhance(id, key, en, zh, method, action, order)
  local native = vim.fn.maparg(key, "n", false, true).callback
  register(id, key, en, zh, function(ctx)
    if ctx.count == 0 and supports(method)(ctx) then return action() end
    if native then return native() end
    local count = ctx.count > 0 and tostring(ctx.count) or ""
    vim.cmd.normal({ args = { count .. key }, bang = true })
  end, { palette_order = order })
end

local function register_document_symbols(buf)
  register("document_symbols", "gO", "Find document symbol", "查找当前文件符号",
    function() picker.symbols() end, { buffer = buf })
end

local function document_bindings(buf)
  local buftype = vim.bo[buf].buftype
  if buftype == "" or buftype == "nowrite" then register_document_symbols(buf) end
end

function M.setup()
  local navigation = require("editor.navigation")
  register("back", "<C-o>", "Go back in jump history", "在跳转历史中后退", navigation.back, { category = "navigate" })
  register("forward", "<C-i>", "Go forward in jump history", "在跳转历史中前进", navigation.forward, { category = "navigate" })
  register("files", "<leader>f", "Open file", "快速打开文件", picker.files, { palette_order = 3 })
  register("explorer", "<leader>e", "Focus file explorer", "查看文件树", panels.explorer)
  register("toggle_explorer", "<leader>we", "Toggle file explorer", "显示或隐藏文件树", panels.toggle_explorer)
  register("outline", nil, "Toggle document outline", "显示或隐藏文件大纲", panels.outline)
  register("buffers", "<leader>b", "Switch open file", "切换已打开的文件", function() picker.open("buffers") end)
  register("grep", "<leader>/", "Find project text (literal)", "按字面搜索项目文本", function() picker.grep() end,
    { palette_order = 1, keywords = "grep full text search code in project 全文搜索 搜代码 搜索代码" })
  register("grep_word", "<leader>.", "Find word or selection in project", "在项目中查找光标词或选中文本", picker.grep_word,
    { mode = { "n", "x" }, palette_order = 2, keywords = "grep visual 选区" })
  register("workspace_symbols", "<leader>s", "Find workspace symbol", "查找工作区符号",
    function() picker.open("lsp_workspace_symbols") end,
    { when = require("editor.reading.analysis_results").available, palette_order = 5,
      keywords = "project symbols find class function 查找类名 查找函数名 项目符号" })
  register("problems", "<leader>x", "Show problems", "查看诊断问题", panels.problems)
  register("jumps", "<leader>j", "Search jump list", "筛选跳转历史", function() picker.open("jumps") end)

  enhance("definition", "gd", "Go to definition", "转到定义", "textDocument/definition",
    function() picker.jump("lsp_definitions") end, 4)
  register("super", "g[", "Go to super declaration", "跳到上级声明", supers.open, {
    when = supers.available, keywords = "supertype superclass super method implements extends 上级方法 父类 接口 继承",
  })
  register("peek", "<leader>cp", "Peek definition", "原地预览定义", picker.peek, lsp_method("textDocument/definition"))
  enhance("implementation", "gri", "Go to implementation", "转到实现", "textDocument/implementation",
    function() picker.jump("lsp_implementations") end)
  enhance("type_definition", "grt", "Go to type definition", "转到类型定义", "textDocument/typeDefinition",
    function() picker.jump("lsp_type_definitions") end)
  enhance("references", "grr", "Find references", "查找引用", "textDocument/references",
    function() picker.open("lsp_references") end, 6)
  register("incoming_calls", "<leader>i", "Find incoming calls", "查找调用方", function() picker.open("lsp_incoming_calls") end,
    lsp_method("textDocument/prepareCallHierarchy", "call hierarchy callers 谁调用它 调用层级"))
  register("outgoing_calls", "<leader>o", "Find outgoing calls", "查找被调用方", function() picker.open("lsp_outgoing_calls") end,
    lsp_method("textDocument/prepareCallHierarchy", "call hierarchy callees 它调用了谁 调用层级"))
  register_document_symbols()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("EditorReadingDocuments", { clear = true }),
    callback = function(event) document_bindings(event.buf) end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do document_bindings(buf) end

  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("EditorReadingLanguage", { clear = true }),
    pattern = "EditorLanguageChanged", callback = picker.language_changed,
  })
end

return M
