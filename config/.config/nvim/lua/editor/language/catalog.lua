local M = { definitions = {}, choices = {}, singles = {}, labels = {}, commands = {}, kinds = {}, languages = {}, filetypes = {} }
local native = require("editor.language.providers.native")
local jvm = require("editor.language.providers.jvm")
local intellij = require("editor.language.providers.intellij")
local jdtls = require("editor.language.providers.jdtls")
local kotlin = require("editor.language.providers.kotlin")
local rust = require("editor.language.providers.rust")

-- The pinned ts_ls resolver returns synchronously without calling on_dir for Deno.
local function typescript_skip(buf)
  if not vim.fs.root(buf, { "deno.json", "deno.jsonc", "deno.lock" }) then return false end
  local accepted = false
  vim.lsp.config.ts_ls.root_dir(buf, function() accepted = true end)
  return not accepted
end

local function python_root(_, buf, fallback)
  return fallback or vim.fs.root(buf, { require("editor.project.context").python_markers, ".git" })
    or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
end

local jvm_native = { setting = "editor_java_backend", value = "native" }
local definitions = {
  {
    name = "intellij-server", label = "IntelliJ", filetypes = { "java", "kotlin" },
    discovery = { jvm = { "java" }, kotlin = { "kotlin" } }, lifecycle = "managed", async_start = true,
    automatic = { setting = "editor_java_backend", value = "intellij", force = true },
    binary = intellij.binary, root = jvm.root, prepare = intellij.prepare, start = intellij.start,
    queries = { super = intellij.super },
  },
  {
    name = "jdtls", label = "Eclipse JDT LS", filetypes = { "java" }, command = "jdtls",
    lifecycle = "managed", automatic = jvm_native, root = jvm.root, prepare = jdtls.prepare, start = jdtls.start,
    queries = { super = jdtls.super },
  },
  {
    name = "kotlin_lsp", label = "Kotlin LSP", filetypes = { "kotlin" }, lifecycle = "managed",
    automatic = jvm_native, binary = kotlin.binary, root = jvm.root, prepare = kotlin.prepare,
  },
  {
    name = "kotlin_language_server", label = "Kotlin Language Server", filetypes = { "kotlin" },
    command = "kotlin-language-server", lifecycle = "managed", automatic = jvm_native, root = jvm.root,
  },
  {
    name = "basedpyright", label = "BasedPyright", filetypes = { "python" }, command = "basedpyright-langserver",
    discovery = { python = { "python" } }, lifecycle = "managed", root = python_root,
  },
  {
    name = "pyright", label = "Pyright", filetypes = { "python" }, command = "pyright-langserver",
    lifecycle = "managed", root = python_root,
  },
  {
    name = "pylsp", label = "Python LSP Server", filetypes = { "python" }, command = "pylsp",
    lifecycle = "managed", root = python_root,
  },
  { name = "gopls", command = "gopls", filetypes = { "go" }, discovery = { gopls = { "go" } } },
  {
    name = "rust_analyzer", command = "rust-analyzer", filetypes = { "rust" }, discovery = { rust_analyzer = { "rust" } },
    eager = false, available = rust.available, probe = rust.probe,
    skip = function() return vim.fn.executable("cargo") ~= 1 end,
  },
  {
    name = "ts_ls", command = "typescript-language-server",
    skip = typescript_skip,
    filetypes = { "typescript", "javascript", "typescriptreact", "javascriptreact" },
    languages = { "typescript", "javascript" }, discovery = { ts_ls = { "typescript", "javascript" } },
  },
  {
    name = "clangd", command = "clangd", filetypes = { "c", "cpp", "objc", "objcpp" },
    languages = { "c", "cpp" }, discovery = { clangd = { "c", "cpp" } },
  },
  { name = "lua_ls", command = "lua-language-server", filetypes = { "lua" }, discovery = { lua_ls = { "lua" } } },
  { name = "zls", command = "zls", filetypes = { "zig" }, discovery = { zls = { "zig" } } },
  { name = "bashls", command = "bash-language-server", filetypes = { "sh" } },
  { name = "jsonls", command = "vscode-json-language-server", filetypes = { "json", "jsonc" }, languages = { "json" } },
  { name = "yamlls", command = "yaml-language-server", filetypes = { "yaml" } },
  { name = "html", command = "vscode-html-language-server", filetypes = { "html" } },
  { name = "cssls", command = "vscode-css-language-server", filetypes = { "css" } },
  { name = "taplo", command = "taplo", filetypes = { "toml" } },
  { name = "marksman", command = "marksman", filetypes = { "markdown" } },
}

local by_language = {}
local function add_once(items, item)
  if not vim.tbl_contains(items, item) then items[#items + 1] = item end
end

for _, definition in ipairs(definitions) do
  definition.lifecycle = definition.lifecycle or "native"
  definition.label = definition.label or definition.name
  definition.binary = definition.binary or native.binary
  definition.available = definition.available or native.available
  definition.root = definition.root or native.root
  definition.prepare = definition.prepare or native.prepare
  definition.start = definition.start or native.start
  if definition.lifecycle == "native" then definition.enable = definition.enable or native.enable end
  M.definitions[definition.name] = definition
  M.labels[definition.name], M.commands[definition.name] = definition.label, definition.command
  for _, lang in ipairs(definition.filetypes) do
    by_language[lang] = by_language[lang] or {}
    by_language[lang][#by_language[lang] + 1] = definition.name
    add_once(M.filetypes, lang)
  end
  for _, lang in ipairs(definition.languages or definition.filetypes) do add_once(M.languages, lang) end
  for kind, languages in pairs(definition.discovery or {}) do
    M.kinds[kind] = M.kinds[kind] or {}
    for _, lang in ipairs(languages) do add_once(M.kinds[kind], lang) end
  end
end
for lang, names in pairs(by_language) do
  if #names == 1 then M.singles[lang] = names[1] else M.choices[lang] = names end
end

function M.get(name)
  return M.definitions[name]
end

function M.names(lang)
  return by_language[lang] or {}
end

function M.managed(lang)
  local definition = M.get(M.names(lang)[1])
  return definition and definition.lifecycle == "managed" or false
end

return M
