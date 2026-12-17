local M = {}

function M.location(client, location, name, kind)
  local entry = vim.lsp.util.locations_to_items({ location }, client.offset_encoding)[1]
  if not entry then return end
  local uri = location.uri or location.targetUri
  local cursor = { entry.lnum, entry.col - 1 }
  local buf = entry.bufnr and entry.bufnr > 0 and entry.bufnr or nil
  return {
    name = name or vim.trim(entry.text or ""), kind = kind and (vim.lsp.protocol.SymbolKind[kind] or "Unknown"),
    uri = uri, path = entry.filename, buf = buf, cursor = cursor,
    loc = { uri = uri, range = location.range or location.targetSelectionRange or location.targetRange,
      encoding = client.offset_encoding },
    target = { resource = { uri = uri, path = entry.filename, buf = buf }, location = { cursor = cursor } },
  }
end

return M
