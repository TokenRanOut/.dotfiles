local M = {}
local text = require("editor.i18n").text
local api = vim.api

M.tool_filetypes = {
  "aerial", "checkhealth", "codediff-explorer", "codediff-history", "dap-repl", "dap-view", "dap-view-term",
  "intellij-build-log",
  "lazy", "mason", "neotest-summary", "neotest-output-panel", "OverseerList", "OverseerOutput", "qf", "snacks_dashboard", "snacks_explorer",
  "snacks_input", "snacks_layout_box", "snacks_picker_input", "snacks_picker_list", "snacks_picker_preview", "snacks_terminal",
  "trouble", "which-key",
}

local function theme_highlights()
  -- 终端主题可以不给 Normal 指定 RGB；此时沿用 Neovim 对应明暗背景的默认色。
  local dark, light = "#14161b", "#e0e2ea"
  local normal = vim.o.background == "dark" and { fg = light, bg = dark } or { fg = dark, bg = light }
  local function highlight(name, fallback)
    local hl = api.nvim_get_hl(0, { name = name, link = false })
    local fg = hl.fg and ("#%06x"):format(hl.fg)
    local bg = hl.bg and ("#%06x"):format(hl.bg)
    if hl.reverse or hl.standout then return { fg = bg or normal.bg, bg = fg or normal.fg } end
    fallback = fallback or normal
    return { fg = fg or fallback.fg, bg = bg or fallback.bg }
  end
  normal = highlight("Normal")
  return highlight
end

local function bufferline_colors()
  local hl = theme_highlights()
  local graphite = vim.g.colors_name == "graphite"
  local tab = hl(graphite and "EditorTab" or "TabLine", hl("StatusLineNC"))
  local active = hl(graphite and "EditorActiveTab" or "TabLineSel", hl("Visual"))
  return {
    fill_bg = graphite and tab.bg or hl("TabLineFill", tab).bg, inactive_bg = tab.bg, active_bg = active.bg,
    inactive_fg = tab.fg, active_fg = active.fg, muted_fg = hl("Comment", tab).fg, modified_fg = hl("DiagnosticWarn").fg,
  }
end

function M.bufferline_options()
  local colors = bufferline_colors()
  -- 在插件自己的 ColorScheme 回调重画每窗标签之前，更新传给 setup 的颜色表。
  api.nvim_create_autocmd("ColorScheme", {
    group = api.nvim_create_augroup("EditorWorkspaceBufferline", { clear = true }),
    callback = function() for key, color in pairs(bufferline_colors()) do colors[key] = color end end,
  })
  return {
    keys = false, render_target = "winbar", colors = colors,
    exclude_filetypes = vim.iter(M.tool_filetypes):fold({}, function(types, ft) types[ft] = true; return types end),
  }
end

function M.picker_options(en, zh)
  return {
    editor_workspace_labels = { en, zh },
    config = function(opts) opts.title = text(unpack(opts.editor_workspace_labels)) end,
  }
end

function M.project_status(project, status)
  local lines = { text("Session: ", "会话：") .. project.session_directory }
  if project.worktree then lines[#lines + 1] = text("Worktree: ", "工作树：") .. project.worktree end
  if project.build_root then lines[#lines + 1] = text("Build root: ", "构建根：") .. project.build_root end
  if status.discovering then
    lines[#lines + 1] = text("Scanning project…", "正在扫描项目…")
  elseif project.discovery then
    lines[#lines + 1] = text("Discovered roots: ", "已发现的项目根：") .. #project.discovery.roots
  end
  local backend = status.selection.name
  if backend then lines[#lines + 1] = text("Selected backend: ", "选用后端：") .. backend end
  lines[#lines + 1] = text("Language servers: %d initialized, %d starting", "语言服务：%d 个已初始化，%d 个启动中")
    :format(status.ready, status.starting)
  if status.preparing then lines[#lines + 1] = text("Preparing language services…", "正在准备语言服务…") end
  if status.reason then lines[#lines + 1] = status.reason end
  vim.notify(table.concat(lines, "\n"))
end

local modes = {
  NORMAL = "普通", INSERT = "插入", VISUAL = "可视", ["V-LINE"] = "行可视", ["V-BLOCK"] = "块可视",
  SELECT = "选择", ["S-LINE"] = "行选择", ["S-BLOCK"] = "块选择", REPLACE = "替换", ["V-REPLACE"] = "虚拟替换",
  COMMAND = "命令", EX = "Ex", TERMINAL = "终端", SHELL = "Shell", CONFIRM = "确认", MORE = "更多",
  ["O-PENDING"] = "等待动作",
}

local function statusline_theme()
  local hl = theme_highlights()
  local paper = hl("Normal").bg
  local function badge(group)
    return { a = { fg = paper, bg = hl(group).fg, gui = "bold" } }
  end
  local graphite = vim.g.colors_name == "graphite"
  local theme = {
    normal = badge("Function"), insert = badge("String"), visual = badge("Statement"),
    replace = badge("DiagnosticError"), command = badge("DiagnosticWarn"), terminal = badge("Type"),
    inactive = { c = hl(graphite and "EditorTab" or "StatusLineNC") },
  }
  theme.normal.b = hl(graphite and "EditorSelection" or "TabLine", hl("StatusLineNC"))
  theme.normal.c = hl("StatusLine")
  return theme
end

local panel_names = {
  aerial = { "Outline", "文件大纲" }, qf = { "Results", "结果" }, trouble = { "Problems", "问题" },
  OverseerList = { "Tasks", "任务" }, OverseerOutput = { "Task output", "任务输出" },
  ["dap-view"] = { "Debugger", "调试器" }, ["dap-view-term"] = { "Debug console", "调试控制台" },
  ["neotest-summary"] = { "Tests", "测试" }, ["neotest-output-panel"] = { "Test output", "测试输出" },
  ["intellij-build-log"] = { "IntelliJ build log", "IntelliJ 构建日志" },
  ["codediff-explorer"] = { "Git changes", "Git 变更" }, ["codediff-history"] = { "Git history", "Git 提交历史" },
  snacks_terminal = { "Terminal", "终端" }, checkhealth = { "Health", "环境检查" },
  ["dap-repl"] = { "Debug console", "调试控制台" },
}

local function focused_picker()
  if not vim.startswith(vim.bo.filetype, "snacks_picker_") or not _G.Snacks then return end
  for _, picker in ipairs(Snacks.picker.get()) do
    if picker:is_focused() then return picker end
  end
end

local function panel_name()
  local ft = vim.bo.filetype
  if vim.startswith(ft, "snacks_picker_") then
    local picker = focused_picker()
    if picker and picker.opts.source == "explorer" then return text("Files", "文件树") end
    return picker and picker.title or text("Picker", "选择器")
  end
  if panel_names[ft] then return text(unpack(panel_names[ft])) end
end

local function panel()
  local ft = vim.bo.filetype
  return panel_names[ft] ~= nil or vim.startswith(ft, "snacks_picker_")
end

local function reviewing()
  return vim.t.editor_workspace_review and not panel()
end

local function editing()
  return not vim.t.editor_workspace_review and not panel()
end

local function changes()
  if reviewing() then return require("editor.integrations.git_review").status() or "" end
  return require("editor.git.markers").status()
end

-- Only advertise shortcuts installed in the focused buffer and mode.
local function page_hints()
  local ft, mode = vim.bo.filetype, api.nvim_get_mode().mode
  local picker = focused_picker()
  local diff = reviewing()
  if not diff and not picker and not panel_names[ft] then return "" end
  if mode ~= "n" and not (picker and mode == "i") then return "" end

  local parts = {}
  local function mapped(key)
    return vim.fn.maparg(key, mode, false, true).buffer == 1
  end
  local function hint(key, label, en, zh)
    if mapped(key) then parts[#parts + 1] = label .. " " .. text(en, zh) end
  end
  if diff then
    if mapped("[c") and mapped("]c") then parts[#parts + 1] = text("[c ]c Hunks", "[c ]c 改动") end
    if vim.o.columns >= 120 and mapped("[f") and mapped("]f") then
      parts[#parts + 1] = text("[f ]f Files", "[f ]f 文件")
    end
    hint("q", "q", "Exit", "退出")
  elseif picker and picker.opts.source ~= "explorer" then
    hint("<CR>", "Enter", "Select", "选择")
    local title = picker.opts.editor_reading_title
    if title and title ~= "select" and title ~= "editor_actions" then
      hint("<C-v>", "Ctrl-v", "Split", "分屏")
      hint("<C-q>", "Ctrl-q", "Keep", "保留")
    end
    hint("<Esc>", "Esc", "Cancel", "取消")
    return table.concat(parts, "  ")
  else
    if ft == "neotest-summary" then
      hint("r", "r", "Run", "运行")
      hint("o", "o", "Output", "输出")
    elseif ft == "OverseerList" then
      hint("<CR>", "Enter", "Actions", "操作")
      hint("o", "o", "Output", "输出")
      if vim.o.columns >= 100 then hint("<Space>tR", "Space tR", "Restart", "重跑") end
    elseif ft == "dap-view" then
      hint("T", "T", "Stack", "调用栈")
      hint("S", "S", "Variables", "变量")
    elseif picker or ft == "aerial" or ft == "trouble" or ft == "qf" or ft:match("^codediff%-") then
      hint("<CR>", "Enter", "Open", "打开")
      if picker then hint("a", "a", "Create", "新建") end
      if ft == "aerial" or ft == "trouble" then hint("p", "p", "Preview", "预览") end
      if vim.o.columns >= 100 then hint("<Space>wv", "Space wv", "Split", "分屏") end
    end
    if mapped("q") then parts[#parts + 1] = text("q Close", "q 关闭")
    else hint("<Space>wh", "Space wh", "Hide", "隐藏") end
  end
  if mode == "n" then parts[#parts + 1] = text("Space ? Help", "Space ? 帮助") end
  return table.concat(parts, "  ")
end

local function format_filename(filename)
  local uri = api.nvim_buf_get_name(0)
  if not vim.startswith(uri, "jdt://contents/") then return filename end

  local path, handle = uri:match("^([^?]+)%??(.*)$")
  -- The source path may name the outer class; the JDT handle identifies the nested class.
  local class = vim.uri_decode(handle):match("%(([^()/]+)%.class$")
  local name = class or vim.uri_decode(path:match("([^/]+)$") or ""):gsub("%.java$", ""):gsub("%.class$", "")
  name = name:gsub("%$", "."):gsub("%%", "%%%%")
  name = name .. text(vim.o.columns >= 86 and " · Dependency" or " · Dep", " · 依赖")
  if vim.bo.modified then name = name .. " ●" end
  if not vim.bo.modifiable or vim.bo.readonly then name = name .. " [-]" end
  return name
end

local function statusline_options()
  local function wide() return vim.o.columns >= 86 and editing() end
  return {
    options = { theme = statusline_theme(), globalstatus = true, icons_enabled = false, section_separators = "", component_separators = "" },
    inactive_sections = { lualine_c = { { "filename", fmt = format_filename } } },
    sections = {
      lualine_a = { { "mode", fmt = function(mode) return text(mode, modes[mode] or mode) end } },
      lualine_b = { { "branch", cond = wide } },
      lualine_c = {
        { "filename", path = 1, fmt = format_filename, cond = editing,
          symbols = { modified = "●", readonly = "[-]", unnamed = text("Untitled", "未命名") } },
        panel_name,
        changes,
        { "filename", cond = function() return reviewing() and vim.o.columns >= 100 end },
        { function() return text("Space Space Commands", "Space Space 命令") end,
          cond = function() return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) == "" end },
      },
      lualine_x = {
        page_hints,
        { "diagnostics", cond = editing, sources = { "nvim_diagnostic" }, sections = { "error", "warn" },
          symbols = { error = text("E:", "错:"), warn = text("W:", "警:") } },
        { "filetype", cond = function() return wide() and vim.bo.buftype == "" end },
      },
      lualine_y = { { "progress", cond = function() return vim.o.columns >= 120 and editing() end, fmt = function(value)
        return text(value, ({ Top = "顶部", Bot = "底部" })[value] or value)
      end } },
      lualine_z = { { "location", cond = function() return editing() or vim.o.columns >= 100 end } },
    },
  }
end

function M.setup_statusline()
  local lualine = require("lualine")
  local group = api.nvim_create_augroup("EditorWorkspaceStatusline", { clear = true })
  local function apply() lualine.setup(statusline_options()) end
  apply()
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = apply })
  api.nvim_create_autocmd("User", {
    group = group, pattern = "EditorLanguageChanged", callback = function()
      apply()
      if not package.loaded["snacks.picker"] then return end
      for _, picker in ipairs(Snacks.picker.get({ tab = false })) do
        if picker.opts.editor_workspace_labels then
          picker.title = text(unpack(picker.opts.editor_workspace_labels))
          picker:refresh()
        end
      end
    end,
  })
end

function M.which_key_options()
  local groups = {}
  for _, value in ipairs({
    { "c", "Code", "代码" }, { "d", "Debug", "调试" }, { "g", "Git", "Git" },
    { "m", "Bookmarks", "书签" }, { "p", "Projects", "项目" }, { "q", "Results", "结果" }, { "t", "Tasks & tests", "任务与测试" },
    { "u", "Editor settings & help", "编辑器设置与帮助" }, { "w", "Documents & windows", "文档与窗口" },
  }) do
    local en, zh = value[2], value[3]
    groups[#groups + 1] = { "<leader>" .. value[1], group = function() return text(en, zh) end }
  end
  return {
    preset = "modern", delay = 250, spec = groups, icons = { mappings = false },
    triggers = { { "<auto>", mode = { "n", "x" } } },
  }
end

return M
