local M = {}
local api = vim.api
local i18n = require("editor.i18n")
local bindings = require("editor.bindings")
local plugins = require("editor.plugins")
local enabled = false

local function features()
  local list = {}
  for _, name in ipairs({ "reading", "language", "workspace", "git", "tools" }) do
    list[#list + 1] = require("editor.features." .. name)
  end
  return list
end

function M.root()
  return require("editor.project.context").root(0)
end

local function options()
  vim.g.mapleader, vim.g.maplocalleader = " ", "\\"
  local settings = {
    termguicolors = true, background = "dark", laststatus = 3, showtabline = 0, showmode = not plugins.available(),
    hidden = true, confirm = true, undofile = true, mouse = "a", splitright = true, splitbelow = true,
    splitkeep = "screen", number = true, relativenumber = true, numberwidth = 3, signcolumn = "yes",
    cursorline = true, cursorlineopt = "number,line", wrap = false, linebreak = true, breakindent = true,
    ignorecase = true, smartcase = true, incsearch = true, inccommand = "split", scrolloff = 4,
    sidescrolloff = 5, foldlevel = 99, foldlevelstart = 99, timeoutlen = 400, updatetime = 250,
    pumheight = 12, winborder = "rounded", sessionoptions = "buffers,curdir,folds,tabpages,winsize,localoptions",
    messagesopt = "hit-enter,history:500,progress:c",
  }
  for name, value in pairs(settings) do vim.opt[name] = value end
  vim.opt.fillchars:append({ eob = " ", vert = "│", horiz = "─" })
  vim.opt.shortmess:append("I")
  api.nvim_create_autocmd("FileType", {
    group = api.nvim_create_augroup("EditorProse", { clear = true }),
    pattern = { "markdown", "text", "gitcommit", "rst" },
    callback = function() if vim.bo.buftype == "" then vim.wo.wrap = true end end,
  })
end

local function guide()
  local name = i18n.text("editor-guide.md", "editor-guide.zh-CN.md")
  local path = api.nvim_get_runtime_file("doc/" .. name, false)[1]
  if not path then return end
  if vim.bo.buftype ~= "" or vim.wo.winfixbuf then
    local windows = api.nvim_tabpage_list_wins(0)
    table.insert(windows, 1, vim.fn.win_getid(vim.fn.winnr("#")))
    for _, win in ipairs(windows) do
      if win ~= 0 and api.nvim_win_is_valid(win) and api.nvim_win_get_config(win).relative == ""
        and vim.bo[api.nvim_win_get_buf(win)].buftype == "" and not vim.wo[win].winfixbuf then
        api.nvim_set_current_win(win)
        break
      end
    end
  end
  vim.cmd.edit({ args = { path }, magic = { file = false, bar = false } })
end

local function install(wait)
  plugins.install(features(), wait)
  if not enabled and plugins.available() then
    vim.notify(i18n.text("Restart Neovim after installation.", "插件安装完成后，请重新启动 Neovim。"))
  end
end

local function commands()
  local actions = require("editor.actions")
  actions.register({
    id = "editor.palette", en = "Command palette", zh = "命令面板", keys = "<leader><space>", mode = { "n", "x" },
    command = { name = "Editor", range = true }, run = function(ctx) actions.open(nil, ctx) end,
  })
  actions.register({
    id = "editor.install", en = "Install editor plugins", zh = "安装编辑器插件", keys = "<leader>uI",
    command = { name = "EditorInstall", bang = true }, run = function(ctx) install(ctx.ex and ctx.ex.bang or false) end,
  })
  bindings.action("Color Theme", "颜色主题", function() require("editor.theme").choose() end,
    { id = "interface.theme", keywords = "change theme colorscheme 切换主题 配色方案 更换配色" })
  bindings.map("<leader>uh", "Editor guide", "编辑器指南", guide, { id = "editor.guide", command = "EditorGuide" })
  bindings.map("<leader>uH", "Check editor health", "检查编辑器环境", "<cmd>checkhealth editor<cr>", { id = "editor.health" })
end

function M.setup()
  options()
  i18n.setup()
  bindings.setup()
  require("editor.project.context").startup_directory()
  require("editor.theme").setup()
  commands()
  require("editor.actions.mouse_menu").setup()
  require("editor.editing").setup()
  require("editor.input_source").setup()
  if not plugins.available() then
    vim.notify(i18n.text("Press Space twice and choose Install editor plugins to set up the reading tools.",
      "连按两次空格，选择「安装编辑器插件」即可安装代码阅读工具。"))
    return
  end

  local modules = features()
  if plugins.load(modules) then
    for _, feature in ipairs(modules) do feature.setup() end
    enabled = true
  end
end

return M
