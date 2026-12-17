-- nvim -u NONE -i NONE -n -l tests/project_jdk.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local runtime = require("editor.language.jdt_runtime")
local tmp = vim.fn.tempname()

local function suite()
  local root = tmp .. "/repo"
  local module = root .. "/module"
  local candidates = tmp .. "/candidates"
  vim.fn.mkdir(root .. "/.git", "p")
  vim.fn.mkdir(module, "p")
  vim.env.SDKMAN_CANDIDATES_DIR = candidates
  local function install(id, version)
    local path = candidates .. "/java/" .. id
    vim.fn.mkdir(path .. "/bin", "p")
    for _, cmd in ipairs({ "java", "javac" }) do
      assert(vim.uv.fs_symlink("/usr/bin/true", path .. "/bin/" .. cmd))
    end
    vim.fn.writefile({ 'JAVA_VERSION="' .. version .. '"' }, path .. "/release")
    return vim.uv.fs_realpath(path)
  end
  local eight = install("8-example", "1.8.0_504")
  local eleven = install("11-example", "11.0.22")
  vim.env.JAVA_HOME = eleven
  vim.fn.writefile({ "java=8-example" }, tmp .. "/.sdkmanrc")
  assert(runtime.project(module).path == eleven, "stop at worktree boundary")
  vim.fn.writefile({ "# SDKMAN", "maven=3.9", " java = 8-example # JDK " }, root .. "/.sdkmanrc")
  assert(vim.deep_equal(runtime.project(module), { name = "JavaSE-1.8", path = eight, default = true }))
  vim.fn.writefile({ "gradle=8" }, module .. "/.sdkmanrc")
  assert(runtime.project(module).path == eight, "nearest Java declaration")
  vim.fn.writefile({ "java=11-example" }, module .. "/.sdkmanrc")
  assert(runtime.project(module).name == "JavaSE-11")
  for _, invalid in ipairs({ "missing", "../escape", "" }) do
    vim.fn.writefile({ "java=" .. invalid }, module .. "/.sdkmanrc")
    local ok, err = pcall(runtime.project, module)
    assert(not ok and err:find(module .. "/.sdkmanrc", 1, true), "report invalid project JDK")
  end
  vim.fn.delete(root .. "/.sdkmanrc")
  vim.fn.delete(module .. "/.sdkmanrc")
  vim.env.JAVA_HOME = nil
  assert(runtime.project(module) == nil, "allow server default")
end

local ok, err = xpcall(suite, debug.traceback)
vim.fn.delete(tmp, "rf")
assert(ok, err)
print("project_jdk: worktree boundary, SDKMAN declarations and environment fallback passed")
