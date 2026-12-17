local state = require("config.ui-state")

return {
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = function()
      return {
        current_line_blame = state.get("git_blame"),
        preview_config = { border = "rounded", title = " Git ", title_pos = "left" },
      }
    end,
    keys = {
      { "[h", "<cmd>Gitsigns nav_hunk prev<cr>", desc = "Previous Git hunk" },
      { "]h", "<cmd>Gitsigns nav_hunk next<cr>", desc = "Next Git hunk" },
      { "<leader>gp", "<cmd>Gitsigns preview_hunk<cr>", desc = "Preview Git hunk" },
      { "<leader>gb", "<cmd>Gitsigns blame_line<cr>", desc = "Show line blame" },
      {
        "<leader>gd",
        function()
          vim.cmd("tab split")
          vim.t.git_diff = true
          vim.cmd("Gitsigns diffthis")
        end,
        desc = "Diff against Git index",
      },
      state.toggle("git_blame", {
        key = "<leader>ub",
        desc = "Toggle current line blame",
        default = true,
        apply = function(enabled) require("gitsigns").toggle_current_line_blame(enabled) end,
      }),
    },
  },
  {
    "j-hui/fidget.nvim",
    opts = {},
  },
  {
    "lukas-reineke/indent-blankline.nvim",
    main = "ibl",
    event = { "BufReadPost", "BufNewFile" },
    opts = function()
      return {
        enabled = state.get("indent_guides"),
        indent = { char = "│" },
        scope = { enabled = false },
        exclude = {
          filetypes = { "markdown", "markdown_inline", "text", "rst", "org", "norg", "asciidoc" },
          buftypes = { "help", "acwrite", "nowrite" },
        },
      }
    end,
    keys = {
      state.toggle("indent_guides", {
        key = "<leader>ui",
        desc = "Toggle indent guides",
        default = true,
        apply = function(enabled) require("ibl").update({ enabled = enabled }) end,
      }),
    },
  },
  {
    "nvim-treesitter/nvim-treesitter-context",
    event = { "BufReadPost", "BufNewFile" },
    opts = function()
      return {
        enable = state.get("code_context"),
        max_lines = 3,
        on_attach = function(buf)
          local excluded = {
            "", "help", "man", "markdown", "markdown_inline", "text", "rst", "org", "norg", "asciidoc", "gitcommit",
          }
          return vim.bo[buf].buftype == ""
            and not vim.tbl_contains(excluded, vim.bo[buf].filetype)
            and vim.api.nvim_win_get_config(0).relative == ""
        end,
      }
    end,
    keys = {
      state.toggle("code_context", {
        key = "<leader>uc",
        desc = "Toggle code context",
        default = true,
        apply = function(enabled)
          if enabled then
            require("treesitter-context").enable()
          else
            require("treesitter-context").disable()
          end
        end,
      }),
    },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      spec = {
        { "<leader>c", group = "Code actions" },
        { "<leader>d", group = "Debug" },
        { "<leader>f", group = "Search" },
        { "<leader>g", group = "Git" },
        { "<leader>j", group = "Java / Kotlin" },
        { "<leader>p", group = "Projects" },
        { "<leader>t", group = "Tests and hints" },
        { "<leader>u", group = "UI" },
      },
    },
  },
  {
    "tris203/precognition.nvim",
    event = "VeryLazy",
    opts = function()
      return {
        startVisible = state.get("motion_hints"),
        highlightColor = { link = "NonText" },
        targetedMotionHighlightColor = { link = "NonText" },
      }
    end,
    keys = {
      state.toggle("motion_hints", {
        key = "<leader>up",
        desc = "Toggle motion hints",
        default = true,
        apply = function(enabled)
          if enabled then
            require("precognition").show()
          else
            require("precognition").hide()
          end
        end,
      }),
    },
  },
}
