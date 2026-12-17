local M = {}
local configured = {}
local observed = setmetatable({}, { __mode = "k" })
local text = require("editor.i18n").text

function M.executable(path)
  -- Toolchain proxies select their command through the invocation name.
  if path and path ~= "" and vim.fn.executable(path) == 1 then return path end
end

function M.binary(definition)
  return definition.command and M.executable(vim.fn.exepath(definition.command))
end

function M.available(_, binary)
  local available = binary ~= nil and binary ~= ""
  return available, not available and text("Executable unavailable", "未找到可执行文件") or nil
end

function M.capabilities()
  return require("blink.cmp").get_lsp_capabilities()
end

function M.observe(config)
  local original = config.on_init
  if original and observed[original] then return config end
  config.on_init = function(client, result)
    if original then original(client, result) end
    require("editor.language.status").started(client)
  end
  observed[config.on_init] = true
  return config
end

function M.root(definition, buf, fallback, ready)
  local config = assert(vim.lsp.config[definition.name], definition.name)
  if type(config.root_dir) == "function" then return config.root_dir(buf, ready) end
  return config.root_dir or (config.root_markers and vim.fs.root(buf, config.root_markers)) or fallback
end

function M.prepare(definition, _, root)
  local config = vim.deepcopy(assert(vim.lsp.config[definition.name], definition.name))
  config.name = definition.name
  if root then config.root_dir = root end
  return M.observe(config)
end

function M.start(_, config, buf, attach)
  return vim.lsp.start(config, { bufnr = buf, attach = attach, reuse_client = config.reuse_client })
end

function M.enable(definition, binary)
  if not configured[definition.name] then
    vim.lsp.config(definition.name, definition.prepare(definition, nil, nil, binary))
    configured[definition.name] = true
  end
  if not vim.lsp.is_enabled(definition.name) then vim.lsp.enable(definition.name) end
end

return M
