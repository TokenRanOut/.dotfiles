-- nvim -u NONE -i NONE -n -l tests/jdt_startup.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local config = vim.fs.dirname(vim.fs.dirname(script))
if not arg[1] then
  local box = vim.fn.tempname()
  vim.fn.mkdir(box, "p")
  box = assert(vim.uv.fs_realpath(box))
  local result = vim.system({ vim.v.progpath, "-u", "NONE", "-i", "NONE", "-n", "-l", script, box }, {
    text = true, env = { XDG_STATE_HOME = box .. "/state", XDG_CACHE_HOME = box .. "/cache" },
  }):wait(150000)
  vim.fn.delete(box, "rf")
  assert(result.code == 0, (result.stderr or "") .. (result.stdout or ""))
  print("jdt_startup: real setup, Java runtime, Maven settings and Lombok generated accessor passed")
  return
end

local box = arg[1]
vim.opt.runtimepath:prepend(config)
local data = vim.fn.stdpath("data")
for _, plugin in ipairs({ "nvim-jdtls", "blink.cmp", "nvim-lspconfig" }) do
  vim.opt.runtimepath:append(data .. "/lazy/" .. plugin)
end
vim.env.PATH = data .. "/mason/bin:" .. vim.env.PATH
local lombok = data .. "/mason/packages/jdtls/lombok.jar"
assert(vim.fn.filereadable(lombok) == 1, "Mason jdtls with lombok.jar is required")
local root = box .. "/project"
vim.fn.mkdir(root .. "/src/main/java/example", "p")
vim.fn.mkdir(root .. "/.mvn", "p")
vim.fn.mkdir(root .. "/.git", "p")
local java = require("editor.language.jdt_runtime").resolve()
local java_home = vim.fs.dirname(vim.fs.dirname(java))
vim.env.SDKMAN_CANDIDATES_DIR = box .. "/candidates"
vim.fn.mkdir(box .. "/candidates/java", "p")
assert(vim.uv.fs_symlink(java_home, box .. "/candidates/java/fixture-jdk"))
vim.fn.writefile({ "java=fixture-jdk" }, root .. "/.sdkmanrc")
vim.fn.writefile({ "-s", "settings.xml" }, root .. "/.mvn/maven.config")
vim.fn.writefile({ "<settings><offline>true</offline></settings>" }, root .. "/settings.xml")
vim.fn.writefile({
  '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion>',
  "<groupId>fixture</groupId><artifactId>lombok</artifactId><version>1</version>",
  "<properties><maven.compiler.source>17</maven.compiler.source><maven.compiler.target>17</maven.compiler.target></properties>",
  "<dependencies><dependency><groupId>org.projectlombok</groupId><artifactId>lombok</artifactId>",
  "<version>local</version><scope>system</scope><systemPath>" .. lombok .. "</systemPath>",
  "</dependency></dependencies></project>",
}, root .. "/pom.xml")
local path = root .. "/src/main/java/example/Model.java"
vim.fn.writefile({
  "package example;",
  "import lombok.Data;",
  "@Data public class Model {",
  "  private String value;",
  "  public String read() { return getValue(); }",
  "}",
}, path)
vim.cmd.edit(vim.fn.fnameescape(path))
vim.bo.filetype = "java"
assert(require("editor.language.preferences").set("java", root, "global", "jdtls"))
require("editor.analysis").setup()
local backends = require("editor.language.backends")
assert(vim.wait(90000, function() return backends.current() ~= nil end, 100), "JDT initialization timed out")
local client = assert(backends.current())
assert(client.name == "jdtls")
assert(client.config.cmd[3] == java, "Server launch uses the resolved Java executable")
assert(client.config.settings.java.configuration.runtimes[1].path == java_home, "Project JDK reached JDT")
assert(vim.tbl_contains(client.config.cmd, "--jvm-arg=-javaagent:" .. lombok), "Lombok agent reached process startup")
assert(client.config.settings.java.configuration.maven.userSettings == root .. "/settings.xml", "Maven settings reached JDT")
local hover
assert(vim.wait(45000, function()
  local response = client:request_sync("textDocument/hover", {
    textDocument = { uri = vim.uri_from_fname(path) }, position = { line = 4, character = 33 },
  }, 5000, 0)
  hover = response and response.result
  return hover and vim.inspect(hover):find("getValue", 1, true) and vim.inspect(hover):find("String", 1, true)
end, 1000), "Generated accessor hover: " .. vim.inspect(hover))
for _, diagnostic in ipairs(vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })) do
  assert(not diagnostic.message:find("getValue", 1, true), diagnostic.message)
end
client:stop()
vim.wait(5000, function() return client:is_stopped() end)
print("jdt_startup: real setup, Java runtime, Maven settings and Lombok generated accessor passed")
