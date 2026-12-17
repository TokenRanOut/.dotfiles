local M = {}
local native = require("editor.language.providers.native")

M.super = {
  method = "java/findLinks",
  params = function(position) return { type = "superImplementation", position = position } end,
  results = function(locations) return locations or {} end,
  fallback = function(err, locations)
    if err then return err.code == vim.lsp.protocol.ErrorCodes.MethodNotFound end
    return not locations or #locations == 0
  end,
}

local function maven_settings_path(root)
  local config = vim.fs.joinpath(root, ".mvn", "maven.config")
  if vim.fn.filereadable(config) == 0 then return end
  local args = vim.fn.readfile(config)
  for i, arg in ipairs(args) do
    arg = vim.trim(arg)
    local path
    if arg == "-s" or arg == "--settings" then path = args[i + 1]
    else path = arg:match("^%-%-settings[= ]+(.+)") or arg:match("^%-s%s*(.+)") end
    if path then
      path = vim.trim(path)
      if vim.fn.isabsolutepath(path) == 0 then path = vim.fs.joinpath(root, path) end
      if vim.fn.filereadable(path) == 1 then return path end
    end
  end
end

local function settings(root)
  local maven = maven_settings_path(root)
  local runtime = require("editor.language.jdt_runtime").project(root)
  return { java = { configuration = {
    maven = maven and { userSettings = maven } or nil,
    runtimes = runtime and { runtime } or nil,
  } } }
end

local function command(binary, root)
  local java = require("editor.language.jdt_runtime").resolve()
  local data = vim.fs.joinpath(vim.fn.stdpath("cache"), "jdtls", vim.fn.sha256(root):sub(1, 24))
  local cmd = { binary, "--java-executable", java, "--jvm-arg=-Djava.import.generatesMetadataFilesAtProjectRoot=false" }
  local lombok = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "packages", "jdtls", "lombok.jar")
  if vim.fn.filereadable(lombok) == 1 then cmd[#cmd + 1] = "--jvm-arg=-javaagent:" .. lombok end
  vim.list_extend(cmd, { "-data", data })
  return cmd
end

function M.prepare(definition, _, root, binary)
  local cmd = command(binary, root)
  local config = settings(root)
  return native.observe({
    name = definition.name, root_dir = root, capabilities = native.capabilities(), cmd = cmd,
    init_options = { settings = config }, settings = config,
  })
end

function M.start(_, config, buf, attach)
  return vim.api.nvim_buf_call(buf, function()
    return require("jdtls").start_or_attach(config, nil, { bufnr = buf, attach = attach })
  end)
end

return M
