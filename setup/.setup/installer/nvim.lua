-- Run without the user's init.lua: a partial plugin installation must be repairable.
local mode = arg[1]
assert(mode == "install" or mode == "sync" or mode == "doctor", "Expected install, sync or doctor")
local config = vim.env.HOME .. "/.dotfiles/config/.config/nvim"
vim.opt.runtimepath:prepend(config)
local health = require("editor.health")

if mode ~= "doctor" then
  local missing = health.missing_links()
  if #missing > 0 then
    io.stderr:write("Run dotfile install nvim. Check config links: " .. table.concat(missing, ", ") .. "\n")
    os.exit(1)
  end
  if vim.fn.executable("git") ~= 1 then
    io.stderr:write("Install Git before running dotfile " .. mode .. " nvim.\n")
    os.exit(1)
  end
  local ok, err = pcall(function() require("editor.plugins").bootstrap(mode) end)
  if not ok then
    io.stderr:write("Neovim " .. mode .. " failed:\n" .. tostring(err)
      .. "\nAfter fixing the errors, retry: dotfile " .. mode .. " nvim\n")
    os.exit(1)
  end
end

if not health.doctor() then os.exit(1) end
if mode ~= "doctor" then print("Neovim " .. mode .. " complete.") end
