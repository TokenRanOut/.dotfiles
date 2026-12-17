local api = vim.api

local function start_server(t, buf, name, capabilities, answer)
  local id = assert(vim.lsp.start({
    name = name, root_dir = t.root,
    cmd = function(dispatch)
      local sequence, closed = 0, false
      return {
        request = function(method, params, reply, ack)
          sequence = sequence + 1
          local request = sequence
          vim.schedule(function()
            if ack then ack(request) end
            local result = method == "initialize" and { capabilities = capabilities } or answer(method, params)
            reply(nil, result, request)
          end)
          return true, request
        end,
        notify = function(method)
          if method == "exit" then closed = true; dispatch.on_exit(0, 0) end
          return true
        end,
        is_closing = function() return closed end,
        terminate = function() closed = true end,
      }
    end,
  }, { bufnr = buf }))
  t.until_true("协议夹具完成初始化并附加", function()
    local client = vim.lsp.get_client_by_id(id)
    return client and client.initialized and vim.lsp.buf_is_attached(buf, id)
  end)
  return id
end

local function active_picker(source)
  for _, picker in ipairs(Snacks.picker.get()) do
    if picker.opts.source == source then return picker end
  end
end

local function document_routing(t)
  local path = t.root .. "/document-routing.md"
  vim.fn.writefile({ "# LocalHeading", "", "Declaration", "", "Reference" }, path)
  t.keys(":edit document-routing.md<CR>")
  local buf, uri = api.nvim_get_current_buf(), vim.uri_from_fname(path)
  local function location(line)
    return { uri = uri, range = { start = { line = line - 1, character = 0 },
      ["end"] = { line = line - 1, character = 9 } } }
  end
  local analysis = require("editor.analysis")
  local backends = require("editor.language.backends")
  local spec = require("editor.analysis.documents").spec("document_symbols")
  local original_query, original_preparing, original_fallback = analysis.query, backends.preparing, spec.fallback
  local pending, observed, fallbacks = true, nil, 0
  analysis.query = function(request)
    local operation = original_query(request)
    if request.kind == "document_symbols" then observed = operation end
    return operation
  end
  backends.preparing = function(source, workspace)
    if source == buf then return pending end
    return original_preparing(source, workspace)
  end
  spec.fallback = function(context) fallbacks = fallbacks + 1; return original_fallback(context) end
  local ok, err = xpcall(function()
    t.keys("gO")
    t.until_true("真实 gO 将准备中的文档查询交给 analysis", function()
      return observed and observed:snapshot().revision > 0 and observed:snapshot().phase == "preparing"
    end)
    t.equal(fallbacks, 0, "后端准备完成前保持 LSP 优先")
    local client_id = start_server(t, buf, "fixture-document-ready", { documentSymbolProvider = true }, function(method)
      if method == "textDocument/documentSymbol" then
        return { { name = "ReadySymbol", kind = vim.lsp.protocol.SymbolKind.Function, location = location(3) } }
      end
    end)
    pending = false
    local list = t.picker()
    t.until_true("就绪 LSP 完成 gO 的原查询", function()
      return observed:snapshot().phase == "completed" and t.find_row(list, "ReadySymbol")
    end)
    t.equal(fallbacks, 0, "就绪 LSP 结果保持权威")
    t.keys("<Esc>")
    t.closed()
    vim.lsp.buf_detach_client(buf, client_id)

    local declaration
    start_server(t, buf, "fixture-references", { referencesProvider = true }, function(method, params)
      if method == "textDocument/references" then
        declaration = params.context.includeDeclaration
        return declaration and { location(3), location(5) } or { location(5) }
      end
    end)
    list = t.open_picker("gO")
    t.until_true("缺少文档符号能力时 gO 使用本地大纲", function()
      return observed:snapshot().phase == "completed" and t.find_row(list, "LocalHeading")
    end)
    t.equal(fallbacks, 1, "就绪服务的能力选择采用大纲来源")
    t.keys("<Esc>")
    t.closed()

    local reading = require("editor.reading.picker")
    for _, include in ipairs({ false, true }) do
      declaration = nil
      local picker = reading.open("lsp_references", { include_declaration = include })
      list = t.picker()
      t.until_true("引用选项通过完整 UI 查询链进入协议请求", function()
        return picker.editor_analysis_query:snapshot().phase == "completed" and declaration ~= nil
      end)
      t.equal(declaration, include, "include_declaration 保持调用方选择")
      t.equal(#picker.editor_analysis_query:snapshot().items, include and 2 or 1, "引用结果反映声明选项")
      assert(t.find_row(list, "Reference"), "引用位置显示在真实列表中")
      t.keys("<Esc>")
      t.closed()
    end
  end, debug.traceback)
  analysis.query, backends.preparing, spec.fallback = original_query, original_preparing, original_fallback
  assert(ok, err)
end

local function cancel_jump(t)
  local path = t.root .. "/cancel-jump.txt"
  vim.fn.writefile({ "Origin", "Target" }, path)
  t.keys(":edit cancel-jump.txt<CR>")
  local buf = api.nvim_get_current_buf()
  start_server(t, buf, "fixture-cancel-jump", { definitionProvider = true }, function(method)
    if method == "textDocument/definition" then
      return { uri = vim.uri_from_fname(path), range = {
        start = { line = 1, character = 0 }, ["end"] = { line = 1, character = 6 },
      } }
    end
  end)
  local backends = require("editor.language.backends")
  local preparing = backends.preparing
  backends.preparing = function(source, workspace)
    return source == buf or preparing(source, workspace)
  end
  local reading = require("editor.reading.picker")
  local ok, err = xpcall(function()
    local picker = reading.jump("lsp_definitions")
    t.until_true("等待唯一候选进入仍在查询的列表", function()
      return picker:count() == 1 and picker.editor_analysis_state.pending > 0
    end)
    picker.editor_analysis_query:cancel()
    t.until_true("取消关闭对应的跳转列表", function() return picker.closed end)
    local flushed = false
    vim.schedule(function() flushed = true end)
    t.until_true("处理已排队的确认", function() return flushed end)
    t.equal(api.nvim_win_get_cursor(0)[1], 1, "取消后光标留在来源行")
  end, debug.traceback)
  backends.preparing = preparing
  assert(ok, err)
  reading.jump("lsp_definitions")
  t.until_true("后续查询仍能自动跳转到唯一结果", function() return api.nvim_win_get_cursor(0)[1] == 2 end)
end

local function source_order(t)
  local entries = {
    { ".venv/lib/python3.13/site-packages/pkg/venv_entry.py", "VirtualCall", 3 },
    { "lib/python/site-packages/pkg/site_entry.py", "InstalledCall", 3 },
    { "tests/test_entry.py", "TestCall", 2 },
    { "src/source_entry.py", "SourceCall", 1 },
  }
  local span = { start = { line = 0, character = 0 }, ["end"] = { line = 0, character = 8 } }
  local hierarchy, symbols = {}, {}
  for _, entry in ipairs(entries) do
    local path = t.root .. "/" .. entry[1]
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ entry[2] .. "()" }, path)
    local uri = vim.uri_from_fname(path)
    hierarchy[#hierarchy + 1] = { uri = uri, name = entry[2], kind = vim.lsp.protocol.SymbolKind.Function,
      range = span, selectionRange = span }
    symbols[#symbols + 1] = { name = entry[2], kind = vim.lsp.protocol.SymbolKind.Function,
      location = { uri = uri, range = span } }
  end
  t.keys(":edit src/source_entry.py<CR>")
  start_server(t, api.nvim_get_current_buf(), "fixture-source-order", {
    workspaceSymbolProvider = true, callHierarchyProvider = true,
  }, function(method)
    if method == "workspace/symbol" then return symbols end
    if method == "textDocument/prepareCallHierarchy" then return { hierarchy[4] } end
    if method == "callHierarchy/incomingCalls" or method == "callHierarchy/outgoingCalls" then
      return vim.tbl_map(function(item)
        return method == "callHierarchy/incomingCalls"
          and { from = item, fromRanges = { span } } or { to = item, fromRanges = { span } }
      end, hierarchy)
    end
  end)

  for _, source in ipairs({ { "<Space>i", "lsp_incoming_calls" }, { "<Space>o", "lsp_outgoing_calls" } }) do
    local list = t.open_picker(source[1])
    local picker = assert(active_picker(source[2]))
    t.until_true("调用列表按源码、测试、Python 依赖顺序展示", function()
      local source_row, test_row = t.find_row(list, "source_entry.py"), t.find_row(list, "test_entry.py")
      local virtual, installed = t.find_row(list, "venv_entry.py"), t.find_row(list, "site_entry.py")
      return source_row and test_row and virtual and installed and source_row < test_row
        and test_row < virtual and test_row < installed
    end)
    local ranks = {}
    for _, item in ipairs(picker.editor_analysis_query:snapshot().items) do ranks[item.name] = item.source_rank end
    t.equal(ranks, { SourceCall = 1, TestCall = 2, VirtualCall = 3, InstalledCall = 3 }, "排序使用分析结果的来源事实")
    t.keys("<Esc>")
    t.closed()
  end

  local list = t.open_picker("<Space>s")
  local picker = assert(active_picker("lsp_workspace_symbols"))
  t.until_true("默认工作区列表保留源码与项目测试", function()
    local source_row, test_row = t.find_row(list, "SourceCall"), t.find_row(list, "TestCall")
    return picker.editor_analysis_query:snapshot().phase == "completed" and source_row and test_row
      and source_row < test_row and #picker.editor_analysis_query:snapshot().items == 2
  end)
  local rows, top = t.rows(list)
  local test_row = assert(t.find_row(list, "TestCall"))
  assert(not rows[test_row - top + 1]:find("[Dependency]", 1, true), "项目测试使用项目标签")
  t.keys("<C-g>")
  t.until_true("扩展依赖范围保持统一来源顺序", function()
    local source_row, test = t.find_row(list, "SourceCall"), t.find_row(list, "TestCall")
    local virtual, installed = t.find_row(list, "VirtualCall"), t.find_row(list, "InstalledCall")
    return source_row and test and virtual and installed and source_row < test and test < virtual and test < installed
      and #picker.editor_analysis_query:snapshot().items == 4
  end)
  assert(t.find_row(list, "[Dependency]"), "依赖符号显示来源标签")
  t.keys("<Esc>")
  t.closed()
end

return {
  { id = "analysis-cancel-jump", label = "取消含唯一候选的跳转查询", run = cancel_jump },
  { id = "document-query-routing", label = "真实 gO 的服务就绪路由与引用选项透传", run = document_routing },
  { id = "analysis-source-order", label = "源码、测试与 Python 依赖的统一来源排序", run = source_order },
}
