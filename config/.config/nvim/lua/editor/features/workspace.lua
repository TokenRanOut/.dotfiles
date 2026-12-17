local M = {}
local api = vim.api
local text = require("editor.i18n").text
local ui = require("editor.integrations.workspace_ui")
local projects = require("editor.integrations.workspace_projects")

M.plugins = {
  {
    "beixiyo/vv-bufferline.nvim",
    tag = "v0.3.2",
    lazy = false,
    dependencies = { "beixiyo/vv-utils.nvim", "nvim-tree/nvim-web-devicons" },
    opts = ui.bufferline_options,
  },
  { "nvim-lualine/lualine.nvim", lazy = false, config = ui.setup_statusline },
  { "folke/which-key.nvim", event = "VeryLazy", opts = ui.which_key_options },
  {
    "rmagatti/auto-session",
    lazy = false,
    dependencies = { "folke/snacks.nvim" },
    opts = projects.options,
  },
  {
    "TheNoeTrevino/haunt.nvim",
    lazy = false,
    dependencies = { "folke/snacks.nvim" },
    opts = { picker = "snacks", per_branch_bookmarks = false, sign = "◆", annotation_prefix = "  · " },
  },
}

local function document(ctx)
  if vim.bo[ctx.buf].buftype == "" and api.nvim_win_get_config(ctx.win).relative == "" and not vim.wo[ctx.win].winfixbuf
    and vim.fn.isdirectory(api.nvim_buf_get_name(ctx.buf)) == 0 then return true end
  return false, text("Select an editor window.", "请先选择文档窗口。")
end

local function save(as)
  local buf = api.nvim_get_current_buf()
  local old_name = api.nvim_buf_get_name(buf)
  local function write(path)
    if not api.nvim_buf_is_valid(buf) or api.nvim_buf_get_name(buf) ~= old_name then return end
    local ok, err = pcall(api.nvim_buf_call, buf, function()
      if path then
        vim.cmd.saveas({ args = { vim.fs.abspath(path) }, magic = { file = false, bar = false } })
      else
        vim.cmd.write()
      end
    end)
    if not ok then vim.notify(tostring(err), vim.log.levels.ERROR); return end
    vim.bo[buf].buflisted = true
  end

  if old_name ~= "" and not as then return write() end
  vim.ui.input({
    prompt = text("Save as", "文件另存为"), completion = "file",
    default = old_name ~= "" and old_name or (require("editor").root():gsub("/$", "") .. "/"),
  }, function(path)
    if path and path ~= "" then write(path) end
  end)
end

local function bookmark()
  local buf = api.nvim_get_current_buf()
  local name = api.nvim_buf_get_name(buf)
  if name == "" then
    vim.notify(text("Save the file before adding a bookmark.", "请先保存文件，再添加书签。"), vim.log.levels.INFO)
    return
  end
  local haunt = require("haunt.api")
  local win, line = api.nvim_get_current_win(), api.nvim_win_get_cursor(0)[1]
  local note
  for _, mark in ipairs(haunt.get_bookmarks()) do
    if mark.file == name and mark.line == line then note = mark.note; break end
  end
  vim.ui.input({ prompt = text("Bookmark name", "书签名称"), default = note }, function(input)
    if not input or vim.trim(input) == "" or not api.nvim_win_is_valid(win) then return end
    if api.nvim_win_get_buf(win) ~= buf or api.nvim_win_get_cursor(win)[1] ~= line then return end
    api.nvim_win_call(win, function() haunt.annotate(input) end)
  end)
end

function M.setup()
  projects.setup()
  local map = require("editor.bindings").map
  local workspace = require("editor.workspace")
  map("<leader>wB", "Previous document in this window", "本窗上一个文档", function()
    require("vv-bufferline").cycle(-vim.v.count1)
  end, { id = "workspace.document.previous" })
  map("<leader>wb", "Next document in this window", "本窗下一个文档", function()
    require("vv-bufferline").cycle(vim.v.count1)
  end, { id = "workspace.document.next" })
  map("<leader>wc", "Close document in this window", "关闭本窗文档", function()
    require("vv-bufferline").close_current()
  end, { id = "workspace.document.close", when = document })
  map("<leader>wv", "Split this document to the right", "在右侧分屏显示当前文档", function()
    vim.cmd("rightbelow vsplit")
  end, { id = "workspace.document.split_right", when = document })
  map("<leader>wn", "New document", "新建文档", function()
    api.nvim_set_current_buf(api.nvim_create_buf(true, false))
  end, { id = "workspace.document.new", when = document })
  map("<leader>ws", "Save document", "保存文档", function() save(false) end,
    { id = "workspace.document.save", when = document })
  map("<leader>wa", "Save document as", "文档另存为", function() save(true) end,
    { id = "workspace.document.save_as", when = document })

  map("<leader>pp", "Recent project sessions", "最近项目会话", workspace.recent, { id = "workspace.recent" })
  map("<leader>pd", "Discover projects", "发现项目", projects.discover, { id = "workspace.discover" })
  map("<leader>po", "Open project directory", "按目录打开项目", projects.open_directory, { id = "workspace.open" })
  map("<leader>ps", "Save project session", "保存项目会话", workspace.save, { id = "workspace.save" })
  require("editor.actions").register({
    id = "workspace.status", en = "Project and analysis status", zh = "项目与分析状态",
    command = "EditorProjectStatus", run = function(ctx)
      local project = workspace.current(ctx.buf)
      ui.project_status(project, require("editor.analysis").status(project))
    end,
  })
  require("editor.actions").register({
    id = "workspace.refresh", en = "Refresh project discovery", zh = "刷新项目发现",
    command = "EditorProjectRefresh", run = function(ctx) workspace.refresh(ctx.buf) end,
  })
  map("<leader>ma", "Name or edit a line bookmark", "添加或编辑行书签", bookmark,
    { id = "workspace.bookmark.edit", when = document })
  map("<leader>mm", "Find project bookmarks", "查找项目书签", function()
    require("haunt.picker").show(ui.picker_options("Project bookmarks", "项目书签"))
  end, { id = "workspace.bookmark.search" })
  map("<leader>md", "Delete bookmark on this line", "删除当前行的书签", function()
    require("haunt.api").delete()
  end, { id = "workspace.bookmark.delete", when = document })

  api.nvim_create_autocmd("User", {
    group = api.nvim_create_augroup("EditorWorkspaceDiff", { clear = true }),
    pattern = { "CodeDiffOpen", "CodeDiffClose" }, callback = function(ev)
      local tab = ev.data.tabpage
      if api.nvim_tabpage_is_valid(tab) then
        local reviewing = ev.match == "CodeDiffOpen" or nil
        vim.t[tab].vv_bufferline_ignore = reviewing
        vim.t[tab].editor_workspace_review = reviewing
      end
    end,
  })
end

return M
