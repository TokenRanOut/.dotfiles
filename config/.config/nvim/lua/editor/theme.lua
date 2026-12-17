local M = {}
local text = require("editor.i18n").text
local api = vim.api
local directory = vim.fs.joinpath(vim.fn.stdpath("state"), "editor")
local preference = vim.fs.joinpath(directory, "theme")
local labels = { "Color theme", "颜色主题" }

local roles = {
  EditorAccent = "Title", EditorMuted = "Comment", EditorMatch = "MatchParen", EditorSelection = "Visual",
  EditorPickerFocus = "EditorSelection", EditorPickerDir = "EditorMuted", EditorStopped = "EditorSelection",
  EditorSurface = "NormalFloat", EditorBorder = "FloatBorder", EditorMode = "StatusLine",
  EditorModeInsert = "StatusLine", EditorModeVisual = "StatusLine", EditorTab = "TabLine",
  EditorActiveTab = "TabLineSel", EditorVisibleTab = "WinBar", EditorDockBar = "WinBar", EditorDockBarNC = "WinBarNC",
}

local plugin_groups = {
  SnacksNormal = "NormalFloat", SnacksWinBorder = "EditorBorder", SnacksWinTitle = "FloatTitle",
  SnacksPicker = "NormalFloat", SnacksPickerBorder = "EditorBorder", SnacksPickerTitle = "FloatTitle",
  SnacksPickerListCursorLine = "EditorPickerFocus", SnacksPickerMatch = "EditorMatch",
  SnacksPickerPrompt = "EditorAccent", SnacksPickerDir = "EditorPickerDir", SnacksPickerGitStatusStaged = "Added",
  SnacksInputNormal = "NormalFloat", SnacksInputBorder = "EditorBorder", SnacksInputTitle = "FloatTitle",
  BlinkCmpMenu = "NormalFloat", BlinkCmpMenuSelection = "PmenuSel", BlinkCmpMenuBorder = "EditorBorder",
  BlinkCmpDoc = "NormalFloat", BlinkCmpDocBorder = "EditorBorder", BlinkCmpSignatureHelp = "NormalFloat",
  BlinkCmpSignatureHelpBorder = "EditorBorder", BlinkCmpLabelMatch = "EditorMatch",
  TroubleNormal = "EditorSurface", TroubleNormalNC = "EditorSurface", TroublePreview = "EditorSelection",
  TroubleCount = "EditorAccent", TroubleIndent = "WinSeparator", TroubleIconDirectory = "Directory",
  AerialNormal = "EditorSurface", AerialLine = "EditorSelection", AerialGuide = "WinSeparator",
  QuickFixLine = "EditorSelection", QuickFixHeaderHard = "EditorAccent", QuickFixHeaderSoft = "EditorMuted",
  WhichKeyNormal = "NormalFloat", WhichKeyBorder = "EditorBorder", WhichKey = "EditorAccent",
  WhichKeyGroup = "Type", WhichKeyDesc = "NormalFloat",
  OverseerSUCCESS = "Added", OverseerFAILURE = "DiagnosticError", OverseerRUNNING = "EditorAccent",
  NeotestPassed = "Added", NeotestFailed = "DiagnosticError", NeotestRunning = "EditorAccent",
  NeotestSkipped = "EditorMuted", DapStoppedLine = "EditorStopped",
}

function M.plugin_highlights()
  local graphite = vim.g.colors_name == "graphite"
  if not graphite then
    for group, target in pairs(roles) do api.nvim_set_hl(0, group, { link = target }) end
  end
  for group, target in pairs(plugin_groups) do
    api.nvim_set_hl(0, group, { link = target, default = not graphite })
  end
end

local function apply(name, background)
  if type(name) ~= "string" or name == "" or name:find("[/\\|*?%[%]{}%c]") then return false end
  if (background == "light" or background == "dark") and background ~= vim.o.background then
    -- 修改 background 会重新加载当前配色；这里即将加载的是另一个主题。
    vim.g.colors_name = nil
    vim.o.background = background
  end
  return pcall(vim.cmd.colorscheme, { args = { name }, magic = { file = false, bar = false } })
end

local function save(name)
  local temp = preference .. "." .. vim.fn.getpid()
  local ok, err = pcall(function()
    vim.fn.mkdir(directory, "p")
    assert(vim.fn.writefile({ name, vim.o.background }, temp) == 0)
    assert(vim.uv.fs_rename(temp, preference))
  end)
  if not ok then
    vim.uv.fs_unlink(temp)
    vim.notify(text("Could not save the color theme: ", "无法保存颜色主题：") .. tostring(err), vim.log.levels.ERROR)
  end
  return ok
end

local function terminal_palette()
  local colors = { ansi = vim.g.terminal_ansi_colors }
  for i = 0, 15 do colors[i] = vim.g["terminal_color_" .. i] end
  -- 并非每个主题都设置终端色；下一个候选不能继承上一个预览的 ANSI 色。
  return function()
    vim.g.terminal_ansi_colors = colors.ansi
    for i = 0, 15 do vim.g["terminal_color_" .. i] = colors[i] end
  end
end

function M.setup()
  local group = api.nvim_create_augroup("EditorTheme", { clear = true })
  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function() if vim.g.colors_name ~= "graphite" then M.plugin_highlights() end end,
  })
  local ok, lines = pcall(vim.fn.readfile, preference, "", 2)
  local function load_saved()
    if ok and apply(lines[1], lines[2]) then return true end
    vim.cmd.colorscheme("graphite")
    return false
  end
  if load_saved() or not ok or not lines[1] then return end
  if vim.g.lazy_did_setup or not require("editor.plugins").available() then return end
  -- 启动时尚未进入 runtimepath 的插件主题，要等 lazy 注册 ColorSchemePre 后才能加载。
  api.nvim_create_autocmd("User", {
    group = group, pattern = "LazyDone", once = true, nested = true, callback = load_saved,
  })
end

function M.choose()
  local original, background = vim.g.colors_name, vim.o.background
  local restore_terminal = terminal_palette()
  local previewed, confirmed = original, false
  local function preview(name)
    if previewed == name and vim.g.colors_name == name then return true end
    restore_terminal()
    local ok = apply(name, background)
    previewed = ok and name or nil
    return ok
  end
  local function restore()
    if confirmed then return end
    if previewed ~= original or vim.g.colors_name ~= original or vim.o.background ~= background then
      if not apply(original or "default", background) then vim.cmd.colorscheme("graphite")
      elseif not original then vim.g.colors_name = nil end
    end
    restore_terminal()
  end
  local function confirm(name)
    if name and preview(name) then confirmed = save(name) end
  end

  local title = text(unpack(labels))
  if not (_G.Snacks and Snacks.picker) then
    return vim.ui.select(vim.fn.getcompletion("", "color"), { prompt = title }, function(name)
      confirm(name)
      restore()
    end)
  end

  -- 配色的预览对象是整个编辑器，不依赖某个布局是否显示预览窗。
  return Snacks.picker.colorschemes({
    title = title, editor_workspace_labels = labels, layout = { preset = "select", preview = false }, preview = "none",
    win = { input = { keys = { ["<Esc>"] = { "cancel", mode = { "i", "n" } } } } },
    on_change = function(picker, item)
      if not item then return end
      vim.schedule(function()
        if not picker.closed and picker:current() == item then preview(item.text) end
      end)
    end,
    confirm = function(picker, item)
      confirm(item and item.text)
      picker:close()
    end,
    on_close = function()
      -- 先让 Snacks 销毁查询框，避免主题重画与关闭中的窗口交错。
      if not confirmed then vim.schedule(restore) end
    end,
  })
end

return M
