local M = {}
local review = require("editor.integrations.git_review")
local text = require("editor.i18n").text

M.plugins = {
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    cmd = "Gitsigns",
    config = function() require("editor.git.markers").setup() end,
  },
  {
    "esmuellert/codediff.nvim",
    tag = "v4.0.8",
    cmd = "CodeDiff",
    opts = review.options,
  },
}

local function git_buffer(ctx)
  if vim.bo[ctx.buf].buftype == "" and vim.b[ctx.buf].gitsigns_status_dict then return true end
  return false, text("Open a Git file or select a hunk in the diff pane.", "请打开 Git 文件，或在差异窗格中选择一个变更块。")
end

local function hunk_key(id, lhs, en, zh, action, mode)
  require("editor.actions").register({
    id = "git." .. id, keys = lhs, en = en, zh = zh, run = function(ctx) action(require("gitsigns"), ctx) end,
    when = git_buffer, mode = mode, category = "git",
  })
end

function M.setup()
  local function review_action(id, key, en, zh, run)
    require("editor.actions").register({ id = "git." .. id, keys = key, en = en, zh = zh, run = run, category = "git" })
  end
  review_action("changes", "<leader>gg", "Git: repository changes", "Git：仓库变更", review.changes)
  review_action("file", "<leader>gd", "Git: review file changes", "Git：审阅当前文件变更", review.file)
  review_action("staged", "<leader>gD", "Git: review staged changes", "Git：审阅暂存区", review.staged)
  review_action("file_history", "<leader>gl", "Git: file history", "Git：当前文件提交历史", review.file_history)
  review_action("history", "<leader>gL", "Git: repository history", "Git：仓库提交历史", review.history)
  hunk_key("previous_hunk", "<leader>gN", "Git: previous hunk", "Git：上一个变更块", function(gs)
    gs.nav_hunk("prev", { target = "all" })
  end)
  hunk_key("next_hunk", "<leader>gn", "Git: next hunk", "Git：下一个变更块", function(gs)
    gs.nav_hunk("next", { target = "all" })
  end)
  hunk_key("preview_hunk", "<leader>gp", "Git: preview buffer hunk inline", "Git：在正文中预览缓冲区变更块", function(gs)
    gs.preview_hunk_inline()
  end)
  hunk_key("stage_hunk", "<leader>gs", "Git: stage/unstage buffer hunk", "Git：暂存或撤暂存缓冲区变更块", function(gs)
    gs.stage_hunk()
  end)
  hunk_key("stage_selection", "<leader>gs", "Git: stage/unstage selected lines", "Git：暂存或撤暂存选中行", function(gs, ctx)
    gs.stage_hunk(ctx.range)
  end, "x")
  hunk_key("stage_buffer", "<leader>gS", "Git: stage entire buffer", "Git：暂存整个缓冲区", function(gs)
    gs.stage_buffer()
  end)
  hunk_key("blame_line", "<leader>gb", "Git: blame current line", "Git：查看当前行归属", function(gs)
    gs.blame_line()
  end)
  review.setup()
end

return M
