local M = {}
local text = require("editor.i18n").text
local minimum = 25 -- Eclipse platform bundles shipped with Mason's JDT LS 1.63.
local cached, cached_setting

local function major(version)
  return tonumber(version:match("^1%.(%d+)") or version:match("^(%d+)"))
end

local function installed_version(home)
  local file = io.open(home .. "/release", "r")
  if not file then return end
  local version
  for line in file:lines() do
    version = line:match('^JAVA_VERSION="([^"]+)"')
    if version then break end
  end
  file:close()
  if version then return major(version) end
end

local function global_candidates()
  local home = vim.uv.os_homedir()
  local patterns = {
    home .. "/Library/Java/JavaVirtualMachines/*/Contents/Home",
    "/Library/Java/JavaVirtualMachines/*/Contents/Home",
    home .. "/.sdkman/candidates/java/*",
    "/usr/lib/jvm/*",
  }
  local candidates, seen = {}, {}
  for _, pattern in ipairs(patterns) do
    for _, directory in ipairs(vim.fn.glob(pattern, false, true)) do
      local java = vim.uv.fs_realpath(directory .. "/bin/java")
      if java and not seen[java] and vim.fn.executable(java) == 1 then
        seen[java] = true
        local version = installed_version(directory)
        if version and version >= minimum then
          candidates[#candidates + 1] = { java = java, version = version, order = #candidates + 1 }
        end
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.version == b.version then return a.order < b.order end
    return a.version < b.version
  end)
  return candidates
end

local function java_version(java)
  if vim.fn.executable(java) ~= 1 then return end
  local result = vim.system({ java, "-version" }, { text = true }):wait(5000)
  local version = ((result.stderr or "") .. (result.stdout or "")):match('version "([^"]+)"')
  if result.code == 0 and version then return major(version) end
end

local function project_candidate(root)
  local stop = vim.fs.root(root, ".git") or root
  local dir = root
  while dir do
    local file = vim.fs.joinpath(dir, ".sdkmanrc")
    if vim.fn.filereadable(file) == 1 then
      for _, line in ipairs(vim.fn.readfile(file)) do
        local value = line:match("^%s*java%s*=%s*(.*)$")
        if value then
          value = vim.trim((value:gsub("%s+#.*$", "")))
          if not value:match("^[%w][%w._+%-]*$") then
            error(text("Invalid Java candidate in ", "Java 候选版本格式有误：") .. file .. ": " .. value, 0)
          end
          return value, file
        end
      end
    end
    if dir == stop then break end
    dir = vim.fs.dirname(dir)
  end
end

function M.project(root)
  local candidate, file = project_candidate(root)
  local home = vim.env.JAVA_HOME
  if candidate then
    local sdkman = vim.env.SDKMAN_DIR or vim.fs.joinpath(vim.uv.os_homedir(), ".sdkman")
    local candidates = vim.env.SDKMAN_CANDIDATES_DIR or vim.fs.joinpath(sdkman, "candidates")
    home = vim.fs.joinpath(candidates, "java", candidate)
  end
  if not home or home == "" then return end
  local path = vim.uv.fs_realpath(home)
  local version
  if path and vim.fn.executable(path .. "/bin/javac") == 1 and vim.fn.executable(path .. "/bin/java") == 1 then
    version = installed_version(path) or java_version(path .. "/bin/java")
  end
  if version then
    local prefix = version <= 5 and "J2SE-" or "JavaSE-"
    local level = version <= 8 and ("1." .. version) or tostring(version)
    return { name = prefix .. level, path = path, default = true }
  end
  if candidate then
    error(text("Project JDK unavailable: ", "项目 JDK 缺失或无效：") .. candidate .. " (" .. file .. ")", 0)
  end
end

function M.resolve()
  local setting = vim.g.editor_jdtls_java
  if cached and setting == cached_setting and vim.fn.executable(cached) == 1 then return cached end
  local java
  if setting ~= nil and setting ~= "" then
    local path = type(setting) == "string" and vim.fs.normalize(setting)
    if path and vim.fn.isabsolutepath(path) == 1 then java = vim.uv.fs_realpath(path) end
    if not java or (java_version(java) or 0) < minimum then
      error(text("Set vim.g.editor_jdtls_java to an absolute Java 25+ executable: ",
        "请将 vim.g.editor_jdtls_java 设为 Java 25+ 可执行文件的绝对路径：") .. tostring(setting), 0)
    end
  else
    for _, candidate in ipairs(global_candidates()) do
      if (java_version(candidate.java) or 0) >= minimum then java = candidate.java; break end
    end
    if not java then
      error(text("JDT LS needs a global JDK 25+. Install one or set vim.g.editor_jdtls_java.",
        "JDT LS 需要全局 JDK 25+。请安装或设置 vim.g.editor_jdtls_java。"), 0)
    end
  end
  cached, cached_setting = java, setting
  return java
end

return M
