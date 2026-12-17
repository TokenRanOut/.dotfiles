local M = {}
local api = vim.api
local context = require("editor.project.context")
local discovery = require("editor.project.discovery")
local backends = require("editor.language.backends")
local catalog = require("editor.language.catalog")
local status = require("editor.language.status")
local text = require("editor.i18n").text
local queries = {}
local installed = false

local function project(value)
  if type(value) == "table" then return vim.deepcopy(value) end
  return require("editor.workspace").current(value)
end

function M.clients(buf, method, initializing)
  buf = (buf == nil or buf == 0) and api.nvim_get_current_buf() or buf
  local repo = context.worktree(buf)
  local clients = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = not repo and buf or nil, _uninitialized = initializing })) do
    local root = client.config.root_dir
    local belongs = not repo or type(root) == "string" and context.worktree_at(root) == repo
      and backends.includes(client, repo, vim.bo[buf].filetype)
    if belongs and (not method or not client.initialized or client:supports_method(method, buf)) then
      clients[#clients + 1] = client
    end
  end
  return clients
end

function M.supports(method)
  return function(ctx)
    if #vim.lsp.get_clients({ bufnr = ctx.buf, method = method }) > 0 then return true end
    return false, text("No language server supports this action for this file.", "当前文件没有支持此操作的语言服务。")
  end
end

function M.selection(buf, language)
  buf = buf or api.nvim_get_current_buf()
  local selected = backends.selection(buf)
  if language and language ~= selected.language then
    selected.language = language
    selected.preferred, selected.source = require("editor.language.preferences").get(language, selected.repo)
    selected.name = backends.selected(language, selected.repo)
  end
  local active = {}
  for _, client in ipairs(M.clients(buf)) do active[client.name] = true end
  selected.candidates = backends.candidates(selected.language)
  for _, candidate in ipairs(selected.candidates) do
    candidate.running = active[candidate.name] or false
    candidate.status = status.for_document(candidate.name, buf)
  end
  return selected
end

function M.current(buf)
  return backends.current(buf)
end

function M.languages(buf)
  local repo = context.worktree(buf)
  local languages, seen = {}, {}
  local function add(lang)
    if seen[lang] or #catalog.names(lang) == 0 then return end
    seen[lang], languages[#languages + 1] = true, lang
  end
  for _, kind in ipairs(repo and discovery.kinds(repo) or {}) do
    for _, lang in ipairs(catalog.kinds[kind] or { kind }) do add(lang) end
  end
  if #languages == 0 then
    for _, lang in ipairs(catalog.languages) do add(lang) end
  end
  return languages
end

function M.status(value)
  local ctx = project(value)
  local selected = M.selection(ctx.buf)
  local clients = M.clients(ctx.buf, nil, true)
  local ready, starting = 0, 0
  local names = {}
  if selected.name then names[selected.name] = true end
  for _, client in ipairs(clients) do
    names[client.name] = true
    if client.initialized then ready = ready + 1 else starting = starting + 1 end
  end
  for _, kind in ipairs(ctx.worktree and discovery.kinds(ctx.worktree) or {}) do
    for _, language in ipairs(catalog.kinds[kind] or {}) do
      local name = backends.selected(language, ctx.worktree)
      if name then names[name] = true end
    end
  end
  local failures, seen = {}, {}
  for name in vim.spairs(names) do
    local reason = status.for_document(name, ctx.buf)
    if reason and not seen[reason] then failures[#failures + 1], seen[reason] = reason, true end
  end
  return {
    selection = selected, ready = ready, starting = starting,
    preparing = backends.preparing(ctx.buf, true),
    discovering = ctx.worktree and discovery.scanning("worktree", ctx.worktree) or false,
    reason = #failures > 0 and table.concat(failures, "; ") or nil,
  }
end

function M.ensure(value)
  local ctx = project(value)
  if api.nvim_buf_is_valid(ctx.buf) then backends.attach(ctx.buf) end
  if ctx.worktree then discovery.ensure(ctx.worktree) end
  return M.status(ctx)
end

local function query_spec(kind)
  return kind == "workspace_symbols" and require("editor.analysis.symbols")
    or require("editor.analysis.documents").spec(kind)
end

local function query_services(ctx, spec)
  local ready = {}
  local pending = spec.workspace and ctx.worktree and discovery.scanning("worktree", ctx.worktree) or false
  pending = pending or backends.preparing(ctx.buf, spec.workspace)
  local clients = spec.workspace and M.clients(ctx.buf, spec.method, true)
    or vim.lsp.get_clients({ bufnr = ctx.buf, _uninitialized = true })
  for _, client in ipairs(clients) do
    if not client.initialized then
      pending = true
    elseif not spec.eligible or spec.eligible(client, ctx.buf) then
      ready[#ready + 1] = client
    end
  end
  if #ready == 0 and not pending and spec.fallback then ready[1] = spec.fallback(ctx) end
  return ready, pending
end

local function query_context(request, spec)
  local ctx = project(request.context or request.buf)
  if spec.workspace then return ctx end
  if not ctx.cursor and api.nvim_get_current_buf() == ctx.buf then
    ctx.win = api.nvim_get_current_win()
    ctx.cursor = api.nvim_win_get_cursor(ctx.win)
  end
  ctx.changedtick = ctx.changedtick or api.nvim_buf_get_changedtick(ctx.buf)
  return ctx
end

local function query_runtime(ctx, spec)
  return {
    on_close = function(operation) queries[operation] = nil end,
    ensure = function() return M.ensure(ctx) end,
    reason = function() return M.status(ctx).reason end,
    valid = function()
      return spec.workspace or api.nvim_buf_get_changedtick(ctx.buf) == ctx.changedtick
    end,
    services = function() return query_services(ctx, spec) end,
  }
end

function M.query(request)
  local spec = assert(query_spec(request.kind), "Unknown analysis query: " .. tostring(request.kind))
  local ctx = query_context(request, spec)
  local runtime = query_runtime(ctx, spec)
  local operation = spec.start(request, ctx, runtime)
  queries[operation] = { context = ctx, workspace = spec.workspace, language = vim.bo[ctx.buf].filetype }
  return operation
end

function M.available(kind, value)
  local ctx = project(value)
  local spec = query_spec(kind)
  if not spec then return false end
  local ready, pending = query_services(ctx, spec)
  return #ready > 0 or pending
end

function M.select_backend(choice, done)
  backends.switch(choice.language, choice.name, choice.scope, choice.worktree, function(ok, reason, changes)
    if ok then
      local active = vim.tbl_keys(queries)
      for _, operation in ipairs(active) do
        local query = queries[operation]
        for _, change in ipairs(changes or {}) do
          local ctx = query and query.context
          local same_project = ctx and (change.repo and ctx.worktree == change.repo
            or not ctx.worktree and vim.fs.relpath(change.root, context.directory(ctx.buf)) ~= nil)
          if same_project and (query.workspace or query.language == change.language) then
            operation:cancel()
            break
          end
        end
      end
    end
    if done then done(ok, reason, changes) end
  end)
end

function M.sync(snapshot)
  backends.sync(snapshot)
end

function M.setup()
  if installed then return end
  installed = true
  local adapter = require("editor.language.adapter")
  status.setup()
  adapter.setup()
  local group = api.nvim_create_augroup("EditorLanguageServers", { clear = true })
  api.nvim_create_autocmd("FileType", { group = group, callback = function(ev) backends.attach(ev.buf) end })
  api.nvim_create_autocmd("BufDelete", { group = group, callback = function(ev)
    for _, operation in ipairs(vim.tbl_keys(queries)) do
      if queries[operation] and queries[operation].context.buf == ev.buf then operation:cancel() end
    end
  end })
  for _, buf in ipairs(api.nvim_list_bufs()) do backends.attach(buf) end
  discovery.setup(M.sync)
end

return M
