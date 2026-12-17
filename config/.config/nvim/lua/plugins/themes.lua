local function theme(name, colorscheme, background)
  return {
    name = name,
    colorscheme = colorscheme,
    before = string.format("vim.o.background = %q", background or "dark"),
  }
end

local themes = {
  "default",
  "habamax",
  "lunaperche",
  "retrobox",
  "sorbet",
  "wildcharm",
  "zaibatsu",
  theme("TokyoNight Night", "tokyonight-night"),
  theme("TokyoNight Storm", "tokyonight-storm"),
  theme("TokyoNight Moon", "tokyonight-moon"),
  theme("TokyoNight Day", "tokyonight-day", "light"),
  theme("Catppuccin Latte", "catppuccin-latte", "light"),
  theme("Catppuccin Frappe", "catppuccin-frappe"),
  theme("Catppuccin Macchiato", "catppuccin-macchiato"),
  theme("Catppuccin Mocha", "catppuccin-mocha"),
  theme("Gruvbox Dark", "gruvbox"),
  theme("Gruvbox Light", "gruvbox", "light"),
  theme("Kanagawa Wave", "kanagawa-wave"),
  theme("Kanagawa Dragon", "kanagawa-dragon"),
  theme("Kanagawa Lotus", "kanagawa-lotus", "light"),
  theme("Rose Pine Main", "rose-pine-main"),
  theme("Rose Pine Moon", "rose-pine-moon"),
  theme("Rose Pine Dawn", "rose-pine-dawn", "light"),
  theme("VS Code Dark", "vscode"),
  theme("VS Code Light", "vscode", "light"),
  theme("IDEA Darcula", "darcula-dark"),
  theme("IDEA Darcula Solid", "darcula-solid"),
  theme("IDEA Islands Dark", "islands_dark"),
  {
    name = "VS Code Dark 2026",
    colorscheme = "dark-2026",
    before = [[require("code-2026").setup({ background = "dark" })]],
  },
  {
    name = "VS Code Light 2026",
    colorscheme = "light-2026",
    before = [[require("code-2026").setup({ background = "light" })]],
  },
}

for _, style in ipairs({ "dark", "darker", "cool", "deep", "warm", "warmer", "light" }) do
  local entry = theme("OneDark " .. style, "onedark", style == "light" and "light" or "dark")
  entry.before = entry.before .. string.format("\nrequire('onedark').setup({ style = %q })", style)
  themes[#themes + 1] = entry
end

return {
  {
    "zaldih/themery.nvim",
    lazy = false,
    dependencies = {
      "folke/tokyonight.nvim",
      { "catppuccin/nvim", name = "catppuccin" },
      "ellisonleao/gruvbox.nvim",
      "rebelot/kanagawa.nvim",
      "navarasu/onedark.nvim",
      { "rose-pine/neovim", name = "rose-pine" },
      "Mofiqul/vscode.nvim",
      {
        "xiantang/darcula-dark.nvim",
        dependencies = { "nvim-treesitter/nvim-treesitter" },
      },
      "hrbtk/islands-dark.nvim",
      { "code-2026-theme/nvim", name = "code-2026" },
    },
    opts = {
      themes = themes,
      livePreview = true,
    },
    keys = {
      { "<leader>ut", "<cmd>Themery<cr>", desc = "Switch theme" },
    },
  },
}
