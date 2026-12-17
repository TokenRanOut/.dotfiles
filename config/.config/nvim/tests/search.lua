local api = vim.api
local literal = "A.[x]+"

local function hits(t, list, query)
  return t.until_true("查询框预填原文，列表显示两个实际字面命中：" .. query, function()
    if api.nvim_get_current_line() ~= query then return end
    local found, count = {}, 0
    local rows, top = t.rows(list)
    for i, row in ipairs(rows) do
      if row:find("A0xxx", 1, true) then return end
      if row:find(query, 1, true) then
        count = count + 1
        for _, dir in ipairs({ "east", "west" }) do
          if row:find(dir, 1, true) then found[dir] = top + i - 1 end
        end
      end
    end
    return count == 2 and found.east and found.west and found
  end)
end

local function prior_results()
  return vim.fn.getqflist({ id = 0, title = 0, items = 0, winid = 0 })
end

local function select_literal(t)
  t.keys("13G11|v5h")
  t.equal(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = "v" }), { literal },
    "从右向左只选择含正则符号的六个字符")
end

local function selection()
  return { api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_get_mode().mode,
    vim.fn.getpos("v"), api.nvim_win_get_cursor(0) }
end

local function seeded(t)
  t.keys(":rightbelow vsplit west/same.txt<CR>11G7|")
  t.equal(vim.fn.expand("<cword>"), "PickerToken", "源码光标位于种子词中")
  local source = api.nvim_get_current_win()
  vim.fn.setqflist({}, " ", { title = "Earlier results",
    items = { { filename = t.root .. "/probe.lua", lnum = 1, col = 2, text = "Earlier result" } } })
  local previous = prior_results()

  local list = t.open_picker("<Space>.")
  t.select_row(list, hits(t, list, "PickerToken").east)
  t.keys("<CR>")
  t.closed()
  t.equal({ api.nvim_get_current_win(), t.path(), api.nvim_win_get_cursor(0) },
    { source, t.root .. "/east/same.txt", { 11, 6 } }, "回车在源分屏跳到光标词的另一处命中")
  t.equal(prior_results(), previous, "普通回车不打开或覆盖已有结果列表")

  select_literal(t)
  list = t.open_picker("<Space>.")
  hits(t, list, literal)
  t.keys("<Esc>")
  t.closed()
  t.equal(prior_results(), previous, "取消选区搜索保留原结果")
  t.equal(api.nvim_get_current_win(), source, "取消后回到原源码分屏")

  if api.nvim_get_mode().mode == "v" then t.keys("<Esc>") end
  select_literal(t)
  local before = selection()
  t.open_picker(":Editor<CR>")
  t.keys("<Esc>")
  t.closed()
  t.until_true("取消可视模式的 :Editor 后恢复模式、窗口和选区方向", function() return vim.deep_equal(selection(), before) end)
  local palette = t.open_picker("<Space><Space>")
  t.select_match(palette, "Space .", function(row) return row:lower():match("space[%s>]*%.") end)
  t.keys("<CR>")
  list = t.picker(literal)
  t.select_row(list, hits(t, list, literal).west)
  t.keys("<C-v>")
  t.closed()
  local right = api.nvim_get_current_win()
  assert(right ~= source and t.rect(right).x > t.rect(source).x, "Ctrl-v 未在来源右侧新开分屏")
  t.equal(t.path(api.nvim_win_get_buf(source)), t.root .. "/east/same.txt", "面板保留了源文档")
  t.equal({ t.path(), api.nvim_win_get_cursor(0) }, { t.root .. "/west/same.txt", { 24, 5 } },
    "从可视模式面板执行的动作使用原选区的字面文本")
  t.equal(prior_results(), previous, "Ctrl-v 也不打开或覆盖已有结果列表")
end

local function export_history(t)
  local ids = {}
  for i = 1, 3 do
    vim.fn.setqflist({}, " ", { title = "Saved " .. i, items = { { bufnr = 0, lnum = i, text = "saved" } } })
    ids[i] = prior_results().id
  end
  t.keys(":colder 2<CR>")
  t.equal(prior_results().id, ids[1], "从旧列表发起搜索")
  local list = t.open_picker("<Space>/")
  t.keys(literal)
  t.select_row(list, hits(t, list, literal).west)
  t.keys("<Tab><C-q>")
  t.closed()
  local exported = prior_results()
  t.equal({ #exported.items, exported.title, t.path(exported.items[1].bufnr), exported.items[1].lnum },
    { 1, "Project text · " .. literal, t.root .. "/west/same.txt", 24 }, "只导出 Tab 选中的项并保留标题")
  t.equal(vim.fn.getqflist({ nr = 0 }).nr, 4, "导出到栈末")
  for i = 3, 1, -1 do
    t.keys(":colder<CR>")
    t.equal({ prior_results().id, prior_results().title }, { ids[i], "Saved " .. i }, "原历史可逐项返回")
  end
  t.keys(":cnewer 3<CR>")
  t.equal(prior_results().id, exported.id, "前进回导出结果")
end

local function analysis_feedback(t)
  local reading = require("editor.reading.picker")
  local picker = reading.open("lsp_workspace_symbols", {
    finder = function() return { { file = t.root .. "/west/same.txt", text = "target", pos = { 1, 0 } } } end,
    format = "file", live = false,
  })
  local list = t.picker()
  t.until_true("显示单个候选和结果数", function()
    return t.find_row(list, "same.txt") and t.find_row(api.nvim_get_current_win(), "1/1")
  end)
  local state = { pending = 0, errors = {}, reason = "Index offline" }
  picker.editor_analysis_state = state
  reading.symbol_status(picker)
  assert(picker.title:find("Partial failure: Index offline", 1, true), picker.title)
  state.reason = ("Long failure "):rep(10)
  state.errors = { { name = "one", reason = state.reason }, { name = "two", reason = "Other error" } }
  state.pending, picker.opts.editor_dependencies = 1, true
  reading.symbol_status(picker)
  assert(picker.title:find("Project + dependencies", 1, true) and picker.title:find("Searching", 1, true)
    and picker.title:find("F2", 1, true)
    and vim.fn.strdisplaywidth(picker.title) <= api.nvim_win_get_width(list), picker.title)
  local notify, details = vim.notify
  vim.notify = function(message) details = message end
  t.keys("<F2>")
  vim.notify = notify
  t.equal(details, "one: " .. state.reason .. "\ntwo: Other error", "按需查看各服务的完整失败原因")
  state.phase, state.pending = "cancelled", 0
  t.keys("<CR>")
  t.remains("已取消的结果拒绝确认", 100, function() assert(api.nvim_win_is_valid(list)) end)
  t.keys("<Esc>")
  t.closed()
  t.equal(t.path(), t.root .. "/anchor.txt", "保留来源文件")
end

return {
  { id = "export-history", label = "旧列表导出选中项并保留新历史", run = export_history },
  { id = "analysis-feedback", label = "分析结果计数、部分失败详情与取消确认", run = analysis_feedback },
  { id = "seeded-search", label = "光标词、逆向选区与可视模式面板", run = seeded },
}
