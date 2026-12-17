local M = {}
local catalog = require("editor.language.catalog")
local native = require("editor.language.providers.native")
local status = require("editor.language.status")
local text = require("editor.i18n").text

M.capabilities = native.capabilities
M.intellij_options = require("editor.language.providers.intellij").options

function M.binary(name)
  local definition = catalog.get(name)
  return definition and definition.binary(definition)
end

function M.available(name)
  local definition = catalog.get(name)
  if not definition then return false, text("Unknown backend", "后端尚未配置") end
  local ok, available, reason = pcall(function() return definition.available(definition, M.binary(name)) end)
  if not ok then return false, tostring(available) end
  return available, reason
end

function M.skipped(name, buf)
  local definition = catalog.get(name)
  return definition.skip and type(vim.lsp.config[name].root_dir) == "function" and definition.skip(buf)
end

function M.root(name, buf, fallback, ready)
  local definition = assert(catalog.get(name), name)
  local resolved, completed
  local function complete(root)
    if completed then return end
    resolved, completed = root, true
    if ready then
      if vim.in_fast_event() then vim.schedule(function() ready(root) end)
      else ready(root) end
    end
  end
  if M.skipped(name, buf) then return complete(nil) end
  local root = definition.root(definition, buf, fallback, complete)
  if type(root) == "string" then complete(root) end
  return resolved
end

function M.project_root(lang, buf, name)
  name = name or catalog.names(lang)[1]
  return name and M.root(name, buf)
end

function M.start_backend(name, buf, root, attach)
  local definition = assert(catalog.get(name), name)
  local binary = assert(M.binary(name), name)
  local available, reason = definition.available(definition, binary)
  assert(available, reason or name)
  local config = definition.prepare(definition, buf, root, binary)
  return definition.start(definition, config, buf, attach)
end

function M.enable(name, ready)
  local definition = assert(catalog.get(name), name)
  local binary = M.binary(name)
  if not binary then
    if ready then ready(false, text("Executable unavailable", "未找到可执行文件")) end
    return
  end
  local function complete(ok, reason)
    if ok and definition.enable then
      local enabled, err = pcall(definition.enable, definition, binary)
      if not enabled then ok, reason = false, tostring(err) end
    end
    if ready then ready(ok, reason) end
  end
  if definition.probe then definition.probe(definition, binary, complete)
  else complete(definition.available(definition, binary)) end
end

function M.setup()
  vim.lsp.config("*", { capabilities = M.capabilities() })
  for name, definition in pairs(catalog.definitions) do
    if definition.enable and definition.eager ~= false then M.enable(name) end
  end
end

local function matching(name, root)
  for _, client in ipairs(vim.lsp.get_clients({ name = name, _uninitialized = true })) do
    if client.config.root_dir == root and not client:is_stopped() then return client end
  end
end

function M.warm_server(name, root, marker, ready, active)
  local buf = vim.fn.bufadd(marker)
  local completed
  local function complete(id, reason, directory)
    if completed then return end
    completed = true
    if reason then status.startup_error(name, tostring(reason), directory or root) end
    if ready then ready(id, reason, directory) end
  end
  local function attempt(callback, directory)
    local ok, err = pcall(callback)
    if not ok then complete(nil, tostring(err), directory) end
  end
  local function start(dir)
    if not dir or active and not active() then return complete(nil, nil, dir) end
    attempt(function()
      local client = matching(name, dir)
      local id = client and client.id or M.start_backend(name, buf, dir, false)
      complete(id, nil, dir)
    end, dir)
  end
  local function enabled(ok, reason)
    if not ok then return complete(nil, reason) end
    if active and not active() then return complete(nil) end
    attempt(function() M.root(name, buf, root, start) end)
  end
  attempt(function() M.enable(name, enabled) end)
end

return M
