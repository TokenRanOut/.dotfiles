local M = {}
local status = require("editor.language.status")
local text = require("editor.i18n").text

-- Query handles own transport, progress and observation for every analysis source.
function M.start(request, context, runtime, run)
  local operation, listeners, requests, visited, seen = {}, {}, {}, {}, {}
  local state = { phase = "preparing", pending = 1, items = {}, errors = {}, facts = {}, revision = 0 }
  local preparing, running, closed = true, 0, false
  local dirty = false
  local startup_reason
  local timer
  local deadline = vim.uv.now() + (request.timeout_ms or 120000)
  local function valid()
    return vim.api.nvim_buf_is_valid(context.buf) and (not runtime.valid or runtime.valid())
  end

  function operation:snapshot() return vim.deepcopy(state) end

  local function publish()
    dirty = false
    state.revision = state.revision + 1
    if closed and runtime.on_close then runtime.on_close(operation) end
    local revision = state.revision
    for callback in pairs(listeners) do
      callback(operation:snapshot())
      if state.revision ~= revision then return end
    end
    if closed then listeners = {} end
  end

  function operation:subscribe(callback)
    if closed then callback(self:snapshot()); return function() end end
    listeners[callback] = true
    callback(self:snapshot())
    return function() listeners[callback] = nil end
  end

  local function stop_timer()
    if timer then timer:stop(); timer:close(); timer = nil end
  end

  local function cancel_requests()
    local pending = requests
    requests = {}
    for token in pairs(pending) do token.cancel() end
  end

  function operation:cancel()
    if closed then return end
    closed, state.phase, state.pending = true, "cancelled", 0
    stop_timer()
    cancel_requests()
    publish()
  end

  local function update()
    if closed then return end
    local pending = running + (preparing and 1 or 0)
    local phase = preparing and "preparing" or "running"
    if state.revision > 0 and not dirty and state.pending == pending and state.phase == phase then return end
    state.pending, state.phase = pending, phase
    if state.pending == 0 then
      closed, state.phase = true, "completed"
      state.unavailable = next(visited) == nil
      if state.unavailable and not state.reason then
        if runtime.reason then state.reason = runtime.reason() else state.reason = startup_reason end
      end
      stop_timer()
    end
    publish()
  end

  local function search(client)
    if closed then return end
    visited[client.id], running = true, running + 1
    local work, remaining, failed = {}, 1, false

    function work:fail(err)
      if closed then return end
      failed = true
      local message = type(err) == "table" and (err.message or vim.inspect(err)) or tostring(err)
      local reason = status.query_error(client, message)
      state.reason = state.reason or reason
      state.errors[#state.errors + 1] = { client_id = client.id, name = client.name, reason = reason }
      dirty = true
    end

    function work:add(item)
      if closed then return end
      local key = table.concat({ item.uri, item.cursor[1], item.cursor[2], item.name or "", item.kind or "" }, "\0")
      if seen[key] then return end
      seen[key] = true
      state.items[#state.items + 1] = item
      dirty = true
    end

    function work:mark(name, value)
      if not closed then state.facts[name], dirty = value, true end
    end

    local function complete()
      remaining = remaining - 1
      if remaining == 0 then
        running = running - 1
        if not failed then status.clear_query(client) end
      end
    end

    function work:defer(start, receive)
      if closed then return end
      remaining = remaining + 1
      local token, completed = {}, false
      local function reply(err, result)
        if completed then return end
        completed, requests[token] = true, nil
        if closed then return end
        if not valid() then return operation:cancel() end
        local ok, reason = pcall(receive, err, result)
        if not ok then work:fail(reason) end
        complete()
        -- Flush intermediate followups together on the existing progress tick.
        if remaining == 0 then update() end
      end
      local ok, cancel = pcall(start, reply)
      if completed then return end
      if not ok then return reply({ message = tostring(cancel) }) end
      token.cancel = cancel or function() end
      if closed then token.cancel() else requests[token] = true end
    end

    function work:request(method, params, receive)
      self:defer(function(reply)
        local sent, id = client:request(method, params, reply, context.buf)
        if sent then return function() client:cancel_request(id) end end
        reply({ message = text("Request could not be sent", "请求发送失败") })
      end, receive)
    end

    local ok, reason = pcall(run, work, client)
    if not ok then work:fail(reason) end
    complete()
    update()
  end

  local function step()
    if closed then return end
    if not valid() then return operation:cancel() end
    if vim.uv.now() >= deadline then
      state.reason = text("Analysis query timed out", "分析查询超时")
      preparing, running, closed = false, 0, true
      cancel_requests()
      closed = false
      update()
      return
    end
    if preparing then
      local clients, pending = runtime.services()
      for _, client in ipairs(clients) do
        if closed then break end
        if not visited[client.id] then search(client) end
      end
      preparing = pending
      update()
    elseif dirty then
      update()
    end
  end

  vim.schedule(function()
    if closed then return end
    local ok, reason = pcall(runtime.ensure)
    if not ok then
      state.reason, preparing = tostring(reason), false
      update()
      return
    end
    startup_reason = type(reason) == "table" and reason.reason or nil
    step()
    if closed then return end
    timer = assert(vim.uv.new_timer())
    timer:start(100, 100, vim.schedule_wrap(step))
  end)
  return operation
end

return M
