local M = {}
local api = vim.api
local text = require("editor.i18n").text
local quickfix = require("editor.integrations.tools_results")

local function title()
  return text("Failed tests", "失败测试")
end

function M.report(backend, items)
  quickfix.publish(title(), items)
  local message = backend == "jdtls" and text("Java tests failed. See the debug console.", "Java 测试失败，可查看调试控制台。")
    or text("Tests failed. See failed tests.", "测试失败，可查看失败测试。")
  vim.notify(message, vim.log.levels.WARN)
end

local function location(item, navigation)
  local buf = item.bufnr
  if not (buf and buf > 0 and api.nvim_buf_is_valid(buf)) then buf = nil end
  local path = item.filename
  if not path and buf then path = api.nvim_buf_get_name(buf) end
  local target = navigation.target({ resource = { buf = buf, path = path ~= "" and path or nil },
    location = { quickfix = item } })
  return { item = item, target = target, path = navigation.path(target) or "" }
end

local function collect(on_results)
  local navigation = require("editor.navigation")
  require("editor.integrations.tools_tests").failed_results(function(neotest)
    local results = {}
    for _, items in ipairs({ neotest, require("editor.integrations.tools_jvm").failed_tests() }) do
      for _, item in ipairs(items) do
        results[#results + 1] = location(item, navigation)
      end
    end
    on_results(results)
  end)
end

function M.show()
  local navigation = require("editor.navigation")
  return navigation.await(navigation.capture(), collect, function(results)
    if #results == 0 then return vim.notify(text("No failed tests", "没有失败测试")) end
    table.sort(results, function(a, b)
      if a.path ~= b.path then return a.path < b.path end
      local row, other_row = a.item.lnum or 0, b.item.lnum or 0
      if row ~= other_row then return row < other_row end
      local col, other_col = a.item.col or 0, b.item.col or 0
      if col ~= other_col then return col < other_col end
      return (a.item.text or "") < (b.item.text or "")
    end)
    local items = vim.tbl_map(function(result) return result.item end, results)
    quickfix.open(title(), items)
  end)
end

local function compare_cursor(a, b)
  if a[1] ~= b[1] then return a[1] < b[1] and -1 or 1 end
  if a[2] ~= b[2] then return a[2] < b[2] and -1 or 1 end
  return 0
end

local function adjacent(results, path, cursor, step, navigation)
  table.sort(results, function(a, b) return a.path < b.path end)
  local first, last = 1, #results
  if step < 0 then first, last = last, first end
  local selected
  for index = first, last, step do
    local result = results[index]
    if selected and result.path ~= selected.path then break end
    local before = result.path < path and step < 0
    local after = result.path > path and step > 0
    if result.path ~= "" and (path == "" or result.path == path or before or after) then
      local position = navigation.position(result.target)
      -- Resolve every candidate in this file before choosing a position; old lines may converge.
      if position and (result.path ~= path or compare_cursor(position, cursor) == step)
        and (not selected or compare_cursor(position, selected.cursor) == -step) then
        selected = { path = result.path, resource = result.target.resource, cursor = position }
      end
    end
  end
  return selected
end

function M.jump(direction)
  assert(direction == "next" or direction == "previous", "Choose a failed test direction")
  local navigation = require("editor.navigation")
  local source = navigation.capture()
  local path = location({ bufnr = source.buf }, navigation).path
  local step = direction == "next" and 1 or -1
  return navigation.await(source, collect, function(results)
    local selected = adjacent(results, path, source.cursor, step, navigation)
    if selected then
      return navigation.open({ resource = selected.resource, location = { cursor = selected.cursor } }, source)
    end
    local message = #results == 0 and text("No failed tests", "没有失败测试")
      or (step > 0 and text("No later failed test", "已到失败测试末尾") or text("No earlier failed test", "已到失败测试开头"))
    vim.notify(message)
  end)
end

return M
