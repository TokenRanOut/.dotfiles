local M = {}
local api = vim.api
local text = require("editor.i18n").text
local navigation = require("editor.navigation")
local views = require("editor.views")

function M.explorer()
  return views.show({ kind = "explorer" })
end

function M.toggle_explorer()
  return views.toggle({ kind = "explorer" }, { focus = false, hide_visible = true })
end

function M.outline()
  return views.toggle({ kind = "outline" }, { focus = false, hide_visible = true })
end

local function winbar(en, zh)
  return ("%%{v:lua.require'editor.i18n'.text('%s','%s')}"):format(en, zh)
end

function M.aerial_jump(side)
  local buf = require("aerial.util").get_source_buffer()
  if not buf then return end
  local data = require("aerial.data").get(buf)
  if not data then return end
  local row = api.nvim_win_get_cursor(0)[1]
  local index = 0
  for _, item in data:iter({ skip_hidden = true }) do
    index = index + 1
    if index == row then
      return navigation.open({
        resource = { buf = buf }, location = { cursor = { item.lnum, item.col } },
      }, navigation.capture(), { side = side })
    end
  end
end

function M.aerial_options()
  return {
    backends = { "lsp", "treesitter", "markdown", "asciidoc", "man" },
    attach_mode = "global", filter_kind = false, nerd_font = false, show_guides = true,
    ignore = { diff_windows = false },
    layout = { default_direction = "left", placement = "edge", win_opts = { winbar = winbar("Outline", "文件大纲") } },
    keymaps = {
      ["<leader>wh"] = function() views.hide({ kind = "outline" }) end,
      ["<CR>"] = function() M.aerial_jump(false) end,
      ["<leader>wv"] = function() M.aerial_jump(true) end,
    },
  }
end

function M.problems()
  return views.toggle({ kind = "diagnostics" }, { focus = false, hide_visible = true })
end

function M.problems_title()
  if api.nvim_buf_line_count(0) == 1 and vim.fn.getline(1):match("^%s*$") then
    return text("Problems · No diagnostics", "问题 · 暂无诊断")
  end
  return text("Problems", "问题")
end

local function trouble_jump(side)
  return function(view, ctx)
    if ctx.item then
      navigation.open({
        resource = { path = ctx.item.filename, buf = ctx.item.buf }, location = { cursor = ctx.item.pos },
      }, navigation.capture(), { side = side })
    elseif ctx.node then
      view:fold(ctx.node)
    end
  end
end

function M.trouble_options()
  return {
    icons = { indent = { fold_open = "▾ ", fold_closed = "▸ " }, folder_closed = "▸ ", folder_open = "▾ " },
    modes = {
      diagnostics = {
        focus = false, follow = false, auto_preview = false, open_no_results = true, warn_no_results = false,
        groups = { { "directory" }, { "filename", format = "{basename} {count}" } },
        win = { position = "bottom", wo = { winbar = "%{v:lua.require'editor.reading.panels'.problems_title()}" } },
        keys = {
          ["<leader>wh"] = function() views.hide() end,
          ["<cr>"] = trouble_jump(false), ["<leader>wv"] = trouble_jump(true),
        },
      },
    },
  }
end

local function quickfix_jump(side)
  local row = vim.fn.line(".")
  local owner = vim.fn.getloclist(0, { filewinid = 0 }).filewinid
  local list = owner ~= 0 and vim.fn.getloclist(0) or vim.fn.getqflist()
  local item = list[row]
  if not item or item.valid ~= 1 then return end
  navigation.open({
    resource = { buf = item.bufnr },
    location = { quickfix = { lnum = item.lnum, col = item.col, vcol = item.vcol, pattern = item.pattern } },
  }, navigation.capture(), { side = side })
end

local function quickfix_context_maps(buf)
  local map = require("editor.bindings").map
  local quicker = require("quicker")
  local function unmodified()
    if not vim.bo[buf].modified then return true end
    return false, text("Apply quickfix edits with :w or undo them first.", "请先用 :w 应用改动，或撤销编辑。")
  end

  map("<leader>q+", "Expand result context by two lines on each side", "结果上下文前后各展开两行", function()
    quicker.expand({ before = 2, after = 2, add_to_existing = true })
  end, { buffer = buf, nowait = true, when = unmodified })
  map("<leader>q-", "Collapse result context", "收起结果上下文", quicker.collapse,
    { buffer = buf, nowait = true, when = unmodified })
  map("<leader>wh", "Hide panel", "隐藏面板", function()
    if vim.fn.getwininfo(api.nvim_get_current_win())[1].loclist == 1 then vim.cmd.lclose() else views.hide() end
  end, { buffer = buf, when = unmodified })
end

function M.quicker_options()
  return {
    on_qf = quickfix_context_maps,
    edit = { enabled = true, autosave = false },
    type_icons = { E = "E ", W = "W ", I = "I ", N = "N ", H = "H " },
    opts = { winbar = "%<%{get(w:, 'quickfix_title', '')}%=" ..
      winbar("Space q+ More context  q- Collapse  :w Apply edits", "Space q+ 展开上下文  q- 收起  :w 应用编辑") },
    keys = {
      { "<CR>", function() quickfix_jump(false) end }, { "<2-LeftMouse>", function() quickfix_jump(false) end },
      { "<leader>wv", function() quickfix_jump(true) end },
    },
  }
end

return M
