local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local documents = require("editor.analysis.documents")
local status = require("editor.language.status")
local box = vim.fn.tempname()
vim.fn.mkdir(box, "p")
local path = box .. "/source.txt"
local labels = { "Origin", "Definition", "Implementation", "Type", "Reference", "Caller", "Callee", "Document", "Parent", "Other" }
vim.fn.writefile(vim.tbl_map(function(label) return "文😀" .. label end, labels), path)
local buf = vim.fn.bufadd(path)
vim.fn.bufload(buf)
api.nvim_set_current_buf(buf)
api.nvim_win_set_cursor(0, { 1, 7 })
local uri = vim.uri_from_bufnr(buf)
local context = { buf = buf, win = api.nvim_get_current_win(), cursor = { 1, 7 },
  changedtick = api.nvim_buf_get_changedtick(buf), session_directory = box }
local sequence, operations, checks = 0, {}, 0

local function equal(actual, expected, label)
  checks = checks + 1
  assert(vim.deep_equal(actual, expected), label .. "\n" .. vim.inspect(actual))
end

local function client(answer, opts)
  sequence = sequence + 1
  local server = vim.tbl_extend("force", {
    id = sequence, name = "document-query-" .. sequence, offset_encoding = "utf-16",
    config = { root_dir = box }, requests = {}, cancelled = {},
  }, opts or {})
  function server:supports_method(method, source)
    equal(source, buf, "capability checks use the source buffer")
    return self.methods == nil or self.methods[method] == true
  end
  function server:request(method, params, reply, source)
    equal(source, buf, "requests use the source buffer")
    local id = #self.requests + 1
    self.requests[id] = { method = method, params = params, reply = reply }
    if answer then answer(method, params, reply) end
    return true, id
  end
  function server:cancel_request(id) self.cancelled[id] = true end
  return server
end

local function span(line, character)
  return { start = { line = line - 1, character = character or 3 },
    ["end"] = { line = line - 1, character = (character or 3) + 3 } }
end

local function location(line, character)
  return { uri = uri, range = span(line, character) }
end

local function symbol(line, name)
  return { uri = uri, name = name or labels[line], kind = vim.lsp.protocol.SymbolKind.Function,
    range = span(line), selectionRange = span(line) }
end

local function start(kind, servers, opts)
  local operation = documents.start(vim.tbl_extend("force", { kind = kind }, opts or {}), context, {
    ensure = function() end, services = function() return servers, false end,
  })
  operations[#operations + 1] = operation
  return operation
end

local function wait_for(label, predicate)
  assert(vim.wait(2000, predicate, 5), label)
end

local function completed(operation)
  wait_for("document query completes", function() return operation:snapshot().phase == "completed" end)
  return operation:snapshot()
end

local function requests(server)
  return vim.tbl_map(function(request) return request.method end, server.requests)
end

local ok, err = xpcall(function()
  local methods = {
    definitions = "textDocument/definition", implementations = "textDocument/implementation",
    type_definitions = "textDocument/typeDefinition", references = "textDocument/references",
    document_symbols = "textDocument/documentSymbol", incoming_calls = "textDocument/prepareCallHierarchy",
    outgoing_calls = "textDocument/prepareCallHierarchy",
  }
  for kind, method in pairs(methods) do
    local spec = documents.spec(kind)
    equal(spec.method, method, kind .. " exposes its routing method")
    equal(spec.start, documents.start, kind .. " uses the shared entry point")
    equal(spec.eligible(client(nil, { methods = { [method] = true } }), buf), true, kind .. " accepts its capability")
    equal(spec.eligible(client(nil, { methods = {} }), buf), false, kind .. " requires its capability")
  end
  local super_spec = documents.spec("super_declarations")
  equal(super_spec.method, nil, "custom super protocols route through eligibility")
  for _, name in ipairs({ "intellij-server", "jdtls" }) do
    equal(super_spec.eligible(client(nil, { name = name, methods = {} }), buf), true, "custom backend supports super methods")
  end
  equal(super_spec.eligible(client(nil, { methods = {} }), buf), false, "generic backend requires type hierarchy")

  for _, case in ipairs({
    { kind = "definitions", line = 2, encoding = "utf-16", column = 3 },
    { kind = "implementations", line = 3, encoding = "utf-8", column = 7 },
    { kind = "type_definitions", line = 4, encoding = "utf-32", column = 2 },
    { kind = "references", line = 5, encoding = "utf-16", column = 3 },
  }) do
    local server = client(function(method, params, reply)
      equal(method, methods[case.kind], "location query uses its method")
      equal(params.position, { line = 0, character = case.column }, "captured byte cursor uses client encoding")
      equal(params.textDocument.uri, uri, "location query keeps the source URI")
      if case.kind == "references" then equal(params.context.includeDeclaration, false, "reference declaration filter") end
      local result = location(case.line, case.column)
      reply(nil, case.kind == "definitions" and result or { result, result })
    end, { offset_encoding = case.encoding })
    local operation = start(case.kind, { server }, { include_declaration = false })
    api.nvim_win_set_cursor(0, { 10, 0 })
    local state = completed(operation)
    equal(#state.items, 1, "locations share target identity")
    equal(state.items[1].cursor, { case.line, 7 }, "result encoding becomes byte coordinates")
    equal(state.items[1].target.resource.uri, uri, "navigation target carries the URI")
  end
  local linked = client(function(_, _, reply)
    reply(nil, { { targetUri = uri, targetRange = span(2, 0), targetSelectionRange = span(2) } })
  end)
  equal(completed(start("definitions", { linked })).items[1].cursor, { 2, 7 }, "LocationLink selects its name range")
  local references = client(function(_, params, reply)
    equal(params.context.includeDeclaration, true, "references include declarations by default")
    reply(nil, {})
  end)
  completed(start("references", { references }))

  local tree = symbol(1, "Container")
  tree.kind = vim.lsp.protocol.SymbolKind.Class
  tree.range = { start = { line = 0, character = 0 }, ["end"] = { line = 9, character = 8 } }
  tree.children = { symbol(8) }
  local flat = { name = "Flat", kind = vim.lsp.protocol.SymbolKind.Function,
    location = location(10), containerName = "Package" }
  local outlines = client(function(_, params, reply)
    equal(params.position, nil, "document symbols use a document request")
    reply(nil, { tree, flat })
  end)
  local outline = completed(start("document_symbols", { outlines }, { kinds = { "Function" } }))
  equal(#outline.items, 2, "kind filtering retains matching children of filtered parents")
  equal({ outline.items[1].name, outline.items[1].container, outline.items[1].cursor },
    { "Document", "Container", { 8, 7 } }, "hierarchical symbols preserve names and selection positions")
  equal(outline.items[2].container, "Package", "flat symbols preserve their declared container")

  local calls = client(function(method, _, reply)
    if method == "textDocument/prepareCallHierarchy" then reply(nil, { symbol(1), symbol(2) }) end
  end)
  local incoming = start("incoming_calls", { calls })
  wait_for("incoming followups dispatched", function() return #calls.requests == 3 end)
  equal(incoming:snapshot().phase, "running", "query stays active through followups")
  calls.requests[2].reply(nil, {
    { from = symbol(6), fromRanges = { span(6), span(6), span(10) } },
    { from = symbol(6, "Alias"), fromRanges = { span(6) } },
  })
  equal(incoming:snapshot().phase, "running", "query waits for every prepared root")
  calls.requests[3].reply({ message = "Call index offline" })
  local incoming_state = completed(incoming)
  equal(#incoming_state.items, 2, "incoming targets deduplicate call sites independently of labels")
  equal({ incoming_state.items[1].cursor, incoming_state.items[2].cursor }, { { 6, 7 }, { 10, 7 } },
    "incoming targets use caller ranges")
  equal(incoming_state.reason, "Call index offline", "partial call results retain query failure")

  local outgoing = client(function(method, _, reply)
    if method == "textDocument/prepareCallHierarchy" then return reply(nil, { symbol(1) }) end
    reply(nil, { { to = symbol(7), fromRanges = { span(1), span(2) } },
      { to = symbol(7, "Alias"), fromRanges = { span(3) } } })
  end)
  local outgoing_state = completed(start("outgoing_calls", { outgoing }))
  equal(#outgoing_state.items, 1, "outgoing targets deduplicate callee declarations")
  equal(outgoing_state.items[1].cursor, { 7, 7 }, "outgoing targets use the callee selection range")
  local cancelled = start("incoming_calls", { calls })
  wait_for("cancellable followups dispatched", function() return #calls.requests == 6 end)
  cancelled:cancel()
  equal({ calls.cancelled[5], calls.cancelled[6] }, { true, true }, "operation cancels every live hierarchy request")
  calls.requests[5].reply(nil, { { from = symbol(6), fromRanges = { span(6) } } })
  equal(cancelled:snapshot().items, {}, "cancelled hierarchy ignores late results")

  local parent = symbol(9)
  local function hierarchy(method, _, reply)
    if method == "textDocument/prepareTypeHierarchy" then return reply(nil, { symbol(1) }) end
    if method == "typeHierarchy/supertypes" then return reply(nil, { parent, parent }) end
  end
  local types = client(hierarchy)
  local type_state = completed(start("super_declarations", { types }))
  equal({ #type_state.items, type_state.facts.queried }, { 1, true }, "parent types use shared target dedup and facts")
  equal(type_state.items[1].cursor, { 9, 7 }, "parent type selects its name")
  local enclosing = client(function(_, _, reply)
    local outer = symbol(2)
    outer.range = tree.range
    local foreign = symbol(1)
    foreign.uri = vim.uri_from_fname(box .. "/foreign.txt")
    reply(nil, { outer, foreign })
  end)
  local enclosing_state = completed(start("super_declarations", { enclosing }))
  equal({ #enclosing.requests, #enclosing_state.items }, { 1, 0 }, "type hierarchy queries only the selected source type")
  equal(enclosing_state.facts.queried, nil, "containing classes keep the type-name hint")

  for _, name in ipairs({ "intellij-server", "jdtls" }) do
    local custom = client(function(method, params, reply)
      if name == "intellij-server" then
        equal(method, "intellij/superDeclarations", "IntelliJ uses its super protocol")
        equal({ params.positions[1], params.enclosing }, { { line = 0, character = 3 }, false }, "IntelliJ uses exact position")
        reply(nil, { { targets = { { location = location(9) } } } })
      else
        equal(method, "java/findLinks", "JDT LS uses its link protocol")
        equal({ params.type, params.position.position }, { "superImplementation", { line = 0, character = 3 } },
          "JDT LS resolves overloads by exact position")
        reply(nil, { location(9) })
      end
    end, { name = name, methods = {} })
    local result = completed(start("super_declarations", { custom }))
    equal({ #result.items, result.facts.queried }, { 1, true }, "custom super method lookup produces query facts")

    local fallback = client(function(method, params, reply)
      if method == "intellij/superDeclarations" or method == "java/findLinks" then
        return reply({ code = vim.lsp.protocol.ErrorCodes.MethodNotFound, message = "Method missing" })
      end
      hierarchy(method, params, reply)
    end, { name = name })
    local fallback_state = completed(start("super_declarations", { fallback }))
    equal({ #fallback.requests, #fallback_state.items, #fallback_state.errors }, { 3, 1, 0 }, "custom methods fall back to type hierarchy")
  end
  local empty_jdt = client(function(method, params, reply)
    if method == "java/findLinks" then return reply(nil, {}) end
    hierarchy(method, params, reply)
  end, { name = "jdtls" })
  equal(#completed(start("super_declarations", { empty_jdt })).items, 1, "empty JDT method result still queries parent types")
  local offline = true
  local denied = client(function(_, _, reply)
    if offline then return reply({ message = "Index offline" }) end
    reply(nil, { { targets = { { location = location(9) } } } })
  end, { name = "intellij-server" })
  local failed = completed(start("super_declarations", { denied }))
  equal({ requests(denied), failed.reason }, { { "intellij/superDeclarations" }, "Index offline" }, "backend errors retain their reason")
  equal(status.get("intellij-server", box), "Index offline", "query failure reaches the shared status")
  offline = false
  completed(start("super_declarations", { denied }))
  equal(status.get("intellij-server", box), nil, "successful query clears its query status")

  local original_analysis, original_workspace = package.loaded["editor.analysis"], package.loaded["editor.workspace"]
  local original_picker, original_notify = package.loaded["editor.reading.picker"], vim.notify
  local submitted, opened, notified = {}, {}, {}
  package.loaded["editor.analysis"] = {
    available = function(kind, value) return kind == "super_declarations" and value.buf == buf end,
    query = function(request)
      local operation = { request = request }
      function operation:subscribe(callback) self.receive = callback end
      function operation:cancel() self.cancelled = true; self.receive({ phase = "cancelled" }) end
      submitted[#submitted + 1] = operation
      return operation
    end,
  }
  package.loaded["editor.workspace"] = { current = function() return { buf = buf, session_directory = box } end }
  package.loaded["editor.reading.picker"] = { jump = function(source, opts) opened[#opened + 1] = { source = source, opts = opts } end }
  vim.notify = function(message) notified[#notified + 1] = message end
  package.loaded["editor.reading.super_declarations"] = nil
  local supers = require("editor.reading.super_declarations")
  local ui_ok, ui_error = xpcall(function()
    equal(supers.available(context), true, "super UI uses business availability")
    api.nvim_win_set_cursor(0, { 1, 7 })
    local first, second = supers.open(), supers.open()
    equal(first.cancelled, true, "new UI query cancels its predecessor")
    equal(second.request.context.cursor, { 1, 7 }, "super UI captures the source cursor")
    equal(second.request.context.changedtick, api.nvim_buf_get_changedtick(buf), "super UI captures the source revision")
    local ready = { phase = "completed", items = type_state.items, facts = { queried = true } }
    second.receive(ready)
    wait_for("super UI opens final results", function() return #opened == 1 end)
    equal(opened[1].source, "lsp_super_declarations", "super UI opens its result picker")
    equal(opened[1].opts.items[1].editor_target, type_state.items[1].target, "super UI keeps the public navigation target")
    local stale = supers.open()
    api.nvim_win_set_cursor(0, { 2, 7 })
    stale.receive(ready)
    local flushed = false
    vim.schedule(function() flushed = true end)
    wait_for("source movement checked", function() return flushed end)
    equal(#opened, 1, "source movement leaves existing interaction active")
    local empty = supers.open()
    empty.receive({ phase = "completed", items = {}, facts = { queried = true } })
    wait_for("super UI presents its empty result", function() return #notified == 1 end)
  end, debug.traceback)
  package.loaded["editor.analysis"], package.loaded["editor.workspace"] = original_analysis, original_workspace
  package.loaded["editor.reading.picker"], vim.notify = original_picker, original_notify
  package.loaded["editor.reading.super_declarations"] = nil
  assert(ui_ok, ui_error)
end, debug.traceback)

for _, operation in ipairs(operations) do operation:cancel() end
vim.fn.delete(box, "rf")
assert(ok, err)
print(("analysis_documents: %d checks passed (routing, encoding, symbols, hierarchy, super protocols and UI)"):format(checks))
