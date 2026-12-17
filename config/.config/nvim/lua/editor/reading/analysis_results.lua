local M = {}
local analysis = require("editor.analysis")
local kinds = {
  lsp_workspace_symbols = "workspace_symbols", lsp_symbols = "document_symbols",
  lsp_definitions = "definitions", lsp_implementations = "implementations", lsp_type_definitions = "type_definitions",
  lsp_references = "references", lsp_incoming_calls = "incoming_calls", lsp_outgoing_calls = "outgoing_calls",
}

function M.context(source)
  if not kinds[source] then return end
  local ctx = require("editor.workspace").current()
  ctx.win = vim.api.nvim_get_current_win()
  ctx.cursor = vim.api.nvim_win_get_cursor(ctx.win)
  ctx.changedtick = vim.api.nvim_buf_get_changedtick(ctx.buf)
  return ctx
end

local function refresh(picker, operation)
  vim.schedule(function()
    if picker.closed or not picker.shown or picker.editor_analysis_query ~= operation then return end
    require("editor.reading.picker").symbol_status(picker)
  end)
end

function M.available(ctx)
  return analysis.available("workspace_symbols", ctx.buf)
end

local function item(result)
  local file = result.path or vim.uri_to_fname(result.uri)
  local entry = vim.deepcopy(result)
  entry.file, entry.pos, entry.editor_target = file, result.cursor, result.target
  entry.text = result.name .. " " .. file
  if not result.kind then entry.comment = result.name end
  return entry
end

function M.find(opts, ctx)
  local picker, buf = ctx.picker, ctx.filter.current_buf
  local previous = picker.editor_analysis_query
  picker.editor_analysis_query = nil
  if previous then previous:cancel() end
  local filter = type(opts.filter) == "table" and opts.filter or {}
  local allowed = filter[vim.bo[buf].filetype]
  if allowed == nil then allowed = filter.default end
  local kind = assert(kinds[opts.source], "Unknown analysis source: " .. tostring(opts.source))
  local operation = analysis.query({
    kind = kind, context = opts.editor_analysis_context, buf = buf, text = ctx.filter.search, kinds = allowed,
    cwd = opts.cwd or ctx.filter.cwd, include_declaration = opts.include_declaration,
    scope = opts.editor_dependencies and "project_and_dependencies" or "project",
  })
  picker.editor_analysis_query = operation
  picker.editor_analysis_state = operation:snapshot()
  refresh(picker, operation)

  return function(add)
    local async, delivered = ctx.async, 0
    local snapshot
    local observing = false
    local unsubscribe = operation:subscribe(function(value)
      snapshot = value
      if picker.editor_analysis_query == operation then
        picker.editor_analysis_state = value
        if value.phase == "cancelled" then
          picker.opts.auto_confirm = false
        else
          refresh(picker, operation)
        end
      end
      if observing then async:resume() end
    end)
    observing = true
    async:on("abort", vim.schedule_wrap(function()
      unsubscribe()
      operation:cancel()
    end))
    while not async:aborted() and picker.editor_analysis_query == operation and snapshot.phase ~= "cancelled" do
      local batch = snapshot
      for index = delivered + 1, #batch.items do add(item(batch.items[index])) end
      delivered = #batch.items
      if batch.phase == "completed" then break end
      if snapshot == batch then async:suspend() end
    end
    unsubscribe()
    if snapshot.phase == "cancelled" then
      -- The finder still needs the matcher until this coroutine returns.
      vim.schedule(function()
        if not picker.closed and picker.editor_analysis_query == operation then picker:close() end
      end)
    end
  end
end

function M.sources()
  local sources = {}
  for source in pairs(kinds) do sources[source] = { finder = M.find } end
  return sources
end

return M
