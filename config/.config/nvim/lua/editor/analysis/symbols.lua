local M = { method = "workspace/symbol", workspace = true }
local text = require("editor.i18n").text
local source_rank = require("editor.analysis.source_rank")

function M.start(request, context, runtime)
  request, context = vim.deepcopy(request), vim.deepcopy(context)
  local rank = source_rank.for_query(context.worktree or request.cwd or context.session_directory)
  local scope, kinds = request.scope or "project", request.kinds

  local function eligible(symbol)
    local loc = symbol.location
    if not (loc and loc.uri) then return false end
    local kind = vim.lsp.protocol.SymbolKind[symbol.kind] or "Unknown"
    if type(kinds) == "table" and not vim.tbl_contains(kinds, kind) then return false end
    return scope == "project_and_dependencies" or rank(loc.uri) < 3
  end

  local function append(work, client, symbol)
    local item = require("editor.analysis.target").location(client, symbol.location, symbol.name, symbol.kind)
    if item then
      item.container = symbol.containerName
      item.source_rank = rank(symbol.location.uri)
      work:add(item)
    end
  end

  return require("editor.analysis.operation").start(request, context, runtime, function(work, client)
    work:request(M.method, { query = request.text or "" }, function(err, result)
      if err then return work:fail(err) end
      for _, symbol in ipairs(type(result) == "table" and result or {}) do
        if eligible(symbol) then
          if symbol.location.range then
            append(work, client, symbol)
          else
            local unresolved = { message = text("Symbol location unavailable", "符号位置暂时无法获取") }
            if client:supports_method("workspaceSymbol/resolve", context.buf) then
              work:request("workspaceSymbol/resolve", symbol, function(resolve_err, resolved)
                if resolve_err then return work:fail(resolve_err) end
                if not (resolved and resolved.location and resolved.location.uri and resolved.location.range) then
                  return work:fail(unresolved)
                end
                if eligible(resolved) then append(work, client, resolved) end
              end)
            else
              work:fail(unresolved)
            end
          end
        end
      end
    end)
  end)
end

return M
