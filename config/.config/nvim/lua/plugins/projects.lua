return {
  {
    "DrKJeff16/project.nvim",
    version = "v6.5.0-1",
    lazy = false,
    dependencies = { "ibhagwan/fzf-lua" },
    opts = {
      manual_mode = true,
      fzf_lua = { enabled = true },
    },
    config = function(_, opts)
      require("project").setup(opts)
      vim.api.nvim_create_autocmd("VimEnter", {
        group = vim.api.nvim_create_augroup("WorkspaceProjects", { clear = true }),
        callback = function() require("config.workspace").record_project() end,
      })
    end,
    keys = {
      { "<leader>pp", function() require("config.workspace").projects() end, desc = "Recent projects" },
      { "<leader>pa", function() require("config.workspace").open("Project add") end, desc = "Add project" },
      { "<leader>pr", function() require("config.workspace").open("Project root") end, desc = "Use current file's project" },
    },
  },
  {
    "rmagatti/auto-session",
    lazy = false,
    opts = {
      cwd_change_handling = true,
      suppressed_dirs = { vim.fn.expand("~"), "/" },
      pre_save_cmds = { function() require("config.workspace").close_git_diff() end },
      post_restore_cmds = { function() require("config.workspace").record_project() end },
      no_restore_cmds = { function(is_startup) require("config.workspace").start_empty(is_startup) end },
    },
    init = function()
      vim.opt.sessionoptions:remove("options")
      vim.opt.sessionoptions:append("localoptions")
    end,
  },
}
