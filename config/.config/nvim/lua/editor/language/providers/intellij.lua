local M = {}
local native = require("editor.language.providers.native")
local jvm = require("editor.language.providers.jvm")
local suffix = vim.fn.has("win32") == 1 and ".exe" or ""

M.super = {
  method = "intellij/superDeclarations",
  params = function(position)
    return { textDocument = position.textDocument, positions = { position.position }, enclosing = false }
  end,
  results = function(entries)
    local locations = {}
    local entry = entries and entries[1]
    for _, target in ipairs(entry and entry.targets or {}) do locations[#locations + 1] = target.location end
    return locations
  end,
  fallback = function(err)
    return err ~= nil and err.code == vim.lsp.protocol.ErrorCodes.MethodNotFound
  end,
}

function M.binary()
  local kotlin, mason_kotlin = require("editor.language.providers.kotlin").binaries()
  -- Query the installed and bundled locations without triggering lazy.nvim setup.
  local data = vim.fn.stdpath("data")
  local launcher = "intellij-server" .. suffix
  for _, path in ipairs({
    vim.fs.joinpath(data, "intellij-server", "server", "bin", launcher),
    vim.fs.joinpath(data, "lazy", "intellij-server.nvim", "server", "bin", launcher),
    vim.fn.exepath("intellij-server"),
  }) do
    local binary = jvm.binary(path)
    if binary and binary ~= kotlin and binary ~= mason_kotlin then
      if vim.fn.executable(vim.fs.joinpath(vim.fs.dirname(binary), "lsp-router" .. suffix)) == 1 then return binary end
    end
  end
end

function M.options(binary)
  binary = binary or M.binary()
  return {
    autostart = false, filetypes = { "java", "kotlin" }, connection = { mode = "router" }, server_path = binary,
    -- Router distributions from 1.0.86 accept fromWorkspace during initialization.
    fork_from_workspace = binary and require("editor.language.index_reuse").source or nil,
    root_dir = function(buf) return jvm.root(nil, buf) end, capabilities = native.capabilities(),
    folding = { enabled = false }, navigation = { enabled = false },
    build_log = { open_on_start = false, open_on_failure = false },
  }
end

function M.prepare(_, _, _, binary)
  return M.options(binary)
end

function M.setup(config)
  local intellij = require("intellij-server")
  intellij.setup(config or M.options())
  -- FileType registration needs nonempty patterns on 0.13. The plugin also
  -- reads this list later to attach open files, which our backend selector owns.
  intellij.config.filetypes = {}
end

function M.start(_, config, buf)
  local intellij = require("intellij-server")
  if intellij.config.server_path ~= config.server_path then
    M.setup(config)
  end
  vim.fn.bufload(buf)
  return intellij.start(buf)
end

return M
