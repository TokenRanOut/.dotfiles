local M = {}
local api = vim.api
local text = require("editor.i18n").text
local supports = require("editor.analysis").supports

local function executable(name)
  return function()
    if vim.fn.executable(name) == 1 then return true end
    return false, text("Executable not found: ", "找不到可执行文件：") .. name
  end
end

local function worktree(path)
  if vim.fn.executable("git") == 1 and vim.fs.root(path, ".git") then return true end
  return false, text("Git and a working tree are required.", "需要 Git 和工作树。")
end

local function repository(ctx)
  return worktree(vim.fn.getcwd(ctx.win))
end

local function git_file(ctx)
  local path = api.nvim_buf_get_name(ctx.buf)
  if vim.bo[ctx.buf].buftype == "" and vim.fn.filereadable(path) == 1 then return worktree(vim.fs.dirname(path)) end
  return false, text("Select a file in a Git working tree.", "请先选择 Git 工作树中的文件。")
end

local function github(ctx)
  if vim.fn.executable("gh") == 1 then return repository(ctx) end
  return false, text("GitHub CLI (gh) is required.", "需要 GitHub CLI（gh）。")
end

local function editable(ctx)
  return vim.bo[ctx.buf].modifiable, text("Select an editable buffer.", "请先选择可编辑的缓冲区。")
end

local function spelling(ctx)
  if vim.bo[ctx.buf].modifiable and vim.bo[ctx.buf].spelllang ~= "" and api.nvim_win_call(ctx.win, function()
    local col = api.nvim_win_get_cursor(0)[2]
    return vim.fn.match(api.nvim_get_current_line(), [[\k]], col) == col
  end) then return true end
  return false, text("Choose a word in editable text with a spelling language set.", "请在已设置拼写语言的可编辑文本中选择一个单词。")
end

local function locations(ctx)
  return vim.fn.getloclist(ctx.win, { size = 0 }).size > 0, text("This window's location list is empty.", "本窗的位置列表为空。")
end

local function quickfix()
  return vim.fn.getqflist({ size = 0 }).size > 0, text("The quickfix list is empty.", "quickfix 列表为空。")
end

local function notifications()
  return (Snacks.config.notifier or {}).enabled or package.loaded["snacks.notifier"] ~= nil,
    text("Snacks notification history is not enabled.", "Snacks 通知历史未启用。")
end

-- 只登记有独立用途的来源；每个条目对应锁定版本的一个公开 source。
local sources = {
  autocmds = { "Find autocommands", "查找自动命令" },
  cliphist = { "Search clipboard history (cliphist)", "查找剪贴板历史（cliphist）", executable("cliphist") },
  command_history = { "Search Ex command history", "查找 Ex 命令历史" },
  commands = { "Browse Ex commands", "浏览 Ex 命令" },
  diagnostics = { "Find diagnostics in the working directory", "查找工作目录中的诊断问题" },
  diagnostics_buffer = { "Find diagnostics in this buffer", "查找当前缓冲区中的诊断问题" },
  gh_issue = { "Find GitHub issues", "查找 GitHub 议题", github, "问题 工单" },
  gh_pr = { "Find GitHub pull requests", "查找 GitHub 拉取请求", github, "PR 合并请求" },
  git_branches = { "Choose a Git branch to check out", "选择要切换到的 Git 分支", repository },
  git_files = { "Find Git tracked files", "查找 Git 已跟踪的文件", repository },
  git_grep = { "Search text in Git tracked files", "在 Git 已跟踪的文件中搜索文本", repository },
  git_log = { "Choose a Git commit to check out", "选择要检出的 Git 提交", repository },
  git_log_file = { "Choose a commit to check out from this file's history", "从当前文件的历史中选择要检出的提交", git_file },
  git_log_line = { "Choose a commit to check out from this line's history", "从当前行的历史中选择要检出的提交", git_file },
  git_stash = { "Choose a Git stash to apply", "选择要应用的 Git 贮藏", repository },
  git_status = { "Find files by Git status", "按 Git 状态查找变更文件", repository },
  grep_buffers = { "Search text in open buffers", "在已打开的缓冲区中搜索文本", executable("rg") },
  help = { "Find Neovim help tags", "查找 Neovim 帮助标签" },
  highlights = { "Inspect highlight groups", "查看高亮组" },
  icons = { "Find an icon to insert", "查找要插入的图标", editable, "emoji 表情符号" },
  keymaps = { "Browse Neovim key mappings", "浏览 Neovim 按键映射", nil, "shortcuts 快捷键" },
  lazy = { "Find lazy.nvim plugin specifications", "查找 lazy.nvim 插件配置" },
  lines = { "Pick a line in this buffer", "在当前缓冲区中筛选文本行" },
  loclist = { "Search this window's location list", "搜索本窗的位置列表", locations },
  lsp_config = { "Browse language server configurations", "浏览语言服务器配置" },
  lsp_declarations = { "Find symbol declarations", "查找符号声明", supports("textDocument/declaration") },
  man = { "Find system manual pages", "查找系统手册页", executable("man") },
  marks = { "Find Neovim marks", "查找 Neovim 位置标记" },
  notifications = { "Search Snacks notification history", "搜索 Snacks 通知历史", notifications },
  qflist = { "Search quickfix results", "搜索 quickfix 结果", quickfix, "快速修复列表 结果列表" },
  recent = { "Find recently opened files", "查找最近打开的文件" },
  registers = { "Browse register contents", "查看寄存器内容" },
  scratch = { "Browse scratch buffers", "浏览草稿缓冲区" },
  search_history = { "Browse search history", "浏览搜索历史" },
  smart = { "Find files in buffers, recent files and the project", "从缓冲区、最近文件和项目中查找文件" },
  spelling = { "Find spelling suggestions", "查找拼写建议", spelling, "spell_suggest spellcheck 拼写纠错" },
  tags = { "Find symbols in a tags file", "在 tags 文件中查找符号", nil, "ctags 标签" },
  treesitter = { "Find Tree-sitter symbols", "查找 Tree-sitter 语法树符号" },
  undo = { "Browse undo history for current buffer", "查看当前缓冲区的撤销历史", editable },
  zoxide = { "Find project directories with zoxide", "用 zoxide 查找项目目录", executable("zoxide") },
}

function M.collect(items, ctx)
  for name, source in pairs(Snacks.picker.sources) do
    local entry = sources[name]
    if entry then
      local en, zh, when, aliases = unpack(entry, 1, 4)
      items[#items + 1] = {
        id = "snacks.picker." .. name, en = en, zh = zh, when = when,
        keywords = table.concat({ "Snacks", name, name:gsub("_", " "), source.name or "", aliases or "" }, " "),
        run = function()
          local opts = require("editor.integrations.workspace_ui").picker_options(en, zh)
          opts.show_empty, opts.auto_confirm, opts.jump = true, false, { reuse_win = false }
          if name == "loclist" then opts.qf_win = ctx.win end
          return Snacks.picker.pick(name, opts)
        end,
      }
    end
  end
end

return M
