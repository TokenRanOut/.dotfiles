local M = {}
local markers = {
  { "gradlew", "mvnw", "settings.gradle", "settings.gradle.kts", ".git" },
  { "pom.xml", "build.gradle", "build.gradle.kts", ".idea", "WORKSPACE", "WORKSPACE.bazel" },
}

function M.binary(path)
  local entry = require("editor.language.providers.native").executable(path)
  -- JVM distributions locate sibling launchers and package resources by their physical path.
  return entry and (vim.uv.fs_realpath(entry) or entry)
end

function M.root(_, buf, fallback)
  return fallback or require("editor.project.context").build_root(buf)
    or vim.fs.root(buf, markers) or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
end

return M
