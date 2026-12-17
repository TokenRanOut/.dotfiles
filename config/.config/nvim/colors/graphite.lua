vim.o.background = "dark"
vim.cmd("highlight clear")
vim.g.colors_name = "graphite"

local c = require("editor.palette")
local groups = {
  Normal = { fg = c.text, bg = c.paper }, NormalNC = { link = "Normal" },
  NormalFloat = { fg = c.text, bg = c.surface }, FloatBorder = { fg = c.border, bg = c.surface },
  FloatTitle = { fg = c.blue, bg = c.surface, bold = true }, FloatFooter = { fg = c.muted, bg = c.surface },
  EditorAccent = { fg = c.blue, bold = true }, EditorMuted = { fg = c.muted },
  EditorMatch = { fg = "#AECFF1", bold = true, underline = true },
  EditorSelection = { bg = c.selected, fg = c.text }, EditorSurface = { fg = c.text, bg = c.surface },
  EditorPickerFocus = { fg = c.text, bg = c.focus, bold = true },
  EditorPickerDir = { fg = c.detail }, EditorStopped = { bg = "#514229", bold = true },
  EditorBorder = { link = "FloatBorder" }, EditorMode = { fg = c.paper, bg = c.blue, bold = true },
  EditorModeInsert = { fg = c.paper, bg = c.green, bold = true },
  EditorModeVisual = { fg = c.paper, bg = c.violet, bold = true },
  EditorTab = { fg = c.muted, bg = c.surface }, EditorActiveTab = { fg = c.blue, bg = c.selected, bold = true },
  EditorVisibleTab = { fg = c.text, bg = c.bar },
  EditorDockBar = { fg = c.blue, bg = c.bar, bold = true }, EditorDockBarNC = { fg = c.muted, bg = c.bar },
  StatusLine = { fg = c.text, bg = c.bar }, StatusLineNC = { fg = c.muted, bg = c.bar },
  WinBar = { link = "EditorTab" }, WinBarNC = { link = "EditorTab" }, WinSeparator = { fg = c.line },
  CursorLine = { bg = c.cursor }, CursorLineNr = { fg = c.blue, bold = true }, LineNr = { fg = "#87909C" },
  SignColumn = { fg = c.muted }, FoldColumn = { link = "LineNr" }, Folded = { fg = c.muted, bg = c.surface },
  NonText = { fg = c.line }, EndOfBuffer = { fg = c.paper }, Whitespace = { fg = c.line },
  Visual = { bg = c.selected }, Search = { bg = "#514735", fg = c.text },
  CurSearch = { fg = c.paper, bg = c.amber }, IncSearch = { link = "CurSearch" },
  Pmenu = { link = "NormalFloat" }, PmenuSel = { link = "EditorSelection" },
  PmenuSbar = { bg = c.bar }, PmenuThumb = { bg = c.line }, MatchParen = { fg = c.blue, bold = true, underline = true },
  Comment = { fg = c.muted, italic = true }, Identifier = { fg = c.text }, Function = { fg = c.blue },
  Constant = { fg = c.amber }, String = { fg = c.green }, Number = { link = "Constant" },
  Statement = { fg = c.violet }, Keyword = { link = "Statement" }, PreProc = { fg = c.violet },
  Type = { fg = c.aqua }, Operator = { fg = "#BDCAD6" }, Special = { fg = c.aqua }, Delimiter = { fg = "#BAC2CA" },
  Title = { fg = c.blue, bold = true }, Directory = { fg = c.blue }, Underlined = { underline = true },
  DiagnosticError = { fg = c.red }, DiagnosticWarn = { fg = c.amber },
  DiagnosticInfo = { fg = c.blue }, DiagnosticHint = { fg = c.aqua },
  DiagnosticUnderlineError = { undercurl = true, sp = c.red }, DiagnosticUnderlineWarn = { undercurl = true, sp = c.amber },
  ErrorMsg = { fg = c.red, bold = true }, WarningMsg = { fg = c.amber },
  DiffAdd = { bg = "#2B3D33" }, DiffChange = { bg = "#303E50" }, DiffDelete = { bg = "#443236" },
  DiffText = { bg = "#40556C", bold = true }, Added = { fg = c.green }, Changed = { fg = c.blue },
  Removed = { fg = c.red }, GitSignsAdd = { link = "Added" }, GitSignsChange = { link = "Changed" },
  GitSignsDelete = { link = "Removed" }, LspReferenceText = { bg = "#284342" },
  LspReferenceRead = { link = "LspReferenceText" }, LspReferenceWrite = { bg = "#284342", underline = true },
  ["@variable"] = { fg = c.text }, ["@markup.heading"] = { link = "Title" },
}
for name, attrs in pairs(groups) do vim.api.nvim_set_hl(0, name, attrs) end
require("editor.theme").plugin_highlights()
for i, hex in ipairs({
  c.paper, c.red, c.green, c.amber, c.blue, c.violet, c.aqua, c.text,
  c.muted, "#FFABAB", "#BAD9B9", "#F3D6A3", "#AECFF1", "#D8C6ED", "#AFDADA", "#F4F1EA",
}) do vim.g["terminal_color_" .. (i - 1)] = hex end
