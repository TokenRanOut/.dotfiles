local M = {}
local api = vim.api
local analysis = require("editor.analysis")
local text = require("editor.i18n").text
local active

function M.available(ctx)
  if analysis.available("super_declarations", ctx) then return true end
  return false, text("No language server supports super declarations for this file.", "当前文件的语言服务尚未提供上级声明查询。")
end

local function current(context)
  return api.nvim_win_is_valid(context.win) and api.nvim_buf_is_valid(context.buf)
    and api.nvim_get_current_win() == context.win and api.nvim_get_current_buf() == context.buf
    and api.nvim_buf_get_changedtick(context.buf) == context.changedtick
    and vim.deep_equal(api.nvim_win_get_cursor(context.win), context.cursor) and api.nvim_get_mode().mode == "n"
end

local function item(result)
  local file = result.path or vim.uri_to_fname(result.uri)
  return {
    file = file, buf = result.buf, pos = result.cursor, name = result.name, kind = result.kind,
    text = result.name .. " " .. file, comment = result.name ~= "" and result.name or nil,
    loc = result.loc, editor_target = result.target,
  }
end

local function finish(snapshot)
  if #snapshot.items > 0 then
    return require("editor.reading.picker").jump("lsp_super_declarations", {
      items = vim.tbl_map(item, snapshot.items), format = "file",
    })
  end
  if snapshot.reason then return vim.notify(snapshot.reason, vim.log.levels.WARN) end
  if snapshot.facts.queried then return vim.notify(text("No super declaration found.", "没有找到上级声明。")) end
  vim.notify(text("No type name at the cursor that this language server can query; super method lookup is unavailable.",
    "请将光标置于此语言服务可查询的类型名上；上级方法查询需要相应的后端能力。"))
end

function M.open()
  local context = require("editor.workspace").current()
  context.win = api.nvim_get_current_win()
  context.cursor = api.nvim_win_get_cursor(context.win)
  context.changedtick = api.nvim_buf_get_changedtick(context.buf)
  if active then active:cancel() end
  local operation = analysis.query({ kind = "super_declarations", context = context })
  active = operation
  operation:subscribe(function(snapshot)
    if snapshot.phase == "cancelled" then
      if active == operation then active = nil end
    elseif snapshot.phase == "completed" then
      vim.schedule(function()
        if active ~= operation then return end
        active = nil
        if current(context) then finish(snapshot) end
      end)
    end
  end)
  return operation
end

return M
