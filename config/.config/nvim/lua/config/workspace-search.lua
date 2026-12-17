local M = {}
local limit = 120
local symbol_method = "workspace/symbol"

local function absolute(root, path)
  path = path:gsub("^~/", vim.uv.os_homedir() .. "/")
  return vim.fs.normalize(path:sub(1, 1) == "/" and path or root .. "/" .. path)
end

local function path_reference(root, query)
  local path, line, column = query:match("^(.+):(%d+):(%d+)$")
  if not path then path, line = query:match("^(.+):(%d+)$") end
  if not path or path:match("^%a[%w+.-]*://") then return end
  local filename = absolute(root, path)
  if tonumber(line) > 0 and (not column or tonumber(column) > 0) and vim.fn.filereadable(filename) == 1 then
    return filename, tonumber(line), tonumber(column) or 1
  end
end

local function entry(root, kind, path, line, column, detail)
  local location = (vim.fs.relpath(root, path) or path) .. (line and (":" .. line .. (column and ":" .. column or "")) or "")
  -- Keep the file location in the first field for fzf-lua's preview and file actions.
  return ("%s:%d:%d:\t[%s] %s%s"):format(path, line or 1, column or 1, kind, location,
    detail and " · " .. detail:gsub("[%c]", " ") or "")
end

local function java_members(root, files, owner, member, full)
  local entries = {}
  local class = owner:match("[^.]+$")
  for _, file in ipairs(files) do
    if vim.fs.basename(file) == class .. ".java" then
      local path = absolute(root, file)
      local buffer = vim.fn.bufnr(path)
      local ok, lines = pcall(function()
        return buffer > 0 and vim.api.nvim_buf_is_loaded(buffer)
          and vim.api.nvim_buf_get_lines(buffer, 0, -1, false) or vim.fn.readfile(path)
      end)
      local text = ok and table.concat(lines, "\n") or ""
      local parsed, parser = pcall(vim.treesitter.get_string_parser, text, "java")
      if parsed then
        local top = parser:parse()[1]:root()
        local package_name = ""
        for node in top:iter_children() do
          if node:type() == "package_declaration" then
            package_name = vim.treesitter.get_node_text(node, text):match("package%s+([%w_.$]+)") or ""
          end
        end
        if not full or owner == (package_name ~= "" and package_name .. "." or "") .. class then
          for node in top:iter_children() do
            local class_name, body = node:field("name")[1], node:field("body")[1]
            if class_name and body and vim.treesitter.get_node_text(class_name, text) == class then
              for child in body:iter_children() do
                local name = child:field("name")[1]
                if child:type() == "method_declaration" and name and vim.treesitter.get_node_text(name, text) == member then
                  local row, col = name:start()
                  local parameters = child:field("parameters")[1]
                  entries[#entries + 1] = entry(root, "Symbol", path, row + 1, col + 1,
                    owner .. "#" .. member .. (parameters and vim.treesitter.get_node_text(parameters, text) or ""))
                end
              end
            end
          end
        end
      end
    end
  end
  return entries
end

local function workspace_clients(root)
  return vim.tbl_filter(function(client)
    local function within(path)
      return path and (vim.fs.relpath(root, path) ~= nil or vim.fs.relpath(path, root) ~= nil)
    end
    return client:supports_method(symbol_method)
      and (within(client.root_dir) or vim.iter(client.workspace_folders or {}):any(function(folder)
        return folder.uri:match("^file:") and within(vim.uri_to_fname(folder.uri))
      end))
  end, vim.lsp.get_clients())
end

local function symbol_entries(root, symbols, client, owner, member, full)
  if type(symbols) ~= "table" then return {} end
  local locations, names = {}, {}
  local class = owner and owner:match("[^.]+$")
  for _, symbol in ipairs(symbols) do
    local location = symbol.location
    if location and location.range and location.uri:match("^file:")
      and vim.fs.relpath(root, vim.uri_to_fname(location.uri))
    then
      local container = symbol.containerName or ""
      local matches_owner = container == owner or (not full and container:match("[^.]+$") == class)
      if not owner or (matches_owner and (symbol.name == member or vim.startswith(symbol.name, member .. "("))) then
        locations[#locations + 1] = location
        names[location.uri .. ":" .. location.range.start.line] = symbol.name
      end
      if #locations >= limit then break end
    end
  end
  return vim.tbl_map(function(item)
    return entry(root, "Symbol", item.filename, item.lnum, item.col,
      names[vim.uri_from_fname(item.filename) .. ":" .. (item.lnum - 1)])
  end, vim.lsp.util.locations_to_items(locations, client.offset_encoding))
end

local function grep_entries(root, output)
  local entries = {}
  for _, line in ipairs(output) do
    local message = vim.json.decode(line)
    if message.type == "match" and message.data.path.text and message.data.lines.text then
      local data = message.data
      entries[#entries + 1] = entry(root, "Text", absolute(root, data.path.text), data.line_number,
        data.submatches[1].start + 1, vim.trim(data.lines.text))
      if #entries >= limit then break end
    end
  end
  return entries
end

local function grep(root, query, callback)
  local output, partial, process = {}, "", nil
  process = vim.system({ "rg", "--json", "--hidden", "-g", "!.git", "--ignore-case",
    "--max-columns", "4096", "-e", query }, {
    cwd = root,
    stdout = function(_, chunk)
      if not chunk or #output >= limit then return end
      local lines = vim.split(partial .. chunk, "\n", { plain = true })
      partial = table.remove(lines)
      for _, line in ipairs(lines) do
        if line:find('^{"type":"match"') then
          output[#output + 1] = line
          if #output == limit then
            vim.schedule(function()
              if not process:is_closing() then process:kill(15) end
            end)
            break
          end
        end
      end
    end,
  }, vim.schedule_wrap(function() callback(output) end))
  return process
end

function M.open()
  if vim.fn.executable("rg") ~= 1 then
    vim.notify("Workspace search requires ripgrep", vim.log.levels.WARN)
    return
  end
  local display = require("config.picker-display")
  local root = display.project_root()
  local actions = require("fzf-lua.actions")
  local after_jump = require("config.navigation").after_jump
  local files, active, closed
  local waiting = {}
  vim.system({ "rg", "--files", "--hidden", "-g", "!.git" }, { cwd = root, text = true }, vim.schedule_wrap(function(result)
    files = vim.split(result.stdout or "", "\n", { trimempty = true })
    for _, callback in ipairs(waiting) do callback(files) end
    waiting = {}
  end))

  local function search(args)
    local query = vim.trim(args[1] or "")
    if active then active() end

    local path, line, column = path_reference(root, query)
    if path then return { entry(root, "Location", path, line, column) } end

    local owner, member = query:match("^([%a_$][%w_.$]*)#([%a_$][%w_$]*)$")
    local full = owner and owner:find(".", 1, true) ~= nil
    return coroutine.wrap(function(write)
      local co = coroutine.running()
      local cancelled, process = false, nil
      local requests, results = {}, {}
      local clients = query ~= "" and workspace_clients(root) or {}
      local pending = 1 + #clients + (query ~= "" and not owner and 1 or 0)
      local function finish()
        -- Keep file, symbol, and text results together without restarting fzf.
        local seen = {}
        for _, items in ipairs(results) do
          for _, item in ipairs(items) do
            local key = item:match("^[^\t]+\t%[[^%]]+%]")
            if not cancelled and not closed and not seen[key] then
              seen[key] = true
              write(item, function() coroutine.resume(co) end)
              coroutine.yield()
            end
          end
        end
        write()
      end
      local function receive(index, items)
        if cancelled or closed then return end
        results[index] = items
        pending = pending - 1
        if pending == 0 then coroutine.resume(co) end
      end
      active = function()
        if cancelled then return end
        cancelled = true
        if process and not process:is_closing() then process:kill(15) end
        for _, request in ipairs(requests) do request[1]:cancel_request(request[2]) end
        if pending > 0 then coroutine.resume(co) end
      end
      vim.schedule(function()
        if cancelled or closed then return end
        local function file_results(paths)
          if cancelled or closed then return end
          if owner then
            receive(1, java_members(root, paths, owner, member, full))
            return
          end
          local matches = query ~= "" and vim.fn.matchfuzzy(paths, query, { limit = limit }) or paths
          local items = {}
          for i = 1, math.min(#matches, limit) do
            items[i] = entry(root, "File", absolute(root, matches[i]))
          end
          receive(1, items)
        end
        if files then file_results(files) else waiting[#waiting + 1] = file_results end
        for i, client in ipairs(clients) do
          local index, done = i + 1, false
          local function complete(items)
            if done then return end
            done = true
            receive(index, items)
          end
          local ok, id = client:request(symbol_method, { query = member or query }, function(_, symbols)
            if not cancelled and not closed and not done then
              complete(symbol_entries(root, symbols, client, owner, member, full))
            end
          end)
          if ok then
            requests[#requests + 1] = { client, id }
            vim.defer_fn(function()
              if not cancelled and not closed and not done then
                complete({})
                client:cancel_request(id)
              end
            end, 1000)
          else
            complete({})
          end
        end
        if query ~= "" and not owner then
          process = grep(root, query, function(output)
            if cancelled or closed then return end
            receive(#clients + 2, grep_entries(root, output))
          end)
        end
      end)
      coroutine.yield()
      finish()
    end)
  end

  local window = display.window_options()
  window.title = " Search workspace "
  window.on_close = function()
    closed = true
    if active then active() end
  end
  require("fzf-lua").fzf_live(search, {
    cwd = root,
    prompt = "Search> ",
    exec_empty_query = true,
    previewer = "builtin",
    winopts = window,
    fzf_opts = {
      ["--delimiter"] = "\\t",
      ["--with-nth"] = "2..",
      ["--header"] = "Files, text, symbols · Paste path:line[:col] or Class#method",
    },
    actions = {
      ["enter"] = after_jump(actions.file_edit_or_qf),
      ["ctrl-s"] = after_jump(actions.file_split),
      ["ctrl-v"] = after_jump(actions.file_vsplit),
      ["ctrl-t"] = after_jump(actions.file_tabedit),
    },
  })
end

return M
