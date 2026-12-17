-- Run with -u NONE -i NONE; no language server or theme persistence is needed.
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:append(root .. "/config/.config/nvim")
vim.opt.termguicolors = true
local spec = dofile(root .. "/config/.config/nvim/lua/plugins/themes.lua")[1]
local plugin_root = vim.env.HOME .. "/.local/share/nvim/lazy/"
for _, dependency in ipairs(spec.dependencies) do
  local repository = type(dependency) == "table" and dependency[1] or dependency
  local name = type(dependency) == "table" and dependency.name or nil
  vim.opt.rtp:append(plugin_root .. (name or repository:match("/([^/]+)$")))
end
vim.opt.rtp:append(plugin_root .. "nvim-treesitter")

local function apply(theme)
  if type(theme) == "string" then
    vim.cmd.colorscheme(theme)
  else
    if theme.before then assert(loadstring(theme.before))() end
    vim.cmd.colorscheme(theme.colorscheme)
  end
end

local function highlight(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

local function main()
  local native
  for _, theme in ipairs(spec.opts.themes) do
    if type(theme) == "table" and theme.name == "VS Code Dark 2026" then
      apply(theme)
      native = highlight("LspReferenceRead").bg
    end
  end
  require("config.lsp")
  local count = 0
  for _, theme in ipairs(spec.opts.themes) do
    apply(theme)
    local selection = highlight("Visual")
    assert(selection.bg or selection.reverse or selection.ctermbg, "Theme selection is not visible")
    for _, group in ipairs({ "LspReferenceText", "LspReferenceRead", "LspReferenceWrite" }) do
      local reference = highlight(group)
      assert(reference.bg == selection.bg and reference.reverse == selection.reverse)
      assert(reference.fg == nil, "Reference highlighting must preserve syntax foreground")
      assert((reference.underline or false) == (group == "LspReferenceWrite"))
    end
    if type(theme) == "table" and theme.name == "VS Code Dark 2026" then
      local current = highlight("LspReferenceRead").bg
      assert(current ~= native, "VS Code Dark 2026 reference background did not change")
      print(string.format("PASS: VS Code Dark 2026 reference background #%06x -> #%06x", native, current))
    end
    count = count + 1
  end
  assert(vim.fn.maparg("[R", "n") == "" and vim.fn.maparg("]R", "n") == "")
  assert(#vim.lsp.get_clients() == 0)
  print("PASS: Reference highlights follow " .. count .. " themes; write underline and syntax colors preserved")
end

local ok, err = xpcall(main, debug.traceback)
if not ok then print(err); vim.cmd("cquit 1") end
vim.cmd("qa!")
