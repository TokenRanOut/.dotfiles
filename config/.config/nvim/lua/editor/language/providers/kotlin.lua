local M = {}
local native = require("editor.language.providers.native")
local jvm = require("editor.language.providers.jvm")
local suffix = vim.fn.has("win32") == 1 and ".exe" or ""

function M.binaries()
  local alias = jvm.binary(vim.fn.exepath("kotlin-lsp"))
  local mason = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
  -- Mason's kotlin-lsp package exports an IntelliJ-named executable for Kotlin.
  local package_dir = vim.uv.fs_realpath(vim.fs.joinpath(mason, "packages", "kotlin-lsp"))
  local binary = jvm.binary(vim.fs.joinpath(mason, "bin", "intellij-server" .. suffix))
  if package_dir and binary and vim.fs.relpath(package_dir, binary) then return alias, binary end
  return alias
end

function M.binary()
  local alias, managed = M.binaries()
  return alias or managed
end

function M.prepare(definition, buf, root, binary)
  local config = native.prepare(definition, buf, root)
  config.cmd = { binary, "--stdio" }
  return config
end

return M
