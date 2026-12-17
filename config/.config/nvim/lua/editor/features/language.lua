local M = {}
local api = vim.api
local text = require("editor.i18n").text

local kind_zh = {
  Text = "文本", Method = "方法", Function = "函数", Constructor = "构造函数",
  Field = "字段", Variable = "变量", Property = "属性", Class = "类", Interface = "接口",
  Struct = "结构体", Module = "模块", Unit = "单位", Value = "值", Enum = "枚举", EnumMember = "枚举成员",
  Keyword = "关键字", Constant = "常量", Snippet = "代码片段", Color = "颜色", File = "文件",
  Reference = "引用", Folder = "目录", Event = "事件", Operator = "运算符", TypeParameter = "类型参数",
}
local prettier = { "prettierd", "prettier", stop_after_first = true }

M.plugins = {
  {
    "saghen/blink.cmp", version = "v1.10.2", lazy = false,
    dependencies = { { "rafamadriz/friendly-snippets", commit = "7a1c9f7897a4eb078b157a04c7af81e5869215b1" } },
    opts = {
      enabled = function() return vim.bo.buftype == "" end,
      fuzzy = { implementation = "lua" },
      keymap = {
        preset = "none",
        ["<C-n>"] = { "select_next", "show" }, ["<C-p>"] = { "select_prev", "show" },
        ["<C-y>"] = { "select_and_accept", "fallback" }, ["<C-e>"] = { "hide", "fallback" },
        ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
        ["<Tab>"] = { "snippet_forward", "fallback" }, ["<S-Tab>"] = { "snippet_backward", "fallback" },
      },
      completion = {
        menu = { draw = {
          columns = { { "label", "label_description", gap = 1 }, { "kind" } },
          components = { kind = { text = function(ctx) return text(ctx.kind, kind_zh[ctx.kind] or "其他") end } },
        } },
        list = { selection = { preselect = false, auto_insert = false } },
        accept = { auto_brackets = { blocked_filetypes = { "java", "kotlin" } } },
        documentation = { auto_show = true, auto_show_delay_ms = 300 },
      },
      signature = { enabled = true },
      cmdline = {
        enabled = true,
        completion = {
          menu = { auto_show = function() return vim.fn.getcmdtype() == ":" end },
          list = { selection = { preselect = false, auto_insert = true } },
          ghost_text = { enabled = false },
        },
      },
      term = { enabled = false },
    },
  },
  { "mason-org/mason.nvim", lazy = false, opts = { PATH = "append" } },
  {
    "neovim/nvim-lspconfig", version = "v2.13.0", lazy = false,
    dependencies = { "mason-org/mason.nvim", "saghen/blink.cmp" },
    config = function() require("editor.analysis").setup() end,
  },
  { "nvim-treesitter/nvim-treesitter", branch = "main", lazy = false, build = ":TSUpdate" },
  {
    "AlexandrosAlexiou/intellij-server.nvim", commit = "d4d4b3fa660ae298aa8961a2b6976ce7b7a2383f", lazy = true,
    dependencies = { "mfussenegger/nvim-dap" },
    cmd = { "IntellijServerInstall", "IntellijServerVersion", "IntellijServerLicense", "IntellijServerRun", "IntellijServerTest" },
    main = "intellij-server",
    opts = function() return require("editor.language.adapter").intellij_options() end,
  },
  { "mfussenegger/nvim-jdtls", lazy = true },
  {
    "stevearc/conform.nvim", lazy = true, cmd = "ConformInfo",
    opts = {
      default_format_opts = { lsp_format = "fallback", timeout_ms = 3000 },
      formatters_by_ft = {
        lua = { "stylua" }, go = { "gofmt" }, rust = { "rustfmt" }, sh = { "shfmt" }, bash = { "shfmt" },
        c = { "clang-format" }, cpp = { "clang-format" }, objc = { "clang-format" }, objcpp = { "clang-format" },
        python = { "ruff_format", "black", stop_after_first = true },
        java = { "google-java-format", lsp_format = "prefer" }, kotlin = { "ktlint", lsp_format = "prefer" },
        javascript = prettier, javascriptreact = prettier, typescript = prettier, typescriptreact = prettier,
        html = prettier, css = prettier, json = prettier, jsonc = prettier, yaml = prettier, markdown = prettier,
        toml = { "taplo" },
      },
    },
  },
  {
    "smjonas/live-command.nvim", commit = "fc8c36d7e5b96945fbc52af7029facc317a47377",
    lazy = false, main = "live-command", opts = {},
  },
  {
    "willothy/rename-preview.nvim", commit = "cd3e0b45096b5a742d2dfdb81e67d4b45756d132",
    lazy = true, cmd = "RenamePreview",
    config = function() require("editor.integrations.language_rename").setup() end,
  },
}

local function treesitter(buf)
  if vim.bo[buf].buftype ~= "" then return end
  local lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype)
  if not lang or not vim.treesitter.language.add(lang) then return end
  local ok, query = pcall(vim.treesitter.query.get, lang, "highlights")
  if ok and query then vim.treesitter.start(buf, lang) end
  ok, query = pcall(vim.treesitter.query.get, lang, "folds")
  if ok and query then
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      local opts = vim.wo[win][0]
      local expr = "v:lua.vim.treesitter.foldexpr()"
      if not opts.diff and (opts.foldexpr ~= expr or opts.foldmethod ~= "expr") then
        opts.foldexpr, opts.foldmethod = expr, "expr"
      end
    end
  end
end

local function code_action(kind)
  return function()
    vim.lsp.buf.code_action(kind and { context = { only = { kind } } } or nil)
  end
end

local function extract_refactoring()
  vim.lsp.buf.code_action({
    context = { only = { "refactor" } },
    filter = function(action)
      if vim.startswith(action.kind or "", "refactor.extract") then return true end
      -- clangd reports "Extract to function" under the general refactor kind.
      local title = action.title:lower()
      return (action.kind == "refactor" or not action.kind)
        and (title:find("extract", 1, true) ~= nil or title:find("提取", 1, true) ~= nil)
    end,
  })
end

local function format_preview_command()
  if vim.o.inccommand ~= "" then return ":<C-U>Preview EditorFormat" end
  vim.notify(text("Enable formatting previews with :set inccommand=split.", "使用 :set inccommand=split 启用格式化预览。"))
  return ""
end

function M.setup()
  local function map(key, en, zh, action, opts)
    opts = opts or {}
    local supported = opts.when
    opts.when = function(ctx)
      if not vim.bo[ctx.buf].modifiable then return false, text("Read-only view", "只读视图") end
      if supported then return supported(ctx) end
      return true
    end
    require("editor.bindings").map(key, en, zh, action, opts)
  end
  vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
  local function switch_server() require("editor.language.switcher").open() end
  require("editor.bindings").action("Switch language server", "切换语言服务", switch_server,
    { id = "analysis.select_backend", command = "EditorSwitchLanguageServer", keywords = "LSP backend Mason IntelliJ" })
  local supports = require("editor.analysis").supports
  local rename, refactor = supports("textDocument/rename"), supports("textDocument/codeAction")
  map("<leader>cr", "Preview symbol rename", "预览符号重命名", function()
    require("rename-preview").rename()
  end, { id = "language.rename.preview", when = rename })
  map("<leader>cR", "Rename with language server (no preview)", "用语言服务直接重命名",
    function() vim.lsp.buf.rename() end, { id = "language.rename", when = rename })
  map("<leader>cf", "Preview formatting (Enter to apply, Esc to cancel)", "预览格式化（回车应用，Esc 取消）",
    format_preview_command, { id = "language.format.preview", expr = true, silent = false })
  map("<leader>cF", "Format buffer directly", "直接格式化文件", function() require("conform").format({ async = false }) end,
    { id = "language.format", command = "EditorFormat" })
  map("<leader>ca", "Code actions", "代码操作", code_action(),
    { id = "language.code_action", mode = { "n", "x" }, when = refactor })
  map("<leader>co", "Organize imports", "整理导入", code_action("source.organizeImports"),
    { id = "language.imports.organize", when = refactor })
  map("<leader>ce", "Extract refactoring", "提取重构", extract_refactoring,
    { id = "language.refactor.extract", mode = { "n", "x" }, when = refactor,
      keywords = "extract method function variable 提取方法 提取函数 提取变量" })

  local group = api.nvim_create_augroup("EditorLanguageTreesitter", { clear = true })
  api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
    group = group, callback = function(ev) treesitter(ev.buf) end,
  })
  for _, win in ipairs(api.nvim_list_wins()) do treesitter(api.nvim_win_get_buf(win)) end
end

return M
