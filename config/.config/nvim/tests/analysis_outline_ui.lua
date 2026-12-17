local api = vim.api

local function active_picker()
  for _, picker in ipairs(Snacks.picker.get()) do
    if picker.opts.source == "lsp_symbols" then return picker end
  end
end

local function outline_analysis(t)
  vim.fn.writefile({ "# First", "", "## Second" }, t.root .. "/outline-query.md")
  vim.fn.writefile({ "plain text" }, t.root .. "/outline-empty.md")
  vim.fn.writefile({ "plain text" }, t.root .. "/outline-unsupported.txt")
  vim.fn.writefile({ "# Deferred" }, t.root .. "/outline-deferred.fixture")
  local reading = require("editor.reading.picker")
  t.keys(":edit outline-query.md<CR>")
  t.equal(#vim.lsp.get_clients({ bufnr = 0 }), 0, "Markdown 夹具通过本地大纲提供符号")
  local source = { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf() }
  local list = t.open_picker("gO")
  local picker = assert(active_picker())
  t.until_true("真实 Aerial 标题进入文档符号列表", function()
    local state = picker.editor_analysis_query:snapshot()
    return state.phase == "completed" and #state.items == 2
      and t.find_row(list, "First") and t.find_row(list, "Second")
  end)
  t.select_match(list, "Second", "Second")
  t.keys("<CR>")
  t.closed()
  t.equal({ api.nvim_get_current_win(), api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) },
    { source.win, source.buf, { 3, 3 } }, "选择大纲结果通过公共目标跳转到标题名")

  t.keys(":edit outline-empty.md<CR>")
  list = t.open_picker("gO")
  picker = assert(active_picker())
  t.until_true("空标题文档显示查询终态", function()
    local state = picker.editor_analysis_query:snapshot()
    return state.phase == "completed" and #state.items == 0 and t.find_row(list, "No matches")
  end)
  t.keys("<Esc>")
  t.closed()

  t.keys(":edit outline-unsupported.txt<CR>")
  vim.bo.filetype = "outline_unknown"
  t.open_picker("gO")
  picker = assert(active_picker())
  t.until_true("缺少大纲后端时查询结束并显示原因", function()
    local state = picker.editor_analysis_query:snapshot()
    return state.phase == "completed" and state.pending == 0
      and state.reason and state.reason:find("No aerial backend for buffer", 1, true)
  end)
  t.keys("<Esc>")
  t.closed()

  t.keys(":edit outline-deferred.fixture<CR>")
  vim.bo.filetype = "outline_waiting"
  source = { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf() }
  local aerial = require("aerial")
  local refresh = aerial.refetch_symbols
  local ok, err = xpcall(function()
    aerial.refetch_symbols = function() end
    picker = reading.open("lsp_symbols", { show_delay = 0 })
    t.picker()
    local operation = picker.editor_analysis_query
    t.until_true("本地异步查询保留运行态", function() return operation:snapshot().phase == "running" end)
    t.keys("<Esc>")
    t.closed()
    t.until_true("关闭 picker 取消本地查询", function() return operation:snapshot().phase == "cancelled" end)
    aerial.refetch_symbols = refresh
    vim.bo[source.buf].filetype = "markdown"
    aerial.refetch_symbols(source.buf)
    t.remains("迟到的大纲发布保留已取消状态和来源窗口", 200, function()
      t.equal({ operation:snapshot().phase, operation:snapshot().items }, { "cancelled", {} }, "取消状态保持终态")
      t.equal({ api.nvim_get_current_win(), api.nvim_get_current_buf() }, { source.win, source.buf }, "取消保留来源交互")
    end)
    list = t.open_picker("gO")
    picker = assert(active_picker())
    t.until_true("后续查询继续使用真实 Aerial 大纲", function()
      return picker.editor_analysis_query:snapshot().phase == "completed" and t.find_row(list, "Deferred")
    end)
    t.keys("<Esc>")
    t.closed()
  end, debug.traceback)
  aerial.refetch_symbols = refresh
  assert(ok, err)
end

return {
  { id = "outline-analysis", label = "统一文档符号查询的大纲回退与取消", run = outline_analysis },
}
