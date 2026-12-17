local M = {}
local api = vim.api
local target = require("editor.analysis.target")
local catalog = require("editor.language.catalog")
local source_rank = require("editor.analysis.source_rank")
local prepare_call = "textDocument/prepareCallHierarchy"
local prepare_type = "textDocument/prepareTypeHierarchy"

local specs = {
  definitions = { method = "textDocument/definition" },
  implementations = { method = "textDocument/implementation" },
  type_definitions = { method = "textDocument/typeDefinition" },
  references = { method = "textDocument/references" },
  document_symbols = { method = "textDocument/documentSymbol" },
  incoming_calls = { method = prepare_call, followup = "callHierarchy/incomingCalls" },
  outgoing_calls = { method = prepare_call, followup = "callHierarchy/outgoingCalls" },
  super_declarations = {},
}

local function super_strategy(client)
  local definition = catalog.get(client.name)
  return definition and definition.queries and definition.queries.super
end

specs.super_declarations.eligible = function(client, buf)
  return super_strategy(client) ~= nil or client:supports_method(prepare_type, buf)
end

function M.spec(kind)
  return specs[kind]
end

local function matches_kind(kinds, kind)
  return type(kinds) ~= "table" or vim.tbl_contains(kinds, kind)
end

function specs.document_symbols.fallback(context)
  return {
    id = "outline:" .. context.buf, name = "outline",
    config = { root_dir = context.worktree or context.session_directory },
    query = function(work, request)
      work:defer(function(done)
        return require("editor.integrations.analysis_outline").query(context, done)
      end, function(err, items)
        if err then return work:fail(err) end
        for _, item in ipairs(items) do
          if matches_kind(request and request.kinds, item.kind) then work:add(item) end
        end
      end)
    end,
  }
end

local function locations(work, client, result, add)
  if type(result) ~= "table" then return end
  if result.uri or result.targetUri then return add(work, client, result) end
  for _, location in ipairs(result) do add(work, client, location) end
end

local function document_symbols(work, client, result, uri, kinds, add, container)
  for _, symbol in ipairs(result or {}) do
    local kind = vim.lsp.protocol.SymbolKind[symbol.kind] or "Unknown"
    if matches_kind(kinds, kind) then
      local location = symbol.location or { uri = uri, range = symbol.selectionRange or symbol.range }
      add(work, client, location, symbol.name, symbol.kind, symbol.containerName or container)
    end
    document_symbols(work, client, symbol.children, uri, kinds, add, symbol.name)
  end
end

local function call_hierarchy(work, client, spec, params, add)
  work:request(prepare_call, params, function(err, symbols)
    if err then return work:fail(err) end
    for _, symbol in ipairs(symbols or {}) do
      work:request(spec.followup, { item = symbol }, function(problem, calls)
        if problem then return work:fail(problem) end
        for _, call in ipairs(calls or {}) do
          if spec.followup == "callHierarchy/incomingCalls" then
            for _, range in ipairs(call.fromRanges or {}) do
              add(work, client, { uri = call.from.uri, range = range }, call.from.name, call.from.kind)
            end
          else
            add(work, client, { uri = call.to.uri, range = call.to.selectionRange }, call.to.name, call.to.kind)
          end
        end
      end)
    end
  end)
end

local function covers(range, pos)
  local function before(a, b)
    return a.line < b.line or (a.line == b.line and a.character < b.character)
  end
  return not before(pos, range.start) and before(pos, range["end"])
end

local function parent_types(work, client, context, params, add)
  if not client:supports_method(prepare_type, context.buf) then return end
  work:request(prepare_type, params, function(err, symbols)
    if err then return work:fail(err) end
    for _, symbol in ipairs(symbols or {}) do
      -- A containing class is eligible only when the cursor selects its type name.
      if symbol.uri == params.textDocument.uri and covers(symbol.selectionRange, params.position) then
        work:mark("queried", true)
        work:request("typeHierarchy/supertypes", { item = symbol }, function(problem, parents)
          if problem then return work:fail(problem) end
          for _, parent in ipairs(parents or {}) do
            add(work, client, { uri = parent.uri, range = parent.selectionRange }, parent.name, parent.kind)
          end
        end)
      end
    end
  end)
end

local function super_declarations(work, client, context, params, add)
  local strategy = super_strategy(client)
  local function fallback() parent_types(work, client, context, params, add) end
  if not strategy then return fallback() end
  work:request(strategy.method, strategy.params(params), function(err, result)
    if not err then work:mark("queried", true) end
    if strategy.fallback(err, result) then return fallback() end
    if err then return work:fail(err) end
    locations(work, client, strategy.results(result), add)
  end)
end

function M.start(request, context, runtime)
  request, context = vim.deepcopy(request), vim.deepcopy(context)
  local spec = assert(M.spec(request.kind), "Unknown document query: " .. tostring(request.kind))
  local rank = spec.followup and source_rank.for_query(context.worktree or request.cwd or context.session_directory)
  local uri, cursor = vim.uri_from_bufnr(context.buf), context.cursor
  local line = cursor and api.nvim_buf_get_lines(context.buf, cursor[1] - 1, cursor[1], false)[1]
  local seen = {}

  local function add(work, client, location, name, kind, container)
    local item = target.location(client, location, name, kind)
    if not item then return end
    item.container = container
    if rank then item.source_rank = rank(item.uri) end
    if request.kind ~= "document_symbols" then
      local key = table.concat({ item.uri, item.cursor[1], item.cursor[2] }, "\0")
      if seen[key] then return end
      seen[key] = true
    end
    work:add(item)
  end

  return require("editor.analysis.operation").start(request, context, runtime, function(work, client)
    if client.query then return client.query(work, request) end
    local params = { textDocument = { uri = uri } }
    if request.kind == "document_symbols" then
      work:request(spec.method, params, function(err, result)
        if err then return work:fail(err) end
        document_symbols(work, client, result, uri, request.kinds, add)
      end)
      return
    end

    params.position = {
      line = cursor[1] - 1,
      character = vim.str_utfindex(line, client.offset_encoding, cursor[2], false),
    }
    if spec.followup then
      call_hierarchy(work, client, spec, params, add)
    elseif request.kind == "super_declarations" then
      super_declarations(work, client, context, params, add)
    else
      if request.kind == "references" then params.context = { includeDeclaration = request.include_declaration ~= false } end
      work:request(spec.method, params, function(err, result)
        if err then return work:fail(err) end
        locations(work, client, result, add)
      end)
    end
  end)
end

for _, spec in pairs(specs) do
  spec.start = M.start
  if not spec.eligible then
    spec.eligible = function(client, buf) return client:supports_method(spec.method, buf) end
  end
end

return M
