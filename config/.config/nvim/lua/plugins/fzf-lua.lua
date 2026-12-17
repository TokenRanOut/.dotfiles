local display = require("config.picker-display")

return {
  {
    "ibhagwan/fzf-lua",
    event = "VeryLazy",
    opts = function()
      local actions = require("fzf-lua.actions")
      local after_jump = require("config.navigation").after_jump
      local opts = {
        winopts = display.window_options(),
        fzf_opts = { ["--smart-case"] = false, ["--ignore-case"] = true },
        formatters = {
          source_path = {
            enrich = function(options)
              options.display_root = display.project_root()
              if options.document_context then
                local name, context, kind = display.describe(vim.api.nvim_buf_get_name(0), options.display_root)
                options.fzf_opts["--header"] = string.format("[%s] %s · %s", kind, name, context)
              end
              return options
            end,
            to = function(path, options)
              return require("config.picker-display").format_path(path, options)
            end,
            from = function(entry)
              return require("config.picker-display").restore_path(entry)
            end,
          },
        },
        grep = {
          rg_opts = "--column --line-number --no-heading --color=always --ignore-case --max-columns=4096 -e",
        },
        actions = {
          files = {
            true,
            ["enter"] = after_jump(actions.file_edit_or_qf),
            ["ctrl-s"] = after_jump(actions.file_split),
            ["ctrl-v"] = after_jump(actions.file_vsplit),
            ["ctrl-t"] = after_jump(actions.file_tabedit),
          },
        },
      }
      for _, provider in ipairs({
        "files", "buffers", "oldfiles", "grep", "lsp", "diagnostics",
        "quickfix", "loclist",
      }) do
        opts[provider] = vim.tbl_deep_extend("force", opts[provider] or {}, display.entry_options())
      end
      opts.git = {
        files = display.entry_options(),
        status = display.entry_options(),
      }
      opts.lsp.symbols = display.entry_options()
      opts.lsp.document_symbols = display.entry_options()
      opts.lsp.document_symbols.document_context = true
      opts.lsp.document_symbols.fzf_opts["--with-nth"] = "3..,1"
      opts.lsp.workspace_symbols = display.entry_options()
      opts.lsp.jump1 = true
      opts.lsp.jump1_action = after_jump(actions.file_edit)
      opts.lsp.code_actions = {
        formatter = false,
        fzf_opts = {
          ["--delimiter"] = false,
          ["--with-nth"] = false,
          ["--nth"] = false,
        },
      }
      opts.diagnostics.multiline = false
      return opts
    end,
    config = function(_, opts)
      local fzf = require("fzf-lua")
      fzf.setup(opts)
      fzf.register_ui_select()
    end,
    keys = {
      { "<leader>ff", function() require("config.workspace-search").open() end, desc = "Search workspace" },
      { "<leader>fb", function() require("fzf-lua").buffers() end, desc = "Find open buffers" },
      { "<leader>fo", function() require("fzf-lua").oldfiles() end, desc = "Find recent files" },
      { "<leader>fs", function() require("fzf-lua").lsp_document_symbols() end, desc = "Document symbols" },
      { "<leader>fr", function() require("fzf-lua").lsp_references() end, desc = "References" },
      { "<leader>fd", function() require("fzf-lua").diagnostics_document() end, desc = "Document diagnostics" },
      { "<leader>fD", function() require("fzf-lua").diagnostics_workspace() end, desc = "Workspace diagnostics" },
      { "<leader>fj", function() require("config.jump-history").open() end, desc = "Jump history" },
      { "<leader>fq", function() require("fzf-lua").quickfix() end, desc = "Quickfix locations" },
      { "<leader>fl", function() require("fzf-lua").loclist() end, desc = "Location list" },
      { "<leader>fv", function() require("fzf-lua").git_status({ cwd = display.project_root() }) end, desc = "Git status" },
      {
        "<leader>fh",
        function()
          local name, context, kind = display.describe(vim.api.nvim_buf_get_name(0), display.project_root())
          require("fzf-lua").git_bcommits({
            winopts = { title = string.format(" [%s] %s · %s ", kind, name, context) },
          })
        end,
        desc = "File Git history",
      },
    },
  },
}
