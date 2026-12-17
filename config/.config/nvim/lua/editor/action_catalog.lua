local M = {}
local commands = require("editor.catalog.commands")
local operations = require("editor.catalog.operations")
local panels = require("editor.catalog.panels")
local native = require("editor.catalog.native")

local subcommands = {}
for _, group in pairs(operations) do
  for _, item in ipairs(group) do
    local name = item.command or item.id:match("^ex:(.+)")
    if name then subcommands[name] = item end
  end
end

function M.labels(name, desc, ctx, ex)
  local item = subcommands[name]
  if item then return item.en, item.zh, item.keywords end
  local command = commands[name]
  if command then return unpack(command) end
  if ex then return end
  local en, zh, aliases = panels.labels(name, desc, ctx)
  if en then return en, zh, aliases end
  return native.labels(name, desc)
end

local function add_plugin(items, plugin, item)
  local line = item.command
  if item.run or not line or vim.fn.exists(":" .. line:match("^[%w]+")) == 2 then
    items[#items + 1] = item
    return
  end
  -- Some plugins expose only a few lazy-loading commands. Load an unregistered
  -- public command on selection so it is searchable even before first use.
  items[#items + 1] = vim.tbl_extend("force", item, {
    run = function()
      require("lazy").load({ plugins = { plugin } })
      vim.cmd(line)
    end,
  })
  items[#items].command = nil
end

function M.extras(ctx, page_only)
  local items = {}
  if not page_only then native.collect(items, ctx) end
  local lazy = package.loaded.lazy
  if not lazy then return items end

  local plugins = {}
  for _, plugin in ipairs(lazy.plugins()) do
    if vim.fn.isdirectory(plugin.dir) == 1 then
      plugins[plugin.name] = true
      -- Quicker 的刷新、应用编辑只在结果列表中提供，且没有对应的局部映射。
      local page = plugin.name == "quicker.nvim" and vim.bo[ctx.buf].filetype == "qf"
      if page or not page_only then
        for _, item in ipairs(operations[plugin.name] or {}) do
          add_plugin(items, plugin.name, page and vim.tbl_extend("force", item, { page = true }) or item)
        end
      end
    end
  end
  if not page_only and plugins["snacks.nvim"] and _G.Snacks then require("editor.catalog.pickers").collect(items, ctx) end
  panels.collect(items, ctx, plugins, page_only)
  return items
end

return M
