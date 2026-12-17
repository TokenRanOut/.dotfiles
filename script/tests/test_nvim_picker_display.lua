local display = require("config.picker-display")
local fzf = require("fzf-lua")
local root = vim.fn.getcwd()
local cases = {
  { "order-service/src/main/java/com/shop/service/OrderService.java", "Source" },
  { "order-service/src/test/java/com/shop/service/OrderServiceTest.java", "Test" },
  { "order-service/src/integrationTest/java/com/shop/OrderServiceIT.java", "Test" },
  { "order-service/src/commonTest/kotlin/com/shop/OrderTest.kt", "Test" },
  { "order-service/src/main/java/com/shop/config/OrderConfiguration.java", "Source" },
  { "tests/service_test.go", "Test" },
  { "src/order.spec.ts", "Test" },
  { "order-service/src/main/resources/application.yml", "Resource" },
  { "config/application.yml", "Config" },
  { "pom.xml", "Config" },
  { "README.md", "File" },
  { "module with spaces/src/main/java/Order Service.java", "Source" },
}

for _, case in ipairs(cases) do
  local path = root .. "/" .. case[1]
  local name, context, kind = display.describe(path, root)
  assert(kind == case[2], path .. ": " .. kind)
  assert(name == vim.fs.basename(path), path)
  assert(not context:find(root, 1, true), context)
  local encoded = display.format_path(path, { cwd = root })
  for _, suffix in ipairs({ "", ":82:3:order.process()", ":35:7:message\twith\ttabs" }) do
    assert(display.restore_path(encoded .. suffix) == path .. suffix, path)
  end
end
assert(display.classify("/workspace/other/src/main/java/Order.java", root) == "External")
assert(display.classify("/Users/user/.m2/repository/library.jar", root) == "External")
assert(display.classify("jdt://contents/library.jar/pkg/Order.class?metadata", root) == "External")

local config = require("fzf-lua.config")
local make_entry = require("fzf-lua.make_entry")
for _, provider in ipairs({
  "files", "buffers", "oldfiles", "grep", "lsp", "diagnostics",
  "quickfix", "loclist",
}) do
  local opts = config.normalize_opts({ cwd = root }, provider)
  assert(opts.formatter == "source_path", provider)
  local raw = root .. "/order-service/src/main/java/com/shop/service/OrderService.java:82:3:order.process()"
  local entry = make_entry.file(raw, opts)
  assert(entry:find("[Source] OrderService.java", 1, true), provider .. ": " .. entry)
  local restored = opts._fmt.from(entry, opts)
  assert(restored:find("OrderService.java:82:3:order.process()", 1, true), provider .. ": " .. restored)
end

local opts = config.normalize_opts({ cwd = root }, "files")
local original = root .. "/order-service/src/main/java/com/shop/service/OrderService.java"
local entry = make_entry.file(original, opts)
for _, query in ipairs({ "OrderService", "Source", "com/shop", "src/main/java" }) do
  local result = vim.system({
    "fzf", "--delimiter=\\t", "--with-nth=" .. opts.fzf_opts["--with-nth"],
    "--nth=..", "--filter=" .. query,
  }, { stdin = entry .. "\n", text = true }):wait()
  assert(result.code == 0, query .. ": " .. result.stderr)
  assert(display.restore_path(result.stdout:gsub("\n$", "")) == original:sub(#root + 2), query)
end
assert(type(fzf.lsp_type_super) == "function")
assert(type(fzf.lsp_type_sub) == "function")
assert(type(fzf.lsp_outgoing_calls) == "function")
print("PASS: classifications, reversible paths, provider options, full-path filtering")
