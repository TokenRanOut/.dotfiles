local api = vim.api
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local symbols = require("editor.analysis.symbols")
local documents = require("editor.analysis.documents")
local source_rank = require("editor.analysis.source_rank")
local box = vim.fn.tempname()
local root = box .. "/project"
local entries = {
  { "src/source.py", "Source", 1 },
  { "tests/test_source.py", "ProjectTest", 2 },
  { "test_root.py", "RootTest", 2 },
  { "src/integrationTest/java/Worker.java", "IntegrationTest", 2 },
  { ".venv/lib/python3.13/site-packages/pkg/test_dependency.py", "VirtualDependency", 3 },
  { "lib/python/site-packages/pkg/dependency.py", "InstalledDependency", 3 },
  { "node_modules/pkg/index.js", "NodeDependency", 3 },
  { "vendor/pkg/source.go", "VendorDependency", 3 },
  { "../external.py", "ExternalSource", 3 },
}
local span = { start = { line = 0, character = 0 }, ["end"] = { line = 0, character = 1 } }
local expected, replies, hierarchy = {}, {}, {}
for _, entry in ipairs(entries) do
  local path = vim.fs.normalize(root .. "/" .. entry[1])
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({ entry[2] .. "()" }, path)
  local uri = vim.uri_from_fname(path)
  expected[entry[2]] = entry[3]
  replies[#replies + 1] = { name = entry[2], kind = vim.lsp.protocol.SymbolKind.Function,
    location = { uri = uri, range = span } }
  hierarchy[#hierarchy + 1] = { name = entry[2], kind = vim.lsp.protocol.SymbolKind.Function,
    uri = uri, range = span, selectionRange = span }
end
local buf = vim.fn.bufadd(root .. "/src/source.py")
vim.fn.bufload(buf)
local context = { buf = buf, cursor = { 1, 0 }, worktree = root, session_directory = box }
local operations, checks = {}, 0

local function equal(actual, value, label)
  checks = checks + 1
  assert(vim.deep_equal(actual, value), label .. "\n" .. vim.inspect(actual))
end

local server = { id = 801, name = "source-rank-fixture", offset_encoding = "utf-8", config = { root_dir = root } }
function server:request(method, _, reply)
  if method == "workspace/symbol" then
    reply(nil, replies)
  elseif method == "textDocument/prepareCallHierarchy" then
    reply(nil, { hierarchy[1] })
  else
    local calls = {}
    for _, item in ipairs(hierarchy) do
      calls[#calls + 1] = method == "callHierarchy/incomingCalls"
        and { from = item, fromRanges = { span } } or { to = item, fromRanges = { span } }
    end
    reply(nil, calls)
  end
  return true, 1
end
function server:cancel_request() end

local function query(driver, request)
  local operation = driver.start(request, context, {
    ensure = function() end, services = function() return { server }, false end,
  })
  operations[#operations + 1] = operation
  assert(vim.wait(2000, function() return operation:snapshot().phase == "completed" end, 5), "source query completes")
  local state = operation:snapshot()
  equal(state.errors, {}, "source classification keeps successful query results")
  return state.items
end

local function ranks(items)
  local values = {}
  for _, item in ipairs(items) do values[item.name] = item.source_rank end
  return values
end

local ok, err = xpcall(function()
  local project = query(symbols, { kind = "workspace_symbols", cwd = box })
  equal(ranks(project), { Source = 1, ProjectTest = 2, RootTest = 2, IntegrationTest = 2 },
    "default workspace scope retains source and project tests")
  local expanded = query(symbols, { kind = "workspace_symbols", scope = "project_and_dependencies" })
  equal(ranks(expanded), expected, "workspace dependency scope uses shared source facts")
  for _, kind in ipairs({ "incoming_calls", "outgoing_calls" }) do
    local calls = query(documents, { kind = kind, scope = "project" })
    equal(ranks(calls), expected, "call queries retain all locations and classify Python environments as dependencies")
  end

  for _, path in ipairs({
    "test/source.py", "__tests__/source.js", "spec/source.rb", "specs/source.rb",
    "src/unitTest/java/Source.java", "source.test.ts", "source_spec.rb", "test_source.py", "SourceTest.java", "SourceTests.kt",
  }) do
    path = root .. "/" .. path
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ "Test()" }, path)
    equal(source_rank.rank(root, vim.uri_from_fname(path)), 2, "existing test-file rules share one classification")
  end
  equal(source_rank.rank(root, "jdt://contents/library/Source.class"), 3, "external resource schemes use dependency rank")
  equal(source_rank.rank(nil, replies[1].location.uri), 3, "source classification requires a project boundary")
end, debug.traceback)

for _, operation in ipairs(operations) do operation:cancel() end
api.nvim_buf_delete(buf, { force = true })
vim.fn.delete(box, "rf")
assert(ok, err)
print(("analysis_sources: %d checks passed (workspace scope, call facts, test naming and Python dependencies)"):format(checks))
