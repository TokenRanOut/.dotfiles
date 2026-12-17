local M = {}
local api = vim.api
local preferences = require("editor.language.preferences")
local context = require("editor.project.context")
local discovery = require("editor.project.discovery")
local adapter = require("editor.language.adapter")
local catalog = require("editor.language.catalog")
local status = require("editor.language.status")
local text = require("editor.i18n").text

local choices = catalog.choices
local warm = {}
local single_leases = {}
local documents, markers = {}, {}
local preparing, launching = {}, {}
local switching
local monitor_scheduled = false
local reconcile

local function document(buf)
  if not api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" then return false end
  if markers[buf] == api.nvim_buf_get_name(buf) then
    if not vim.bo[buf].buflisted and #vim.fn.win_findbuf(buf) == 0 then return false end
    markers[buf] = nil
  end
  return true
end

local function marker_buffer(path)
  local buf = vim.fn.bufadd(path)
  if not api.nvim_buf_is_loaded(buf) and not vim.bo[buf].buflisted then markers[buf] = api.nvim_buf_get_name(buf) end
  return buf
end

local function report_startup(name, message, root)
  status.startup_error(name, tostring(message), root)
end

function M.candidates(lang)
  local items = {}
  for _, name in ipairs(catalog.names(lang)) do
    local definition = catalog.get(name)
    local available, reason = adapter.available(name)
    items[#items + 1] = { name = name, label = definition.label, available = available, reason = reason }
  end
  return items
end

local function resolve(lang, name, source)
  if name ~= "auto" then return name end
  local mode
  if source == "auto" then
    for _, candidate in ipairs(catalog.names(lang)) do
      local automatic = catalog.get(candidate).automatic
      if automatic and vim.g[automatic.setting] == automatic.value then mode = automatic.value; break end
    end
  end
  for _, item in ipairs(M.candidates(lang)) do
    local automatic = catalog.get(item.name).automatic
    if not mode or automatic and automatic.value == mode then
      if item.available or mode and automatic.force then return item.name end
    end
  end
end

function M.selected(lang, repo)
  return resolve(lang, preferences.get(lang, repo))
end

function M.selection(buf)
  buf = buf or api.nvim_get_current_buf()
  local lang, repo = vim.bo[buf].filetype, context.worktree(buf)
  if #catalog.names(lang) == 0 then return { language = lang, repo = repo, preferred = "auto", source = "auto" } end
  local preferred, source = preferences.get(lang, repo)
  return { language = lang, repo = repo, name = resolve(lang, preferred, source), preferred = preferred, source = source }
end

function M.current(buf)
  buf = (not buf or buf == 0) and api.nvim_get_current_buf() or buf
  local selection = M.selection(buf)
  local pending
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })) do
    if client.name == selection.name then
      if client.initialized then return client end
      pending = client.name
    end
  end
  local claim = documents[buf]
  if claim and claim.pending and not claim.pending.done and not claim.pending.expired and claim.active() then pending = claim.name end
  return nil, pending
end

local function serves(client, lang)
  if (warm[lang] or {})[client.config.root_dir] then return true end
  for buf in pairs(client.attached_buffers) do
    if document(buf) and vim.bo[buf].filetype == lang then return true end
  end
  return false
end

function M.includes(client, repo, ft)
  local name = client.name
  local definition = catalog.get(name)
  if not definition or definition.lifecycle == "native" then return true end
  if vim.tbl_contains(catalog.names(ft), name) then return name == M.selected(ft, repo) end
  for _, lang in ipairs(definition.filetypes) do
    if serves(client, lang) and name == M.selected(lang, repo) then return true end
  end
  return false
end

local function matching(name, root)
  for _, c in ipairs(vim.lsp.get_clients({ name = name, _uninitialized = true })) do
    if c.config.root_dir == root and not c:is_stopped() then return c end
  end
end

local function target(buf)
  if not document(buf) then return end
  local lang, path = vim.bo[buf].filetype, api.nvim_buf_get_name(buf)
  if #catalog.names(lang) > 0 and path ~= "" and not path:find("://", 1, true) then
    local repo = context.worktree(buf)
    return lang, repo, catalog.managed(lang) and adapter.project_root(lang, buf, M.selected(lang, repo)) or nil
  end
end

local function has_documents(client)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local lang, repo, root = target(buf)
    if lang and vim.tbl_contains(catalog.names(lang), client.name)
        and (client.attached_buffers[buf] or root and root == client.config.root_dir)
        and (not catalog.managed(lang) or M.selected(lang, repo) == client.name) then return true end
  end
  return false
end

local function has_warm_requirement(client)
  local root = client.config.root_dir
  for lang, roots in pairs(warm) do
    if roots[root] and M.selected(lang, roots[root].repo) == client.name then return true end
  end
  for _, leases in pairs(single_leases) do
    for _, lease in pairs(leases) do
      if lease.id == client.id then return true end
    end
  end
  return false
end

local function active(operation)
  for claim in pairs(operation.claims) do if claim.active() then return true end end
  return false
end

local function retained(client)
  local stage = switching and switching.staged[client.config.root_dir]
  return stage and stage.name == client.name or has_documents(client) or has_warm_requirement(client)
end

local function update_lease(lease, id)
  local previous = lease.id
  lease.id = id
  if previous and previous ~= id then
    local client = vim.lsp.get_client_by_id(previous)
    if client and not client:is_stopped() and not retained(client) then client:stop() end
  end
end

local function finish(operation, reason)
  operation.done, operation.error = true, reason
  preparing[operation] = nil
  if (launching[operation.name] or {})[operation.root] == operation then launching[operation.name][operation.root] = nil end
end

local function timeout(operation, client)
  if operation.expired or vim.uv.now() < operation.deadline or client and client.initialized then return false end
  local reason = text("Server initialization timed out", "服务初始化超时")
  local root = client and client.config.root_dir or operation.root
  if active(operation) then report_startup(operation.name, reason, root) end
  operation.error, operation.expired = reason, true
  if client then
    finish(operation, reason)
    client:stop(true)
  elseif operation.phase == "preparing" then
    finish(operation, reason)
  else
    -- Retain the launch identity for a client published after the preparation deadline.
    operation.claims = {}
    if (launching[operation.name] or {})[operation.root] == operation then launching[operation.name][operation.root] = nil end
  end
  return true
end

local function detach_unselected(client)
  for buf in pairs(client.attached_buffers) do
    if api.nvim_buf_is_valid(buf) then
      local lang = vim.bo[buf].filetype
      local repo = context.worktree(buf)
      local stage = switching and switching.staged[client.config.root_dir]
      local staged = stage and stage.name == client.name and stage.language == lang and stage.repo == repo
      if catalog.managed(lang) and vim.tbl_contains(catalog.names(lang), client.name) and not staged then
        local selected = M.selected(lang, repo)
        if selected and selected ~= client.name then vim.lsp.buf_detach_client(buf, client.id) end
      end
    end
  end
end

local function observe(operation, client)
  if timeout(operation, client) then return end
  operation.id = client.id
  detach_unselected(client)
  if not active(operation) then
    if not operation.existing and not retained(client) and not client:is_stopped() then client:stop() end
    finish(operation)
    return
  end
  for claim in pairs(operation.claims) do
    if claim.active() then
      if claim.native_lease then update_lease(claim, client.id)
      else claim.id = client.id end
      if claim.attach and not vim.lsp.buf_is_attached(claim.buf, client.id) then
        assert(vim.lsp.buf_attach_client(claim.buf, client.id))
      end
    end
  end
  if client.initialized then status.started(client); finish(operation) end
end

reconcile = function(operation)
  if operation.done then return end
  local client = operation.id and vim.lsp.get_client_by_id(operation.id)
  if not client and operation.phase ~= "preparing" then client = matching(operation.name, operation.root) end
  if not client and operation.attach then
    for _, attached in ipairs(vim.lsp.get_clients({ name = operation.name, bufnr = operation.buf, _uninitialized = true })) do
      if not attached:is_stopped() then client = attached; break end
    end
  end
  if client and not client:is_stopped() then return observe(operation, client) end
  if operation.id then
    local reason = text("Server exited: ", "服务已退出：") .. operation.name
    if active(operation) then report_startup(operation.name, reason, operation.root) end
    return finish(operation, reason)
  end
  if operation.phase == "preparing" and not active(operation) then return finish(operation) end
  timeout(operation)
end

local function monitor()
  if monitor_scheduled then return end
  monitor_scheduled = true
  vim.defer_fn(function()
    monitor_scheduled = false
    local pending = false
    for operation in pairs(preparing) do
      reconcile(operation)
      pending = pending or not operation.done and not operation.expired
    end
    if pending then monitor() end
  end, 25)
end

local function begin(name, root, claim, phase)
  local operation = { name = name, root = root, buf = claim.buf, attach = claim.attach,
    phase = phase, claims = { [claim] = true }, deadline = vim.uv.now() + 120000 }
  preparing[operation], claim.pending = true, operation
  monitor()
  return operation
end

local function start(name, root, claim)
  local operation = (launching[name] or {})[root]
  if operation and not operation.done and not operation.expired then
    operation.claims[claim], claim.pending = true, operation
    reconcile(operation)
    return operation.id
  end
  operation = begin(name, root, claim, "starting")
  launching[name] = launching[name] or {}
  launching[name][root] = operation
  local client = matching(name, root)
  local ok, result = pcall(function()
    if client then
      if claim.attach then assert(vim.lsp.buf_attach_client(claim.buf, client.id)) end
      return client.id
    end
    return adapter.start_backend(name, claim.buf, root, claim.attach)
  end)
  if not ok then finish(operation, tostring(result)); error(result, 0) end
  operation.id = type(result) == "number" and result or nil
  operation.existing = claim.stage and client ~= nil
  if not operation.id and not matching(name, root) and not catalog.get(name).async_start then
    local reason = text("Startup failed: ", "启动失败：") .. name
    finish(operation, reason)
    error(reason, 0)
  end
  reconcile(operation)
  return operation.id
end

local function warm_native(name, root, claim, starter)
  if claim.pending and not claim.pending.done and not claim.pending.expired then return end
  if not adapter.binary(name) then return end
  local operation = begin(name, root, claim, "preparing")
  local function ready(id, reason, resolved)
    if operation.done then return end
    operation.id, operation.root = id, resolved or operation.root
    if reason or not id then
      if not reason and claim.active() then update_lease(claim, nil) end
      return finish(operation, reason)
    end
    operation.phase = "starting"
    reconcile(operation)
  end
  local function current() return not operation.done and not operation.expired and active(operation) end
  starter(ready, current)
end

local function attach_native(name, root, claim)
  if not adapter.binary(name) then return end
  local operation = begin(name, root, claim, "preparing")
  local ok, reason = pcall(adapter.enable, name, function(enabled, failure)
    if operation.done then return end
    if not enabled then
      if failure then report_startup(name, failure, root) end
      return finish(operation, failure)
    end
    if not claim.active() or adapter.skipped(name, claim.buf) then return finish(operation) end
    operation.phase = "starting"
    reconcile(operation)
  end)
  if not ok then finish(operation, tostring(reason)); report_startup(name, reason, root) end
end

function M.preparing(buf, workspace)
  buf = (not buf or buf == 0) and api.nvim_get_current_buf() or buf
  local repo = workspace and context.worktree(buf)
  for operation in pairs(preparing) do
    if not operation.done and not operation.expired then
      for claim in pairs(operation.claims) do
        local belongs = repo and claim.repo == repo or not repo and claim.buf == buf and claim.attach
        if belongs and claim.active() then
          local ft = vim.bo[buf].filetype
          if not workspace or not vim.tbl_contains(catalog.names(ft), operation.name)
              or M.selected(ft, repo) == operation.name or not catalog.managed(ft) then return true end
        end
      end
    end
  end
  return false
end

function M.attach(buf)
  buf = (not buf or buf == 0) and api.nvim_get_current_buf() or buf
  local lang, repo, root = target(buf)
  if not lang then return end
  local name = M.selected(lang, repo) or catalog.singles[lang]
  if not name then return end
  local path = api.nvim_buf_get_name(buf)
  local claim = documents[buf]
  if not claim or claim.name ~= name or claim.repo ~= repo or claim.path ~= path or claim.language ~= lang then
    claim = { name = name, repo = repo, language = lang, buf = buf, path = path, attach = true }
    documents[buf] = claim
    claim.active = function()
      return documents[buf] == claim and document(buf) and vim.bo[buf].filetype == lang
        and api.nvim_buf_get_name(buf) == path
        and (M.selected(lang, repo) == name or catalog.singles[lang] == name)
    end
  end
  if claim.pending and not claim.pending.done and not claim.pending.expired then return claim.pending.id end
  if not catalog.managed(lang) then
    return attach_native(name, context.directory(buf), claim)
  end
  local ok, id = pcall(start, name, root, claim)
  if not ok then report_startup(name, id, root); return end
  return id
end

function M.warm(lang, root, marker)
  local repo = context.worktree_at(root)
  local name = M.selected(lang, repo)
  warm[lang] = warm[lang] or {}
  local claim = warm[lang][root]
  if not claim or claim.name ~= name then claim = { repo = repo, language = lang, name = name } end
  warm[lang][root] = claim
  claim.marker, claim.buf = marker, marker_buffer(marker)
  if not name then return end
  claim.active = function() return warm[lang][root] == claim and M.selected(lang, repo) == name end
  if claim.pending and claim.name == name and not claim.pending.done and not claim.pending.expired then return end
  claim.name = name
  local ok, err = pcall(start, name, root, claim)
  if not ok then report_startup(name, err, root) end
end

function M.sync(snapshot, start_single)
  local removed = {}
  local desired = {}
  for _, entry in ipairs(snapshot.roots) do
    local lang = (catalog.kinds[entry.kind] or {})[1]
    if lang and catalog.managed(lang) then
      desired[lang] = desired[lang] or {}
      desired[lang][entry.root] = true
    end
  end
  for lang, roots in pairs(warm) do
    for root, entry in pairs(roots) do
      if entry.repo == snapshot.worktree then
        removed[root] = removed[root] or {}
        for _, name in ipairs(catalog.names(lang)) do removed[root][name] = true end
        if not (desired[lang] or {})[root] then roots[root] = nil end
      end
    end
  end
  for _, entry in ipairs(snapshot.roots) do
    local lang = (catalog.kinds[entry.kind] or {})[1]
    if lang and catalog.managed(lang) then M.warm(lang, entry.root, entry.path) end
  end
  for _, client in ipairs(vim.lsp.get_clients({ _uninitialized = true })) do
    local root = client.config.root_dir
    if (removed[root] or {})[client.name] and not has_documents(client) then
      local stage = switching and switching.staged[root]
      local retained = stage and stage.name == client.name or false
      retained = retained or has_warm_requirement(client)
      if not retained and not client:is_stopped() then client:stop() end
    end
  end
  local previous, current = single_leases[snapshot.worktree] or {}, {}
  single_leases[snapshot.worktree] = current
  for _, entry in ipairs(snapshot.roots) do
    local lang = (catalog.kinds[entry.kind] or {})[1]
    if lang and not catalog.managed(lang) then
      local key = entry.kind .. "\0" .. entry.root
      local lease = previous[key] or { repo = snapshot.worktree, language = lang, name = catalog.names(lang)[1], native_lease = true }
      current[key] = lease
      lease.buf = marker_buffer(entry.path)
      lease.active = function()
        return (single_leases[snapshot.worktree] or {})[key] == lease
      end
    end
  end
  -- Publish every retained lease before synchronous root callbacks can release a shared client.
  for _, entry in ipairs(snapshot.roots) do
    local lease = current[entry.kind .. "\0" .. entry.root]
    if lease then
      warm_native(lease.name, entry.root, lease, function(ready, active)
        if start_single then start_single(entry, ready, active)
        else adapter.warm_server(lease.name, entry.root, entry.path, ready, active) end
      end)
    end
  end
  for key, lease in pairs(previous) do
    if not current[key] then update_lease(lease, nil) end
  end
  for operation in pairs(preparing) do reconcile(operation) end
end

local function projects(lang, scope, repo)
  local result = {}
  local function add(r, root, buf, attach)
    if scope == "worktree" and r ~= repo then return end
    if scope == "global" and select(2, preferences.get(lang, r)) == "worktree" then return end
    local p = result[root] or { repo = r, buf = buf, buffers = {} }
    result[root] = p
    if attach then p.buffers[buf] = true end
  end
  for root, entry in pairs(warm[lang] or {}) do add(entry.repo, root, marker_buffer(entry.marker), false) end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local ft, r, root = target(buf)
    if ft == lang then add(r, root, buf, true) end
  end
  return result
end

local function detach_unused(client, lang, desired, repo)
  if client.name == desired or not vim.tbl_contains(catalog.names(lang), client.name) then return end
  for _, buf in ipairs(vim.tbl_keys(client.attached_buffers)) do
    if api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == lang then vim.lsp.buf_detach_client(buf, client.id) end
  end
  for _, other in ipairs(catalog.get(client.name).filetypes) do
    if other ~= lang and serves(client, other) and M.selected(other, repo) == client.name then return end
  end
  if not client:is_stopped() then client:stop() end
end

local function initialized(stage, root)
  if stage.pending and stage.pending.error then error(stage.pending.error, 0) end
  local client = stage.id and vim.lsp.get_client_by_id(stage.id) or matching(stage.name, root)
  if stage.id and not client or client and client:is_stopped() then error(text("Server exited: ", "服务已退出：") .. stage.name, 0) end
  if client then
    stage.id = client.id
    if client.initialized then status.started(client) end
    return client.initialized
  end
  if not catalog.get(stage.name).async_start then error(text("Startup failed: ", "启动失败：") .. stage.name, 0) end
  return false
end

local function retire_previous(current, staged, lang)
  for _, client in ipairs(vim.lsp.get_clients({ _uninitialized = true })) do
    local root = client.config.root_dir
    if current[root] then
      local ok, reason = pcall(detach_unused, client, lang, staged[root].name, current[root].repo)
      if not ok then status.switch_error(client.name, tostring(reason), current[root].repo) end
    end
  end
end

local function release_expired_stages(staged, current)
  for root, stage in pairs(staged) do
    if not current[root] then
      staged[root] = nil
      if stage.pending then reconcile(stage.pending) end
      local client = stage.id and vim.lsp.get_client_by_id(stage.id) or matching(stage.name, root)
      if client and not stage.existing and not has_documents(client) and not has_warm_requirement(client)
          and not client:is_stopped() then
        client:stop()
      end
    end
  end
end

function M.switch(lang, name, scope, repo, done)
  done = done or function() end
  if scope == "enable" and name and catalog.singles[lang] == name then
    return adapter.enable(name, done)
  end
  if switching then return done(false, text("A switch is in progress", "正在切换后端")) end
  if not choices[lang] or not (scope == "global" or scope == "worktree" and repo)
      or not (vim.tbl_contains(choices[lang], name) or name == "auto" or name == "inherit" and scope == "worktree") then
    return done(false, text("Invalid backend selection", "后端选择无效"))
  end
  if repo then repo = vim.uv.fs_realpath(repo) or vim.fs.normalize(repo) end
  local state = { staged = {}, attached = {}, deadline = vim.uv.now() + 120000 }
  switching = state
  local function finish(ok, err, changes)
    switching = nil
    if ok then
      status.clear_switch(name, repo)
    else
      for _, attachment in ipairs(state.attached) do
        if api.nvim_buf_is_valid(attachment.buf) and vim.lsp.buf_is_attached(attachment.buf, attachment.id) then
          vim.lsp.buf_detach_client(attachment.buf, attachment.id)
        end
      end
      for root, stage in pairs(state.staged) do
        if stage.pending then reconcile(stage.pending) end
        local c = matching(stage.name, root)
        if c and not stage.existing then
          if M.selected(lang, stage.repo) ~= stage.name and api.nvim_buf_is_valid(stage.buf)
              and vim.bo[stage.buf].filetype == lang and vim.lsp.buf_is_attached(stage.buf, c.id) then
            vim.lsp.buf_detach_client(stage.buf, c.id)
          end
          if not M.includes(c, stage.repo) then c:stop() end
        end
      end
      status.switch_error(name, tostring(err), repo)
    end
    done(ok, err, ok and changes or {})
  end
  local function check_available(selected)
    local available, reason = adapter.available(selected)
    if not available then error((reason or text("Backend unavailable", "后端尚未就绪")) .. ": " .. (selected or lang), 0) end
  end
  local function prepare()
    if vim.uv.now() >= state.deadline then error(text("Server initialization timed out", "服务初始化超时"), 0) end
    if discovery.scanning(scope, repo) then return end
    local current = projects(lang, scope, repo)
    release_expired_stages(state.staged, current)
    if not next(state.staged) and vim.tbl_contains(choices[lang], name) then check_available(name) end
    local ready = true
    for root, project in pairs(current) do
      local stage = state.staged[root]
      if not stage then
        local selected = resolve(lang, preferences.preview(lang, project.repo, scope, name))
        check_available(selected)
        stage = { name = selected, existing = matching(selected, root), repo = project.repo, buf = project.buf,
          stage = true, language = lang, before = M.selected(lang, project.repo) }
        state.staged[root] = stage
        stage.active = function() return switching == state and state.staged[root] == stage end
        stage.id = start(selected, root, stage)
        if type(stage.id) ~= "number" then stage.id = nil end
      end
      if not initialized(stage, root) then ready = false end
    end
    if not ready then return end
    for root, project in pairs(current) do
      local id = state.staged[root].id
      for buf in pairs(project.buffers) do
        if not vim.lsp.buf_is_attached(buf, id) then
          assert(vim.lsp.buf_attach_client(buf, id), text("Could not attach to buffer", "附着文件失败"))
          table.insert(state.attached, { buf = buf, id = id })
        end
      end
    end
    local saved, err = preferences.set(lang, repo, scope, name)
    assert(saved, err)
    return current
  end
  local function step()
    local ok, ready = pcall(prepare)
    if not ok then return finish(false, ready) end
    if ready then
      local changes = {}
      for root, project in pairs(ready) do
        local stage = state.staged[root]
        if stage.before ~= stage.name then
          changes[#changes + 1] = { repo = project.repo, root = root, language = lang, before = stage.before, after = stage.name }
        end
      end
      local cleaned, err = pcall(retire_previous, ready, state.staged, lang)
      if not cleaned then status.switch_error(lang, tostring(err), repo) end
      return finish(true, nil, changes)
    end
    vim.defer_fn(step, 150)
  end
  vim.schedule(step)
end

local group = api.nvim_create_augroup("EditorBackendLaunches", { clear = true })
api.nvim_create_autocmd("LspAttach", {
  group = group,
  callback = vim.schedule_wrap(function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client or client:is_stopped() then return end
    detach_unselected(client)
    for operation in pairs(preparing) do
      if operation.name == client.name and (operation.root == client.config.root_dir or operation.attach and operation.buf == ev.buf) then
        observe(operation, client)
      end
    end
  end),
})
api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
  group = group,
  callback = function(ev)
    documents[ev.buf] = nil
    if ev.event == "BufWipeout" then markers[ev.buf] = nil end
  end,
})

return M
