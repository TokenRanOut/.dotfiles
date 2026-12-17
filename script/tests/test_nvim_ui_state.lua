-- Run in separate processes with isolated XDG_STATE_HOME and UI_STATE_TEST_PHASE.
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:append(root .. "/config/.config/nvim")
vim.opt.swapfile = false
vim.opt.undofile = false
local state = require("config.ui-state")
local specs = dofile(root .. "/config/.config/nvim/lua/plugins/ui.lua")
local phase = assert(vim.env.UI_STATE_TEST_PHASE)
local state_file = vim.fn.stdpath("state") .. "/ui.json"
local ids = { "git_blame", "indent_guides", "code_context", "motion_hints" }
local keys = { ["<leader>ub"] = true, ["<leader>ui"] = true, ["<leader>uc"] = true, ["<leader>up"] = true }

local function main()
  local themes = dofile(root .. "/config/.config/nvim/lua/plugins/themes.lua")[1]
  assert(themes.keys[1][2] == "<cmd>Themery<cr>" and themes.config == nil)
  if phase == "corrupt" then
    for _, id in ipairs(ids) do assert(state.get(id) == true) end
    print("PASS: Invalid JSON falls back to defaults")
    return
  elseif phase == "write_error" then
    vim.notify = function() end
    assert(not state.save("motion_hints", false))
    assert(state.get("motion_hints") == true)
    print("PASS: Failed writes do not replace preferences or crash")
    return
  end
  local full = phase == "full_off" or phase == "full_on"
  local expected = phase ~= "reload" and phase ~= "full_off"
  for _, id in ipairs(ids) do assert(state.get(id) == expected, id) end
  if phase == "defaults" then
    assert(vim.fn.filereadable(state_file) == 0)
    print("PASS: Defaults need no state file; theme management is unchanged")
    return
  end
  local plugin_root = vim.env.HOME .. "/.local/share/nvim/lazy"
  for _, plugin in ipairs({ "gitsigns.nvim", "indent-blankline.nvim", "nvim-treesitter-context", "precognition.nvim" }) do
    vim.opt.rtp:append(plugin_root .. "/" .. plugin)
  end
  local modules = {
    ["lewis6991/gitsigns.nvim"] = "gitsigns",
    ["lukas-reineke/indent-blankline.nvim"] = "ibl",
    ["nvim-treesitter/nvim-treesitter-context"] = "treesitter-context",
    ["tris203/precognition.nvim"] = "precognition",
  }
  if full then
    require("lazy").load({ plugins = { "gitsigns.nvim", "indent-blankline.nvim", "nvim-treesitter-context", "precognition.nvim" } })
  else
    for _, spec in ipairs(specs) do
      local module = modules[spec[1]]
      if module then
        require(module).setup(spec.opts())
      end
    end
  end
  local function visible_hints()
    local toggled = require("precognition").toggle()
    require("precognition").toggle()
    return not toggled
  end
  assert(visible_hints() == expected)
  assert(require("treesitter-context").enabled() == expected)
  local colorscheme = vim.g.colors_name
  local toggled = 0
  for _, spec in ipairs(specs) do
    for _, key in ipairs(spec.keys or {}) do
      if keys[key[1]] then
        assert(type(key[2]) == "function" and type(key.desc) == "string")
        if full then
          local lhs = key[1]:gsub("<leader>", vim.g.mapleader)
          local callback = vim.fn.maparg(lhs, "n", false, true).callback
          assert(type(callback) == "function")
          callback()
        else
          key[2]()
        end
        toggled = toggled + 1
      end
    end
  end
  assert(toggled == 4)
  local saved = vim.json.decode(table.concat(vim.fn.readfile(state_file), "\n"))
  for _, id in ipairs(ids) do
    assert(state.get(id) == not expected, id)
    assert(saved[id] == not expected, id)
  end
  assert(saved.theme == nil)
  assert(vim.g.colors_name == colorscheme)
  assert(visible_hints() == not expected)
  assert(require("treesitter-context").enabled() == not expected)
  print("PASS: Four real plugin toggles persist; motion/context state matches; phase=" .. phase)
end

local ok, err = xpcall(main, debug.traceback)
if not ok then print(err); vim.cmd("cquit 1") end
vim.cmd("qa!")
