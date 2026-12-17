local M = {}
local api = vim.api
local text = require("editor.i18n").text
local action_context = require("editor.actions.context")
local empty_ns = api.nvim_create_namespace("editor.reading.empty")

local titles = {
  files = { "Open file  ·  @ Symbols  > Actions", "打开文件  ·  @ 符号  > 命令" },
  explorer = { "Files", "文件" },
  buffers = { "Open files", "已打开的文件" },
  grep = { "Project text", "项目文本" },
  jumps = { "Jump list", "跳转历史" },
  editor_actions = { "Editor actions", "编辑器动作" },
  select = { "Select", "选择" },
  lsp_definitions = { "Definitions", "定义", symbol = true },
  peek = { "Peek definition", "预览定义" },
  lsp_implementations = { "Implementations", "实现", symbol = true },
  lsp_type_definitions = { "Type definitions", "类型定义", symbol = true },
  lsp_super_declarations = { "Super declarations", "上级声明", symbol = true },
  lsp_references = { "References", "引用", symbol = true },
  lsp_incoming_calls = { "Incoming calls", "调用方", symbol = true },
  lsp_outgoing_calls = { "Outgoing calls", "被调用方", symbol = true },
  lsp_symbols = { "Document symbols", "当前文件符号" },
  lsp_workspace_symbols = { "Workspace symbols", "工作区符号" },
}

local function failure_details(picker)
  local state = picker.editor_analysis_state
  if not state or not state.reason then return end
  local lines = {}
  for _, err in ipairs(state.errors) do
    lines[#lines + 1] = err.name .. ": " .. err.reason
  end
  if #lines == 0 or state.errors[1].reason ~= state.reason then table.insert(lines, 1, state.reason) end
  vim.notify(table.concat(lines, "\n"), vim.log.levels.WARN)
end

local function analysis_title(picker, state, workspace, has_results)
  local title = picker.opts.title
  local scope
  if workspace then
    scope = picker.opts.editor_dependencies and text("Project + dependencies", "项目 + 依赖") or text("Project", "项目")
    title = title .. " · " .. scope
  end
  local progress = state.pending > 0 and " · " .. text("Searching…", "正在查询…") or ""
  local width = api.nvim_win_get_width(picker.list.win.win) - 4
  local function fit(suffix)
    local full = title .. progress .. suffix
    if scope and vim.fn.strdisplaywidth(full) > width then return scope .. progress .. suffix end
    return full
  end
  -- 输入栏已有匹配数/总数。标题优先保留范围和进度，长错误按需展开。
  if has_results and state.reason then
    local warning = text("Partial failure", "部分查询失败")
    if #state.errors <= 1 and not state.reason:find("[\r\n]") then
      local full = fit(" · " .. warning .. ": " .. state.reason)
      if vim.fn.strdisplaywidth(full) <= width then return full end
    end
    local compact = fit(" · " .. warning .. " (F2)")
    return vim.fn.strdisplaywidth(compact) <= width and compact or fit(" · ! F2")
  end
  return fit("")
end

local function empty_hint(picker, item)
  local buf = picker.list.win.buf
  if not buf or not api.nvim_buf_is_valid(buf) then return end
  local state = picker.editor_analysis_state
  local workspace = picker.opts.source == "lsp_workspace_symbols"
  local has_results = item ~= nil or picker.list:count() > 0
  local searching = state and state.pending > 0
  if state then
    local title = analysis_title(picker, state, workspace, has_results)
    if title ~= picker.title then
      picker.title = title
      picker:update_titles()
    end
  end
  if has_results or searching or (state and picker:count() > 0 and picker:is_active()) then
    api.nvim_buf_del_extmark(buf, empty_ns, 1)
  else
    local hint = text("No matches", "没有匹配项")
    if state and state.reason then
      hint = state.reason
    elseif state and state.unavailable then
      hint = workspace and text("No workspace symbol server is ready", "工作区符号服务尚未就绪")
        or text("No analysis server is ready", "分析服务尚未就绪")
    elseif state and workspace and not picker.opts.editor_dependencies then
      hint = hint .. text(" · Ctrl-g: include dependencies", " · Ctrl-g：纳入依赖")
    end
    api.nvim_buf_set_extmark(buf, empty_ns, 0, 0, {
      id = 1, right_gravity = false, virt_text_pos = "overlay",
      virt_text = { { " " .. hint, state and state.reason and "DiagnosticWarn" or "Comment" } },
    })
  end
end

local function show_hint(picker)
  empty_hint(picker, picker:current())
end

M.symbol_status = show_hint

local function result_query(picker)
  local filter, parts = picker:filter(), {}
  for _, value in ipairs({ picker.opts.editor_reading_symbol or "", filter.search, filter.pattern }) do
    local query = vim.trim(value)
    if query ~= "" and query ~= parts[#parts] then parts[#parts + 1] = query end
  end
  return table.concat(parts, " · ")
end

local function result_title(context)
  local title = text(unpack(titles[context.editor_reading_title]))
  return context.query == "" and title or title .. " · " .. context.query
end

local function export_results(picker)
  local context = { editor_reading_title = picker.opts.editor_reading_title, query = result_query(picker) }
  picker:norm(function()
    -- Snacks 从当前列表创建新列表；先移到栈末，保留 :colder 之后的历史。
    local newer = vim.fn.getqflist({ nr = "$" }).nr - vim.fn.getqflist({ nr = 0 }).nr
    if newer > 0 then vim.cmd("silent cnewer " .. newer) end
    Snacks.picker.actions.qflist(picker)
    vim.fn.setqflist({}, "a", { title = result_title(context), context = context })
    -- 调用层级与符号条目只含符号名；quicker 编辑的是完整源码行。
    if picker.opts.source ~= "grep" then require("quicker").refresh() end
  end)
end

-- 排序只影响显示，不删去测试或项目外的调用位置。
local function call_options()
  return {
    format = "file", transform = function(item) item.comment = item.name end,
    matcher = { sort_empty = true }, sort = { fields = { "source_rank", "score:desc", "file", "idx" } },
  }
end

local function responsive_layout()
  return vim.o.columns >= 120 and "default" or "select"
end

local function configure_title(opts)
  local label = opts.editor_reading_title
  if opts.source == "explorer" or opts.source == "editor_actions" then label = opts.source end
  if opts.source == "select" and opts.title == "Select" then label = "select" end
  if titles[label] then
    opts.editor_reading_title = label
    opts.title = text(unpack(titles[label]))
  end
end

function M.options()
  local kinds = { Unknown = "?" }
  for kind, number in pairs(vim.lsp.protocol.SymbolKind) do
    if type(number) == "number" then kinds[kind] = kind end
  end
  local calls = call_options()
  return {
    explorer = { enabled = true, replace_netrw = false },
    input = {
      enabled = true, icon = "",
      config = function(opts) opts.prompt = opts.prompt or text("Input", "输入") end,
      win = { keys = { i_esc = { "<Esc>", "cancel", mode = "i" } } },
    },
    terminal = { enabled = true, win = { position = "bottom", wo = {
      winbar = "%{v:lua.require'editor.i18n'.text('Terminal','终端')} · %{get(b:, 'term_title', '')}",
    } } },
    picker = {
      enabled = true, ui_select = true, prompt = "› ", layout = { preset = responsive_layout },
      icons = {
        files = { enabled = false }, git = { enabled = false }, ui = { live = "●" },
        diagnostics = { Error = "E", Warn = "W", Info = "I", Hint = "H" }, kinds = kinds,
      },
      formatters = { file = { filename_first = true, truncate = "center", min_width = 26 } },
      win = { input = { keys = { ["<Esc>"] = { "cancel", mode = { "i", "n" } } } } },
      sources = vim.tbl_deep_extend("force", require("editor.reading.analysis_results").sources(), {
        explorer = {
          layout = { preset = "sidebar", layout = { width = 30, min_width = 24 } },
          format = function(item, picker)
            if item.dir then item.label = item.open and "▾" or "▸" end
            return Snacks.picker.format.file(item, picker)
          end,
          win = { list = { keys = { ["<leader>/"] = false } } },
        },
        select = { show_empty = true, on_show = show_hint, on_change = empty_hint },
        grep = { regex = false },
        lsp_references = { include_current = true },
        lsp_workspace_symbols = {
          matcher = { sort_empty = true }, sort = { fields = { "source_rank", "score:desc", "idx" } },
          format = function(item, picker)
            local row = Snacks.picker.format.lsp_symbol(item, picker)
            if item.source_rank == 3 then table.insert(row, 1, { text("[Dependency] ", "[依赖] "), "Comment" }) end
            return row
          end,
          actions = { toggle_dependencies = function(picker)
            picker.opts.editor_dependencies = not picker.opts.editor_dependencies
            picker:find({ refresh = true })
          end },
          win = {
            input = { b = { editor_symbol_input = true }, keys = { ["<c-g>"] = { "toggle_dependencies", mode = { "i", "n" } } } },
            list = { keys = { ["<c-g>"] = "toggle_dependencies" } },
          },
        },
        lsp_incoming_calls = calls, lsp_outgoing_calls = vim.deepcopy(calls),
      }),
      config = configure_title,
    },
  }
end

local function cursor_word()
  local col = api.nvim_win_get_cursor(0)[2]
  return vim.fn.match(api.nvim_get_current_line(), [[\k]], col) == col and vim.fn.expand("<cword>") or ""
end

local function view_options(label)
  local symbol = titles[label].symbol and cursor_word() or nil
  local confirm = require("editor.navigation").confirm()
  local context = require("editor.reading.analysis_results").context(label)
  return {
    editor_reading_title = label, editor_reading_symbol = symbol,
    editor_analysis_context = context,
    cwd = require("editor").root(), show_empty = true, auto_confirm = false,
    main = vim.bo.buftype == "nowrite" and { current = true } or nil,
    confirm = function(picker, item, action)
      if picker.editor_analysis_state and picker.editor_analysis_state.phase == "cancelled" then return end
      return confirm(picker, item, action)
    end,
    win = context and {
      input = { keys = { ["<F2>"] = { "failure_details", mode = { "i", "n" } } } },
      list = { keys = { ["<F2>"] = "failure_details" } },
    } or nil,
    jump = { reuse_win = false, tagstack = symbol ~= nil and symbol ~= "" },
    on_show = show_hint, on_change = empty_hint, actions = { qflist = export_results, failure_details = failure_details },
  }
end

function M.open(source, opts)
  return Snacks.picker.pick(source, vim.tbl_deep_extend("force", view_options(source), opts or {}))
end

local function unique_target(item, ctx)
  ctx.meta.targets = ctx.meta.targets or {}
  local key = table.concat({ item.file, item.pos[1], item.pos[2] }, "\0")
  if ctx.meta.targets[key] then return false end
  ctx.meta.targets[key] = true
end

function M.jump(source, opts)
  -- 即使语言服务响应慢，也等到能判定目标数量再决定是否显示列表。
  return M.open(source, vim.tbl_extend("force", {
    auto_confirm = true, show_empty = false, show_delay = math.huge, include_current = true, transform = unique_target,
  }, opts or {}))
end

function M.peek()
  return M.open("lsp_definitions", {
    editor_reading_title = "peek", include_current = true,
    layout = { preset = function() return vim.o.columns >= 120 and "default" or "vertical" end },
  })
end

local function literal_filter(picker, filter)
  local query = picker:filter().search
  if picker.opts.editor_reading_multiline then
    query = query:gsub("\\([\\n])", { n = "\n", ["\\"] = "\\" })
  end
  local multiline = query:find("\n", 1, true) ~= nil
  -- Snacks 会把空白后的 -- 解析为 rg 参数；这种文本及跨行选区改用转义后的字面模式。
  picker.opts.regex = multiline or query:find("%s%-%-") ~= nil
  picker.opts.args = multiline and { "--multiline", "--vimgrep" } or nil
  filter.search = picker.opts.regex and vim.fn.escape(query, "\\^$.*+?()[]{}|-"):gsub("\n", "\\r?\\n") or query
end

local function cancel_to_selection(selection)
  return function(picker)
    picker:norm(function()
      Snacks.picker.actions.cancel(picker)
      if api.nvim_get_current_win() == selection.win and api.nvim_get_current_buf() == selection.buf then
        action_context.restore(selection)
      end
    end)
  end
end

function M.grep(query, selection)
  query = query or ""
  local multiline = query:find("\n", 1, true) ~= nil
  return M.open("grep", {
    search = multiline and query:gsub("\\", "\\\\"):gsub("\n", "\\n") or query,
    editor_reading_multiline = multiline, filter = { transform = literal_filter },
    actions = selection and { cancel = cancel_to_selection(selection) } or nil,
    toggles = { regex = false }, win = { input = { keys = { ["<a-r>"] = false } } },
  })
end

function M.grep_word()
  local mode = vim.fn.mode()
  if mode == "n" then return M.grep(cursor_word()) end
  local selection = action_context.capture()
  local lines = vim.fn.getregion(selection.anchor, vim.fn.getpos("."), { type = mode })
  action_context.leave_visual()
  return M.grep(table.concat(lines, "\n"), selection)
end

function M.symbols(pattern)
  return M.open("lsp_symbols", { pattern = pattern })
end

-- 只解释开头的前缀；文件、符号和命令各自由原生 picker 筛选并执行。
local function route_files(picker, filter)
  local prefix = filter.pattern:sub(1, 1)
  if prefix ~= "@" and prefix ~= ">" then return end
  picker:norm(function()
    if picker.closed then return end
    local query = picker.input:get()
    if query:sub(1, 1) ~= prefix then return end
    Snacks.picker.actions.cancel(picker)
    vim.schedule(function()
      local pattern = query:sub(2)
      if prefix == "@" then M.symbols(pattern) else require("editor.actions").open(pattern) end
    end)
  end)
end

function M.files()
  return M.open("files", { filter = { transform = route_files } })
end

local function translate_result_titles()
  for nr = 1, vim.fn.getqflist({ nr = "$" }).nr do
    local list = vim.fn.getqflist({ nr = nr, id = 0, context = 0 })
    local ctx = list.context
    if type(ctx) == "table" and titles[ctx.editor_reading_title] then
      vim.fn.setqflist({}, "a", { id = list.id, title = result_title(ctx) })
    end
  end
end

function M.language_changed()
  if not package.loaded["snacks.picker"] then return end
  for _, picker in ipairs(Snacks.picker.get({ tab = false })) do
    if titles[picker.opts.editor_reading_title] then
      configure_title(picker.opts)
      picker.title = picker.opts.title
      picker:update_titles()
      if picker.opts.on_show == show_hint and picker.shown then show_hint(picker) end
    end
  end
  translate_result_titles()
  vim.cmd.redrawstatus()
end

return M
