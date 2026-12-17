local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local store = vim.env.EDITOR_TEST_PLUGIN_STORE or vim.fn.stdpath("data") .. "/lazy"
vim.opt.runtimepath:append(assert(vim.uv.fs_realpath(store .. "/aerial.nvim"), "requires local aerial.nvim"))
local outline = require("editor.integrations.analysis_outline")
local analysis = require("editor.analysis")
local documents = require("editor.analysis.documents")
local backends = require("editor.language.backends")
local aerial = require("aerial")
local status = require("editor.language.status")
local box = vim.fn.tempname()
vim.fn.mkdir(box, "p")
local checks, operations, buffers = 0, {}, {}
local original_ensure, original_clients = analysis.ensure, vim.lsp.get_clients
local original_preparing = backends.preparing
local original_refresh = aerial.refetch_symbols
local spec = documents.spec("document_symbols")
local original_fallback = spec.fallback
local clients, attachments, updates = {}, {}, {}
analysis.ensure = function() end
vim.lsp.get_clients = function(filter)
  if filter and filter._uninitialized then return clients end
  return original_clients(filter)
end

local function equal(actual, expected, label)
  checks = checks + 1
  assert(vim.deep_equal(actual, expected), label .. "\n" .. vim.inspect(actual))
end

local function wait_for(label, predicate)
  assert(vim.wait(3000, predicate, 5), label)
end

local function buffer(name, filetype, lines)
  local buf = api.nvim_create_buf(true, false)
  api.nvim_buf_set_name(buf, box .. "/" .. name)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = filetype
  buffers[#buffers + 1] = buf
  return buf
end

local function query(buf, kinds)
  local operation = analysis.query({
    kind = "document_symbols", kinds = kinds, context = { buf = buf, session_directory = box },
  })
  operations[#operations + 1] = operation
  return operation
end

local function completed(operation)
  wait_for("outline query reaches completion", function() return operation:snapshot().phase == "completed" end)
  return operation:snapshot()
end

local ok, err = xpcall(function()
  local original_options = {
    backends = { "lsp", "treesitter", "markdown", "asciidoc", "man" }, filter_kind = false,
    on_attach = function(buf) attachments[buf] = (attachments[buf] or 0) + 1 end,
    post_add_all_symbols = function(buf, items)
      updates[buf] = (updates[buf] or 0) + 1
      return items
    end,
  }
  local opts = outline.options(original_options)
  equal(original_options.lazy_load, nil, "option composition preserves the supplied table")
  equal(opts.lazy_load, false, "existing on_attach keeps Aerial's eager setup default")
  equal(outline.options({}).lazy_load, true, "absent on_attach keeps Aerial's lazy setup default")
  aerial.setup(opts)

  local source = buffer("headings.md", "markdown", { "# First", "", "## Second" })
  local origin = { api.nvim_get_current_buf(), api.nvim_get_current_win(), api.nvim_list_wins() }
  local state = completed(query(source))
  equal(vim.tbl_map(function(item) return item.name end, state.items), { "First", "Second" },
    "real Aerial supplies Markdown headings through analysis.query")
  equal({ state.items[1].cursor, state.items[2].cursor }, { { 1, 2 }, { 3, 3 } },
    "outline results use the public selection ranges")
  equal(state.items[2].container, "First", "outline results preserve hierarchy")
  equal(state.items[1].target.resource.buf, source, "outline results expose the navigation target")
  equal({ api.nvim_get_current_buf(), api.nvim_get_current_win(), api.nvim_list_wins() }, origin,
    "local queries preserve the active editor")
  assert(attachments[source] and updates[source], "composed public hooks invoke the original callbacks")
  assert(vim.json.encode(state.items), "outline snapshots contain plain data")
  equal(completed(query(source, {})).items, {}, "local sources use the document-symbol kind filter")

  state.items[1].name = "Changed snapshot"
  equal(completed(query(source)).items[1].name, "First", "query snapshots preserve the shared outline cache")
  api.nvim_buf_set_lines(source, 0, 1, false, { "# Updated" })
  equal(completed(query(source)).items[1].name, "Updated", "changedtick selects refreshed outline data")
  local empty = buffer("empty.md", "markdown", { "plain text" })
  local empty_state = completed(query(empty))
  equal({ empty_state.items, empty_state.pending, empty_state.errors }, { {}, 0, {} },
    "an empty real outline reaches a successful terminal state")
  local unsupported = buffer("unsupported.txt", "outline_unknown", { "plain text" })
  local unsupported_state = completed(query(unsupported))
  equal({ unsupported_state.items, unsupported_state.pending }, { {}, 0 },
    "an unsupported real outline reaches a terminal state")
  assert(unsupported_state.reason:find("No aerial backend for buffer", 1, true), vim.inspect(unsupported_state))
  completed(query(source))
  equal(status.get("outline", box), nil, "a later successful local query clears its failure status")

  local deferred = buffer("deferred.md", "outline_waiting", { "# Deferred", "", "## Kept" })
  local held = 0
  aerial.refetch_symbols = function(buf)
    equal(buf, deferred, "the asynchronous boundary keeps the requested source")
    held = held + 1
  end
  local cancelled, retained = query(deferred), query(deferred)
  wait_for("both local observers are waiting", function() return held == 2 end)
  equal(retained:snapshot().phase, "running", "local observers retain operation progress")
  cancelled:cancel()
  aerial.refetch_symbols = original_refresh
  vim.bo[deferred].filetype = "markdown"
  aerial.refetch_symbols(deferred)
  equal(#completed(retained).items, 2, "cancelling one observer preserves the other real Aerial query")
  equal({ cancelled:snapshot().phase, cancelled:snapshot().items }, { "cancelled", {} },
    "cancelled local queries ignore later outline publication")

  local routed = buffer("routed.md", "markdown", { "# Local heading" })
  local calls, fallback_calls = 0, 0
  local ready_result = {
    { name = "LanguageSymbol", kind = vim.lsp.protocol.SymbolKind.Function,
      location = { uri = vim.uri_from_bufnr(routed), range = {
        start = { line = 0, character = 2 }, ["end"] = { line = 0, character = 7 },
      } } },
  }
  local server = { id = 901, name = "outline-priority", initialized = false, offset_encoding = "utf-8",
    config = { root_dir = box }, supported = true }
  function server:supports_method(method, buf)
    equal({ method, buf }, { "textDocument/documentSymbol", routed }, "routing checks the document capability")
    return self.supported
  end
  function server:request(method, params, reply, buf)
    equal({ method, params.textDocument.uri, buf }, { "textDocument/documentSymbol", vim.uri_from_bufnr(routed), routed },
      "ready LSP receives the requested document")
    calls = calls + 1
    reply(nil, ready_result)
    return true, calls
  end
  function server:cancel_request() end
  spec.fallback = function(context)
    fallback_calls = fallback_calls + 1
    return original_fallback(context)
  end
  local probing = true
  backends.preparing = function(buf, workspace)
    if buf == routed then return probing end
    return original_preparing(buf, workspace)
  end
  local cold = query(routed)
  wait_for("backend probing enters preparation", function() return cold:snapshot().revision > 0 end)
  equal({ cold:snapshot().phase, calls, fallback_calls }, { "preparing", 0, 0 },
    "backend preparation delays outline even before an LSP client exists")
  probing, server.initialized, clients = false, true, { server }
  equal(completed(cold).items[1].name, "LanguageSymbol", "a ready client takes priority after backend preparation")
  equal(fallback_calls, 0, "backend startup reaches LSP before the local outline")

  server.initialized = false
  local preparing = query(routed)
  wait_for("LSP initialization enters preparation", function() return preparing:snapshot().revision > 0 end)
  equal({ preparing:snapshot().phase, calls, fallback_calls }, { "preparing", 1, 0 },
    "pending LSP initialization takes precedence over the local outline")
  server.initialized = true
  equal(completed(preparing).items[1].name, "LanguageSymbol", "initialization hands the query to its LSP source")
  equal(fallback_calls, 0, "LSP fulfillment owns the document result")
  ready_result = {}
  equal(completed(query(routed)).items, {}, "an empty capable LSP result remains authoritative")
  equal(fallback_calls, 0, "an empty capable LSP result completes its own query")
  server.supported = false
  equal(completed(query(routed)).items[1].name, "Local heading", "settled service selection enables the local fallback")
  equal(fallback_calls, 1, "local fallback starts after service preparation")

  clients, probing = {}, true
  local failed_probe = query(routed)
  wait_for("failed probe first waits for completion", function() return failed_probe:snapshot().revision > 0 end)
  equal({ failed_probe:snapshot().phase, fallback_calls }, { "preparing", 1 },
    "an active probe retains preparation while clients are absent")
  probing = false
  equal(completed(failed_probe).items[1].name, "Local heading", "a completed failed probe releases the local fallback")
  equal(fallback_calls, 2, "each settled local query has one fallback source")
end, debug.traceback)

for _, operation in ipairs(operations) do operation:cancel() end
analysis.ensure, vim.lsp.get_clients = original_ensure, original_clients
backends.preparing = original_preparing
aerial.refetch_symbols, spec.fallback = original_refresh, original_fallback
for _, buf in ipairs(buffers) do if api.nvim_buf_is_valid(buf) then api.nvim_buf_delete(buf, { force = true }) end end
vim.fn.delete(box, "rf")
assert(ok, err)
print(("analysis_outline: %d checks passed (real Aerial, empty and unsupported results, cancellation, hooks and LSP priority)"):format(checks))
