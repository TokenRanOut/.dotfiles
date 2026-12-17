local M = {}
local api = vim.api
local text = require("editor.i18n").text
local context = require("editor.actions.context")

local keys = {
  { "/", "Search in current file", "在当前文件中搜索", "find text buffer 查找 文件内搜索" },
  { "n", "Next search match", "下一个搜索匹配", "repeat search 下一个匹配项" },
  { "N", "Previous search match", "上一个搜索匹配", "reverse search 上一个匹配项" },
  { "<C-o>", "Go back in jump history", "在跳转历史中后退", "Ctrl-o Ctrl+O go back 返回 上一个位置 quickfix" },
  { "<C-i>", "Go forward in jump history", "在跳转历史中前进", "Ctrl-i Ctrl+I go forward 下一个位置 quickfix" },
  { "K", "Look up documentation at cursor", "查看光标处的文档", "hover keyword 悬浮文档 查询帮助" },
}

function M.labels(name, desc)
  if name == "K" and desc == "vim.lsp.buf.hover()" then
    return "Show hover documentation", "查看悬浮文档", "LSP hover"
  end
  if desc and desc ~= "" then return end
  -- The quickfix return/forward mappings deliberately have no description.
  if type(name) == "string" and (name:lower() == "<c-o>" or name:lower() == "<c-i>") then
    for _, row in ipairs(keys) do
      if row[1]:lower() == name:lower() then return row[2], row[3], row[4] end
    end
  end
end

local function availability(key, ctx)
  if key == "/" or key == "K" then return true end
  if key == "n" or key == "N" then
    if vim.fn.getreg("/") ~= "" then return true end
    return false, text("Search for text first.", "请先搜索文本。")
  end
  local jumps, pos = unpack(vim.fn.getjumplist(ctx.win))
  if key == "<C-o>" and pos > 0 or key == "<C-i>" and pos + 1 < #jumps then return true end
  return false, text("No jump in this direction.", "跳转历史在此方向没有记录。")
end

function M.collect(items, ctx)
  if (ctx.keymode or "n") ~= "n" then return end
  local mapped = {}
  for _, m in ipairs(api.nvim_buf_get_keymap(ctx.buf, "n")) do
    mapped[m.lhsraw], mapped[m.lhsrawalt or m.lhsraw] = true, true
  end
  for _, row in ipairs(keys) do
    local key, raw = row[1], vim.keycode(row[1])
    if not mapped[raw] then
      items[#items + 1] = {
        id = "normal." .. key, en = row[2], zh = row[3], keywords = row[4], shortcut = key,
        when = function(c)
          -- A remap may implement its own history (e.g. quickfix ↔ document).
          if vim.fn.maparg(key, "n") ~= "" then return true end
          return availability(key, c)
        end,
        run = function(c)
          local map = vim.fn.maparg(key, "n", false, true)
          context.replay(map.lhsraw or raw, c)
        end,
      }
    end
  end
end

return M
