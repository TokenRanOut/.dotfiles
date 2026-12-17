local M = {}
local text = require("editor.i18n").text
local actions = require("editor.actions")
local context = require("editor.actions.context")

local function editable(ctx)
  if vim.bo[ctx.buf].modifiable then return true end
  return false, text("Read-only buffer", "当前缓冲区为只读。")
end

function M.setup()
  local function native(id, keys, en, zh, opts)
    actions.register(vim.tbl_extend("force", {
      id = "edit." .. id, en = en, zh = zh, rhs = keys, mode = "n", shortcut = keys, category = "edit",
    }, opts or {}))
  end
  native("select_all", "ggVG", "Select all text", "全选文本", { keywords = "select entire buffer 选择全部 全部选中" })
  native("copy_line", "yy", "Copy current line", "复制当前行", { keywords = "yank copy line" })
  native("copy_selection", "y", "Copy selected text", "复制选中的文本", { mode = "x", keywords = "yank selection 复制选区" })
  native("cut_line", "dd", "Cut current line", "剪切当前行", { when = editable })
  native("cut_selection", "d", "Cut selected text", "剪切选中的文本",
    { mode = "x", when = editable, keywords = "剪切选区" })
  native("paste_after", "p", "Paste after cursor", "粘贴到光标之后", { when = editable })
  native("paste_before", "P", "Paste before cursor", "粘贴到光标之前", { when = editable })
  native("paste_selection", "p", "Paste over selection", "用寄存器内容替换选区",
    { mode = "x", when = editable, keywords = "paste selection 粘贴到选区" })
  actions.register({
    id = "edit.copy_clipboard", en = "Copy to system clipboard", zh = "复制到系统剪贴板", mode = "x", category = "edit",
    run = function(ctx) context.replay("y", vim.tbl_extend("force", ctx, { register = "+" }), false) end,
  })
  actions.register({
    id = "edit.paste_clipboard", en = "Paste from system clipboard", zh = "粘贴系统剪贴板内容",
    when = editable, category = "edit",
    run = function(ctx) context.replay("P", vim.tbl_extend("force", ctx, { register = "+" }), false) end,
  })
end

return M
