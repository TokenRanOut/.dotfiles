local M = {}
local api = vim.api
local text = require("editor.i18n").text
local visual = { v = true, V = true, ["\22"] = true }

local function normal(keys)
  vim.cmd.normal({ bang = true, args = { keys } })
end

function M.capture(ex)
  local mode = api.nvim_get_mode().mode
  local range
  if ex and (ex.range or 0) > 0 then
    range = { ex.line1, ex.line2 }
    -- Ex 保留选区的方向、块选和虚拟列。
    if not visual[mode] and vim.fn.histget(":", -1):find("'<,'>", 1, true) and visual[vim.fn.visualmode()]
      and ex.line1 == vim.fn.line("'<") and ex.line2 == vim.fn.line("'>") then
      normal("gv")
      mode = api.nvim_get_mode().mode
    end
  end
  local cursor = vim.fn.getcurpos()
  local anchor = visual[mode] and vim.fn.getpos("v") or nil
  if anchor then range = { math.min(anchor[2], cursor[2]), math.max(anchor[2], cursor[2]) } end
  local keymode = visual[mode] and "x" or mode:sub(1, 1)
  local register = ex and ex.reg and ex.reg ~= "" and ex.reg or vim.v.register
  return {
    win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(), mode = mode,
    keymode = keymode, view = vim.fn.winsaveview(), cursor = cursor, anchor = anchor, range = range,
    count = ex and 0 or vim.v.count, register = register, source = ex and "command" or "editor",
    expression = register == "=" and vim.fn.getreg("=", 1) or nil,
    ex = ex or { args = "", fargs = {}, bang = false, range = 0, count = 0, reg = "", mods = "", smods = {} },
  }
end

function M.leave_visual()
  if visual[api.nvim_get_mode().mode] then normal(vim.keycode("<Esc>")) end
end

function M.valid(ctx)
  return api.nvim_win_is_valid(ctx.win) and api.nvim_win_get_buf(ctx.win) == ctx.buf
end

function M.expired()
  return text("Select the original buffer in its window first.", "请先在原窗口中选择原缓冲区。")
end

function M.restore(ctx)
  if not M.valid(ctx) then
    vim.notify(M.expired(), vim.log.levels.INFO)
    return false
  end
  api.nvim_set_current_win(ctx.win)
  M.leave_visual()
  if ctx.anchor then
    vim.fn.setpos(".", ctx.anchor)
    normal(ctx.mode)
  end
  vim.fn.winrestview(ctx.view)
  return true
end

function M.for_mode(ctx, mode)
  if mode == "x" and not ctx.anchor then
    return nil, text("Select text in Visual mode first.", "请先在可视模式中选择文本。")
  end
  if mode == "n" and ctx.anchor then
    local normal_ctx = vim.tbl_extend("force", ctx, { mode = "n", keymode = "n" })
    normal_ctx.anchor, normal_ctx.range = nil, nil
    return normal_ctx
  end
  return ctx
end

function M.reason(when, ctx)
  if not when then return end
  local ok, available, reason = pcall(when, ctx)
  if not ok then return tostring(available) end
  if not available then return reason or text("Choose an available context.", "请选择适用的上下文。") end
end

function M.execute(item, ctx)
  return require("editor.actions").execute(item, ctx)
end

function M.replay(raw, ctx, remap, synchronous)
  local register = ctx.register and ctx.register ~= '"' and '"' .. ctx.register or ""
  if ctx.register == "=" then
    if ctx.expression then vim.fn.setreg("=", ctx.expression) end
    register = '"=\r'
  end
  local count = ctx.count and ctx.count > 0 and tostring(ctx.count) or ""
  local keys, mode = register .. count .. raw, remap == false and "ni" or "mi"
  if not synchronous then return api.nvim_feedkeys(keys, mode, false) end

  -- 同步命令只消费自身输入，后续按键在命令返回后继续执行。
  vim.fn.inputsave()
  local ok, err = pcall(api.nvim_feedkeys, keys, mode .. "x", false)
  vim.fn.inputrestore()
  if not ok then error(err) end
end

return M
