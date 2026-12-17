local M = {}
local api = vim.api
local snapshots, attached, observers = {}, {}, {}
local installed = false

local function results(buf, symbols, items, container)
  local uri = vim.uri_from_bufnr(buf)
  local path = vim.uri_to_fname(uri)
  for _, symbol in ipairs(symbols) do
    local position = symbol.selection_range or symbol
    local cursor = { position.lnum, position.col }
    items[#items + 1] = {
      name = symbol.name, kind = symbol.kind, uri = uri, path = path, buf = buf, cursor = cursor,
      container = container,
      target = { resource = { uri = uri, path = path, buf = buf }, location = { cursor = cursor } },
    }
    results(buf, symbol.children or {}, items, symbol.name)
  end
  return items
end

local function publish(buf)
  local snapshot = snapshots[buf]
  if not (snapshot and attached[buf]) then return end
  for observer in pairs(observers[buf] or {}) do
    if observer.ready and observer.changedtick == snapshot.changedtick then
      observer.finish(nil, vim.deepcopy(snapshot.items))
    end
  end
end

function M.options(opts)
  opts = vim.tbl_extend("force", {}, opts)
  local on_attach, post_add = opts.on_attach, opts.post_add_all_symbols
  if opts.lazy_load == nil then opts.lazy_load = on_attach == nil end
  opts.on_attach = function(buf)
    if on_attach then on_attach(buf) end
    attached[buf] = true
    publish(buf)
  end
  opts.post_add_all_symbols = function(buf, items, context)
    if post_add then items = post_add(buf, items, context) end
    snapshots[buf] = { changedtick = api.nvim_buf_get_changedtick(buf), items = results(buf, items, {}) }
    publish(buf)
    return items
  end
  if not installed then
    installed = true
    api.nvim_create_autocmd("BufWipeout", {
      group = api.nvim_create_augroup("EditorAnalysisOutline", { clear = true }),
      callback = function(event) snapshots[event.buf], attached[event.buf], observers[event.buf] = nil, nil, nil end,
    })
  end
  return opts
end

function M.query(context, done)
  local buf = context.buf
  local observer = { changedtick = context.changedtick or api.nvim_buf_get_changedtick(buf), ready = false }
  local watching = observers[buf] or {}
  observers[buf], watching[observer] = watching, true
  local function cancel() watching[observer] = nil end
  observer.finish = function(err, items)
    if not watching[observer] then return end
    cancel()
    done(err, items)
  end

  local ok, reason = pcall(function()
    local aerial = require("aerial")
    aerial.sync_load()
    aerial.refetch_symbols(buf)
  end)
  observer.ready = true
  if ok then publish(buf) else observer.finish({ message = tostring(reason) }) end
  return cancel
end

return M
