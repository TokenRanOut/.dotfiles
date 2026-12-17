local M = {}
local api = vim.api
local context = require("editor.actions.context")
local actions = require("editor.actions")
local text = require("editor.i18n").text
local groups = {
  { "Edit", "编辑" }, { "Navigate", "导航" }, { "Search", "搜索" },
  { "Refactor", "重构" }, { "Git", "Git" }, { "Run and debug", "运行与调试" }, { "More", "更多操作" },
}

local function category(item)
  local explicit = { edit = 1, navigate = 2, search = 3, refactor = 4, git = 5, run = 6, more = 7 }
  if explicit[item.category] then return explicit[item.category] end
  local key, name = item.shortcut, item.en:lower()
  if key:match("^Space g") or name:match("^git") then return 5 end
  if key:match("^Space [td]") then return 6 end
  if name:find("refactor") or name:find("rename") or name:find("extract") or name:find("code action") then return 4 end
  if name:find("find") or name:find("search") or key:match("^Space [/.fs]$") then return 3 end
  if key:match("^g") or name:find("jump") or name:find("definition") or name:find("navigate") then return 2 end
  if key:match("^Space c") or name:find("edit") or name:find("format") or name:find("comment") then return 1 end
  return 7
end

local function entries(ctx)
  local root = {
    { label = text("Copy", "复制"), key = '"+y', id = "edit.copy_clipboard",
      disabled = not actions.available("edit.copy_clipboard", ctx), action = true, mode = "x" },
    { label = text("Paste here", "在此处粘贴"), key = '"+P', id = "edit.paste_clipboard",
      disabled = not actions.available("edit.paste_clipboard", ctx), action = true },
  }
  local pinned, buckets = {}, {}
  for i = 1, #groups do buckets[i] = {} end
  for _, item in ipairs(require("editor.actions.registry").shortcuts(ctx)) do
    local entry = { label = text(item.en, item.zh), key = item.shortcut, disabled = item.disabled,
      id = item.id, action = item.action, scope = item.scope, mode = item.mode, when = item.when, run = item.run }
    if vim.tbl_contains({ "gd", "gri", "g[", "grr" }, item.shortcut) then
      pinned[item.shortcut] = entry
    else
      table.insert(buckets[category(item)], entry)
    end
  end
  for _, key in ipairs({ "gd", "gri", "g[", "grr" }) do
    if pinned[key] then table.insert(root, pinned[key]) end
  end
  for i, group in ipairs(groups) do
    if #buckets[i] > 0 then
      table.sort(buckets[i], function(a, b) return a.label < b.label or a.label == b.label and a.key < b.key end)
      table.insert(root, { label = text(unpack(group)), key = "›", children = buckets[i] })
    end
  end
  return root
end

local function show(ctx, mouse)
  local root = entries(ctx)
  context.leave_visual()
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win, rows
  local function render(list)
    rows = list
    local width, height = 20, math.min(#list, vim.o.lines - 5, 20)
    for _, row in ipairs(list) do
      width = math.max(width, vim.fn.strdisplaywidth(row.label) + vim.fn.strdisplaywidth(row.key) + 4)
    end
    width = math.min(width, vim.o.columns - 4)
    local cfg = { relative = "editor", style = "minimal", border = "rounded", width = width, height = height,
      row = math.max(0, math.min(mouse.screenrow, vim.o.lines - height - 3)),
      col = math.max(0, math.min(mouse.screencol - 1, vim.o.columns - width - 2)) }
    local lines = {}
    for _, row in ipairs(list) do
      local label = row.label
      while vim.fn.strdisplaywidth(label .. row.key) > width - 3 and label ~= "" do
        label = vim.fn.strcharpart(label, 0, vim.fn.strchars(label) - 1)
      end
      lines[#lines + 1] = " " .. label .. string.rep(" ", math.max(1, width - vim.fn.strdisplaywidth(label .. row.key) - 2)) .. row.key
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    if win then api.nvim_win_set_config(win, cfg) else win = api.nvim_open_win(buf, true, cfg) end
    vim.wo[win].cursorline, vim.wo[win].wrap = true, false
    api.nvim_win_set_cursor(win, { 1, 0 })
    local ns = api.nvim_create_namespace("EditorMouseMenu")
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for i, row in ipairs(list) do
      if row.disabled then api.nvim_buf_set_extmark(buf, ns, i - 1, 0, { end_col = #lines[i], hl_group = "Comment" }) end
    end
  end
  local function close()
    if api.nvim_win_is_valid(win) then api.nvim_win_close(win, true) end
  end
  local function cancel() close(); context.restore(ctx) end
  local function activate(index)
    local row = rows[index]
    if not row or row.disabled then return end
    if row.back then return render(root) end
    if row.children then
      local page = { { label = text("‹ Back", "‹ 返回"), key = "", back = true } }
      vim.list_extend(page, row.children)
      return render(page)
    end
    close()
    actions.execute(row, ctx)
  end
  render(root)
  local function map(lhs, fn) vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true }) end
  map("<LeftMouse>", function()
    local pos = vim.fn.getmousepos()
    if pos.winid == win then activate(pos.line) else cancel() end
  end)
  map("<CR>", function() activate(api.nvim_win_get_cursor(win)[1]) end)
  map("<Left>", function() if rows == root then cancel() else render(root) end end)
  map("<Esc>", cancel)
  api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() vim.schedule(close) end })
end

local function selected(ctx, mouse)
  if not ctx.anchor or mouse.winid ~= ctx.win then return false end
  for _, span in ipairs(vim.fn.getregionpos(ctx.anchor, vim.fn.getpos("."), { type = ctx.mode, eol = true })) do
    if span[1][2] == mouse.line and mouse.column >= span[1][3]
      and (span[2][3] == 0 or mouse.column <= span[2][3]) then return true end
  end
  return false
end

function M.setup()
  vim.keymap.set({ "n", "x", "i" }, "<RightMouse>", function()
    local mouse = vim.fn.getmousepos()
    local count, register = vim.v.count, vim.v.register
    if mouse.winid == 0 or mouse.line < 1 or vim.bo[api.nvim_win_get_buf(mouse.winid)].buftype ~= "" then
      return vim.keycode("<RightMouse>")
    end
    vim.schedule(function()
      if not api.nvim_win_is_valid(mouse.winid) then return end
      local ctx = context.capture()
      if not selected(ctx, mouse) then
        context.leave_visual()
        api.nvim_set_current_win(mouse.winid)
        api.nvim_win_set_cursor(mouse.winid, { mouse.line, math.max(0, mouse.column - 1) })
      end
      local target = context.capture()
      target.count, target.register = count, register
      show(target, mouse)
    end)
    return vim.api.nvim_get_mode().mode == "i" and vim.keycode("<Esc>") or ""
  end, { expr = true, replace_keycodes = false, silent = true })
end

return M
