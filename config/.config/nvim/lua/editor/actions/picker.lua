local M = {}
local text = require("editor.i18n").text

local function title(page_only)
  if page_only then return text("Current page actions", "当前页面操作") end
  return text("Editor actions", "编辑器动作")
end

local function format(item)
  local ret = { { item.label, item.reason and "Comment" or nil, field = "label" } }
  if item.shortcut then ret[#ret + 1] = { "   " .. item.shortcut, "SnacksPickerKeymapLhs" } end
  if item.reason then ret[#ret + 1] = { "   " .. item.reason, "Comment" } end
  return ret
end

local function priority(item, query)
  -- 直接命中的禁用动作仍应显示在无关的模糊匹配前，便于查看原因。
  local base = item.reason and 3 or 0
  if query == "" then return base end
  local en, zh, term = item.en:lower(), item.zh:lower(), query:lower()
  if item.shortcut == query or item.command == query or (item.aliases and item.aliases[query])
    or en == term or zh == term then return base end
  if en:find(term, 1, true) or zh:find(term, 1, true) then return base + (item.action and 1 or 2) end
  return item.reason and 7 or 6
end

local function snacks(items, pattern, done, page_only)
  local selected, query = nil, pattern or ""
  return Snacks.picker.pick({
    source = page_only and "editor_page_actions" or "editor_actions",
    title = title(page_only), items = items, pattern = pattern,
    main = { current = true }, layout = { preset = "select" }, format = format,
    show_empty = true, auto_confirm = false,
    matcher = { file_pos = false, filename_bonus = false },
    filter = { transform = function(_, filter) query = vim.trim(filter.pattern) end },
    sort = function(a, b)
      local left, right = priority(a, query), priority(b, query)
      if left ~= right then return left < right end
      if a.score ~= b.score then return a.score > b.score end
      return a.idx < b.idx
    end,
    win = { input = { keys = { ["<Esc>"] = { "cancel", mode = { "i", "n" } } } } },
    confirm = function(picker, item)
      if not item then return end
      if item.reason then return vim.notify(item.reason, vim.log.levels.INFO) end
      selected = item
      picker:close()
    end,
    on_close = function() vim.schedule(function() done(selected) end) end,
  })
end

local function native(items, pattern, done, page_only)
  local search = { label = text("Search actions…", "搜索动作…") }
  local prev = { label = text("Previous page", "上一页") }
  local more = { label = text("Next page", "下一页") }
  local function browse(query, page)
    local matches = items
    if query ~= "" then
      local groups, term = {}, vim.trim(query)
      for _, item in ipairs(vim.fn.matchfuzzy(items, query, { key = "text" })) do
        local rank = priority(item, term)
        groups[rank] = groups[rank] or {}
        table.insert(groups[rank], item)
      end
      matches = {}
      for rank = 0, 7 do vim.list_extend(matches, groups[rank] or {}) end
    end
    local size = math.max(1, vim.o.lines - vim.o.cmdheight - 8)
    local choices = { search }
    if page > 1 then choices[#choices + 1] = prev end
    for i = (page - 1) * size + 1, math.min(page * size, #matches) do choices[#choices + 1] = matches[i] end
    if #matches > page * size then choices[#choices + 1] = more end
    local prompt = title(page_only) .. (query ~= "" and (" · " .. query) or "")
    vim.ui.select(choices, {
      prompt = prompt, kind = "editor_actions",
      format_item = function(item)
        return item.label .. (item.shortcut and ("   " .. item.shortcut) or "") .. (item.reason and ("   " .. item.reason) or "")
      end,
    }, function(item)
      if not item then return done() end
      if item == search then
        vim.ui.input({ prompt = search.label .. " ", default = query }, function(value)
          if value == nil then return done() end
          vim.schedule(function() browse(value, 1) end)
        end)
      elseif item == prev or item == more or item.reason then
        if item.reason then vim.notify(item.reason, vim.log.levels.INFO) end
        vim.schedule(function() browse(query, page + (item == prev and -1 or item == more and 1 or 0)) end)
      else
        done(item)
      end
    end)
  end
  browse(pattern or "", 1)
end

function M.open(items, pattern, done, page_only)
  if _G.Snacks and Snacks.picker then return snacks(items, pattern, done, page_only) end
  return native(items, pattern, done, page_only)
end

return M
