local M = {}
local display = require("config.picker-display")

local function show_calls(locations, symbol, root)
  local items, seen = {}, {}
  for _, location in ipairs(locations) do
    local item = vim.lsp.util.locations_to_items({ location.value }, location.encoding)[1]
    local key = table.concat({ item.filename, item.lnum, item.col }, ":")
    if not seen[key] then
      seen[key] = true
      item.text = location.name
      item.is_test = display.classify(item.filename, root) == "Test"
      items[#items + 1] = item
    end
  end

  if #items == 0 then
    vim.notify("No incoming calls found", vim.log.levels.INFO)
    return
  end

  table.sort(items, function(a, b)
    if a.is_test ~= b.is_test then return not a.is_test end
    if a.filename ~= b.filename then return a.filename < b.filename end
    if a.lnum ~= b.lnum then return a.lnum < b.lnum end
    return a.col < b.col
  end)

  local entries = {}
  for _, item in ipairs(items) do
    local name, context, kind = display.describe(item.filename, root)
    -- Keep the original location searchable after the compact display fields.
    entries[#entries + 1] = string.format("%s:%d:%d:\t[%s] %s:%d:%d\t%s\t%s",
      item.filename, item.lnum, item.col, kind, name, item.lnum, item.col,
      item.text:gsub("[\t\r\n]", " "), context)
  end

  local fzf = require("fzf-lua")
  local after_jump = require("config.navigation").after_jump
  fzf.fzf_exec(entries, {
    prompt = "Filter> ",
    previewer = "builtin",
    winopts = vim.tbl_deep_extend("force", display.window_options(), {
      title = " Incoming calls: " .. symbol .. " ",
    }),
    fzf_opts = {
      ["--no-sort"] = true,
      ["--smart-case"] = false,
      ["--ignore-case"] = true,
      ["--delimiter"] = "\\t",
      ["--with-nth"] = "2,4,3,1",
      ["--nth"] = "..",
      ["--layout"] = "reverse",
      ["--tabstop"] = "2",
      ["--no-hscroll"] = true,
    },
    actions = {
      ["enter"] = after_jump(fzf.actions.file_edit),
      ["ctrl-s"] = after_jump(fzf.actions.file_split),
      ["ctrl-v"] = after_jump(fzf.actions.file_vsplit),
      ["ctrl-t"] = after_jump(fzf.actions.file_tabedit),
    },
  })
end

function M.open()
  local bufnr = vim.api.nvim_get_current_buf()
  local winid = vim.api.nvim_get_current_win()
  local root = display.project_root()
  local progress = require("fidget.progress").handle.create({
    title = "Incoming calls",
    message = "Preparing call hierarchy...",
    lsp_client = { name = "Call hierarchy" },
  })
  vim.lsp.buf_request_all(bufnr, "textDocument/prepareCallHierarchy", function(client)
    return vim.lsp.util.make_position_params(winid, client.offset_encoding)
  end, function(responses)
    local requests, symbol = {}, nil
    for client_id, response in pairs(responses) do
      local client = vim.lsp.get_client_by_id(client_id)
      if response.err then
        vim.notify(response.err.message, vim.log.levels.WARN)
      elseif client then
        for _, item in ipairs(response.result or {}) do
          symbol = symbol or item.name
          requests[#requests + 1] = { client = client, item = item }
        end
      end
    end

    local remaining, locations = #requests, {}
    if remaining == 0 then
      progress:finish()
      vim.notify("No symbol available for incoming calls", vim.log.levels.INFO)
      return
    end

    progress:report({ message = "Finding callers of " .. symbol .. "..." })
    local function finish()
      remaining = remaining - 1
      if remaining == 0 then
        progress:finish()
        show_calls(locations, symbol, root)
      end
    end

    for _, request in ipairs(requests) do
      local client = request.client
      local sent = client:request("callHierarchy/incomingCalls", { item = request.item }, function(err, calls)
        if err then
          vim.notify(err.message, vim.log.levels.WARN)
        else
          for _, call in ipairs(calls or {}) do
            for _, range in ipairs(call.fromRanges) do
              locations[#locations + 1] = {
                value = { uri = call.from.uri, range = range },
                encoding = client.offset_encoding,
                name = call.from.name,
              }
            end
          end
        end
        finish()
      end, bufnr)
      if not sent then
        vim.notify("Incoming calls request failed: " .. client.name, vim.log.levels.WARN)
        finish()
      end
    end
  end)
end

return M
