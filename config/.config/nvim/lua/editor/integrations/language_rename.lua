local M = {}
local text = require("editor.i18n").text
local guarded = false

local function path(uri)
  return vim.startswith(uri, "file:") and vim.uri_to_fname(uri) or uri
end

local function resource_operations(edit)
  local operations = {}
  for _, change in ipairs(edit.documentChanges or {}) do
    if change.kind == "rename" then
      operations[#operations + 1] = text("Rename: ", "重命名：") .. path(change.oldUri) .. " → " .. path(change.newUri)
    elseif change.kind then
      local label = ({ create = text("Create", "创建"), delete = text("Delete", "删除") })[change.kind] or change.kind
      operations[#operations + 1] = label .. ": " .. path(change.uri or "")
    end
  end
  return operations
end

local function guard_file_operations()
  if guarded then return end
  -- The pinned plugin builds a text-only review, then applies unlisted resource operations.
  -- Its public on_apply runs too late; reject the complete edit at its single model-building entry point.
  local session = require("rename-preview.session")
  local build = session.build
  session.build = function(opts)
    local operations = resource_operations(opts.workspace_edit)
    if #operations == 0 then return build(opts) end
    return nil, text(
      "Nothing applied: this rename includes file operations outside the text preview. For a direct server rename, use <Space>cR.",
      "未应用任何修改：此次重命名包含文本预览无法显示的文件操作。若要由语言服务直接执行，请用 <Space>cR。"
    ) .. "\n" .. table.concat(operations, "\n")
  end
  guarded = true
end

local function configure()
  require("rename-preview").setup({
    review = true, auto_apply_no_conflicts = false,
    role_labels = {
      definition = text("definition", "定义"), declaration = text("declaration", "声明"),
      write = text("write", "写入"), read = text("read", "读取"),
      call = text("call", "调用"), reference = text("reference", "引用"),
    },
  })
end

function M.setup()
  guard_file_operations()
  configure()
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("EditorLanguageRename", { clear = true }),
    pattern = "EditorLanguageChanged", callback = configure,
  })
end

return M
