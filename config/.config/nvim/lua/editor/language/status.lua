local M = {}
local text = require("editor.i18n").text
local current, seen = {}, {}
local license = "No active JetBrains license"
local grace = "JetBrains license in grace period"

local function identity(client, root)
  local name = type(client) == "string" and client or client.name
  if type(client) == "table" then root = root or client.root_dir or vim.tbl_get(client, "config", "root_dir") end
  return name, root and (vim.uv.fs_realpath(root) or vim.fs.normalize(root)) or ""
end

local function label(message)
  if message == license then return text(license, "JetBrains 许可证未激活") end
  if message == grace then return text(grace, "JetBrains 许可证处于宽限期") end
  return message
end

local function brief(message)
  return vim.fn.strchars(message) > 100 and vim.fn.strcharpart(message, 0, 99) .. "…" or message
end

local function record(client, message, root, notify, source)
  local name, key = identity(client, root)
  message = vim.trim(message:gsub("%s+", " "))
  if name == "intellij-server" and message:lower():find(license:lower(), 1, true) then message = license end
  current[name] = current[name] or {}
  current[name][key] = current[name][key] or {}
  current[name][key][source] = message
  local event = name .. "\0" .. message
  local description = brief(label(message))
  if notify and not seen[event] then vim.notify(name .. ": " .. description, vim.log.levels.WARN) end
  if notify then seen[event] = true end
  return description
end

function M.report(client, message, root)
  local source = message:lower():find(license:lower(), 1, true) or message == grace
  return record(client, message, root, true, source and "authorization" or "startup")
end

function M.startup_error(client, message, root)
  return record(client, message, root, true, "startup")
end

function M.switch_error(client, message, root)
  return record(client, message, root, true, "switch")
end

function M.query_error(client, message)
  return record(client, message, nil, false, "query")
end

function M.clear(client, root)
  local name, key = identity(client, root)
  if current[name] then current[name][key] = nil end
end

local function clear_source(client, root, source)
  local name, key = identity(client, root)
  local entry = vim.tbl_get(current, name, key)
  if entry then entry[source] = nil end
end

function M.clear_query(client, root)
  clear_source(client, root, "query")
end

function M.clear_startup(client, root)
  clear_source(client, root, "startup")
end

function M.clear_switch(client, root)
  clear_source(client, root, "switch")
end

function M.get(name, root)
  local _, key = identity(name, root)
  local roots = current[name]
  if not roots then return end
  local reasons, added = {}, {}
  local function add(entry)
    for _, source in ipairs({ "startup", "switch", "authorization", "query" }) do
      local message = entry and entry[source]
      if message and not added[message] then
        reasons[#reasons + 1] = label(message)
        added[message] = true
      end
    end
  end
  add(roots[key])
  if key ~= "" then
    for dir, reason in vim.spairs(roots) do
      if dir ~= key and dir ~= "" and vim.fs.relpath(key, dir) and vim.fs.root(dir, ".git") == key then
        add(reason)
      end
    end
  end
  if #reasons > 0 then
    return brief(table.concat(reasons, "; "))
  end
end

function M.for_document(name, buf)
  local context = require("editor.project.context")
  local repo = context.worktree(buf)
  if repo then return M.get(name, repo) end
  local root, attached
  for _, client in ipairs(vim.lsp.get_clients({ name = name, bufnr = buf, _uninitialized = true })) do
    if client.name == name then
      attached = true
      local directory = client.config.root_dir
      if type(directory) == "string" and (not root or #directory > #root) then root = directory end
    end
  end
  if attached then return M.get(name, root) end
  local directory = context.directory(buf)
  for candidate in pairs(current[name] or {}) do
    if candidate ~= "" and vim.fs.relpath(candidate, directory) and not vim.fs.root(candidate, ".git")
        and (not root or #candidate > #root) then root = candidate end
  end
  return M.get(name, root or directory)
end

local function observe_license(client)
  local method = "jetbrains/licensing/state"
  local original = client.handlers[method]
  client.handlers[method] = function(err, state, ctx)
    if not err and type(state) == "table" then
      if vim.tbl_get(state, "activeLicense", "status") == "Valid" then
        clear_source(client, nil, "authorization")
      elseif state.featuresDeclined or state.graceDeadline then
        M.report(client, state.featuresDeclined and license or grace)
        if original then
          -- Keep the plugin's license state and sign-in flow; this warning was just handled above.
          local notify = vim.notify
          vim.notify = function(msg, level, ...)
            if level == vim.log.levels.WARN and vim.startswith(msg, "[intellij-server] ") then return end
            return notify(msg, level, ...)
          end
          local ok, failure = pcall(original, err, state, ctx)
          vim.notify = notify
          if not ok then error(failure) end
          return
        end
      end
    end
    if original then return original(err, state, ctx) end
  end
end

local attached = setmetatable({}, { __mode = "k" })
function M.started(client)
  if attached[client] then return end
  attached[client] = true
  M.clear_startup(client)
  if client.name == "intellij-server" then observe_license(client) end
end

local installed = false
function M.setup()
  if installed then return end
  installed = true
  local original = vim.lsp.handlers["window/showMessage"]
  vim.lsp.handlers["window/showMessage"] = function(err, params, ctx, ...)
    local client = vim.lsp.get_client_by_id(ctx.client_id)
    if client and not err and params and (params.type == 1 or params.type == 2) then
      return M.report(client, params.message)
    end
    return original(err, params, ctx, ...)
  end
  vim.api.nvim_create_autocmd("LspAttach", { callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if client then M.started(client) end
  end })
end

return M
