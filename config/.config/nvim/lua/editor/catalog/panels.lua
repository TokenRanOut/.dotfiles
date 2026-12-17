local M = {}
local api = vim.api
local text = require("editor.i18n").text

-- CodeDiff exposes review operations as buffer mappings. Their descriptions identify the
-- actual action even when its key is changed. Unlabelled callbacks also need the tool's filetype.
local groups = {
  {
    id = "codediff", plugin = "codediff.nvim", en = "CodeDiff", zh = "CodeDiff",
    need = { "Select the corresponding CodeDiff pane.", "请先选择相应的 CodeDiff 差异窗格或变更树。" },
    rows = {
      { "stage_file", "Stage/unstage file", "暂存或撤暂存文件", "Toggle stage/unstage" },
      { "stage_hunk", "Stage hunk under cursor", "暂存光标处的变更块", "Stage hunk under cursor" },
      { "unstage_hunk", "Unstage hunk under cursor", "撤暂存光标处的变更块", "Unstage hunk under cursor" },
      { "discard_hunk", "Discard working-tree hunk", "丢弃工作树变更块", "Discard hunk under cursor" },
      { "stage_all", "Stage all files", "暂存所有文件", "Stage all files" },
      { "unstage_all", "Unstage all files", "撤暂存所有文件", "Unstage all files" },
      { "restore", "Discard changes to the selected path", "丢弃所选路径的变更", "Restore/discard changes" },
      { "staged", "Switch between staged and unstaged changes", "切换已暂存与未暂存的变更", "Toggle staged/unstaged view for current file" },
      { "select", "Open selected entry or expand group", "打开所选条目或展开分组", "Select/toggle entry" },
      { "refresh", "Refresh change tree", "刷新变更树", "Refresh explorer" },
      { "history_refresh", "Refresh commit history", "刷新提交历史", "Refresh history" },
      { "tree", "Switch list/tree view", "切换列表与树形视图", "Toggle list/tree view" },
      { "next_file", "Next changed file", "下一个变更文件", "Next file" },
      { "prev_file", "Previous changed file", "上一个变更文件", "Previous file" },
      { "next_hunk", "Next diff hunk", "下一个差异变更块", "Next hunk" },
      { "prev_hunk", "Previous diff hunk", "上一个差异变更块", "Previous hunk" },
      { "quit", "Close diff tab", "关闭差异标签页", "Close codediff tab" },
      { "explorer", "Toggle change tree", "显示或隐藏变更树", "Toggle explorer visibility" },
      { "focus", "Focus change tree", "聚焦变更树", "Focus explorer panel" },
      { "help", "Show diff shortcuts", "查看差异快捷键", "Show keymap help" },
      { "get", "Get change from other buffer", "从另一缓冲区取回变更", "Get change from other buffer" },
      { "put", "Put change into other buffer", "将变更应用到另一缓冲区", "Put change to other buffer" },
      { "layout", "Switch inline/side-by-side diff", "切换行内与并排差异视图", "Toggle diff layout" },
      { "compact", "Fold or show unchanged lines", "折叠或显示未更改的行", "Toggle compact mode" },
      { "open_file", "Open file in previous tab", "在上一个标签页打开文件", "Open buffer in previous tab" },
    },
  },
  {
    id = "quicker", plugin = "quicker.nvim", ft = "qf", en = "Quickfix", zh = "Quickfix",
    need = { "Select the quickfix or location list window.", "请先选择 quickfix 或位置列表窗口。" },
    rows = {
      { "open", "Open selected result", "打开所选结果", nil, "<CR>" },
      { "vsplit", "Open result in a vertical split", "在右侧分屏打开结果", nil, "<Space>wv" },
      { "expand", "Expand result context by two lines on each side", "结果上下文前后各展开两行",
        "Expand result context by two lines on each side", nil, "结果上下文前后各展开两行" },
      { "collapse", "Collapse result context", "收起结果上下文", "Collapse result context", nil, "收起结果上下文" },
    },
  },
  {
    id = "trouble", plugin = "trouble.nvim", ft = "trouble", en = "Trouble", zh = "Trouble",
    need = { "Select a Trouble list window.", "请先选择 Trouble 问题或位置列表窗口。" },
    rows = {
      { "jump", "Open selected result", "打开所选结果", "jump", "<CR>" },
      { "vsplit", "Open result in a vertical split", "在右侧分屏打开结果", "jump vsplit", "<Space>wv" },
      { "jump_split", "Open result in a horizontal split", "在水平分屏打开结果", "jump split" },
      { "jump_close", "Open result and close list", "打开结果并关闭列表", "jump close" },
      { "jump_only", "Jump only on a result row", "仅在结果行上跳转", "jump only" },
      { "jump_split_close", "Open result in a split and close list", "在水平分屏打开结果并关闭列表", "jump split close" },
      { "jump_vsplit_close", "Open result in a vertical split and close list", "在右侧分屏打开结果并关闭列表", "jump vsplit close" },
      { "first", "First result", "第一个结果", "first" }, { "last", "Last result", "最后一个结果", "last" },
      { "next", "Next result", "下一个结果", "next" }, { "prev", "Previous result", "上一个结果", "prev" },
      { "close", "Close list", "关闭列表", "close" }, { "cancel", "Close preview and return to document", "关闭预览并返回文档", "cancel" },
      { "preview", "Preview selected result", "预览所选结果", "preview" },
      { "auto_preview", "Toggle automatic result preview", "切换结果的自动预览", "toggle preview" },
      { "refresh", "Refresh results", "刷新结果列表", "refresh" },
      { "toggle_refresh", "Toggle automatic refresh", "切换自动刷新", "toggle refresh" },
      { "inspect", "Inspect selected result", "查看所选结果的详细信息", "inspect" },
      { "delete", "Remove selected result from list", "从列表中移除所选结果", "delete" },
      { "help", "Show list shortcuts", "查看列表快捷键", "help" },
      { "filter_buffer", "Filter to current buffer", "按当前缓冲区筛选", "Toggle Current Buffer Filter" },
      { "filter_severity", "Filter by diagnostic severity", "按诊断严重程度筛选", "Toggle Severity Filter" },
      { "folds_open", "Expand all groups", "展开所有分组", "fold open all" },
      { "folds_close", "Collapse all groups", "收起所有分组", "fold close all" },
      { "fold_open", "Expand selected group", "展开所选分组", "Fold open" },
      { "fold_close", "Collapse selected group", "收起所选分组", "Fold close" },
      { "fold_toggle", "Toggle selected group", "展开或收起所选分组", "Fold toggle" },
      { "fold_open_recursive", "Expand group and descendants", "递归展开所选分组", "Fold open recursive" },
      { "fold_close_recursive", "Collapse group and descendants", "递归收起所选分组", "Fold close recursive" },
      { "fold_toggle_recursive", "Toggle group and descendants", "切换所选分组及子分组的折叠状态", "Fold toggle recursive" },
      { "fold_more", "Close one fold level", "加深一级折叠", "fold more" },
      { "fold_reduce", "Open one fold level", "减少一级折叠", "fold reduce" },
      { "fold_update", "Update fold at cursor", "更新光标处的折叠", "fold update" },
      { "fold_update_all", "Update all folds", "更新所有折叠", "fold update all" },
      { "fold_disable", "Disable result folding", "禁用结果折叠", "fold disable" },
      { "fold_enable", "Enable result folding", "启用结果折叠", "fold enable" },
      { "fold_toggle_enable", "Toggle result folding", "切换结果折叠功能", "fold toggle enable" },
    },
  },
  {
    id = "aerial", plugin = "aerial.nvim", ft = "aerial", en = "Outline", zh = "文件大纲",
    need = { "Select the document outline window.", "请先选择文件大纲窗口。" },
    rows = {
      { "jump", "Go to selected symbol", "转到所选符号", nil, "<CR>" },
      { "vsplit", "Open symbol in a vertical split", "在右侧分屏打开符号", nil, "<Space>wv" },
      { "preview", "Scroll document to selected symbol", "将文档滚动到所选符号", "Scroll to the symbol (stay in aerial buffer)" },
      { "expand", "Expand symbol under cursor", "展开光标处的符号", "Expand the symbol under the cursor" },
      { "collapse", "Collapse symbol under cursor", "收起光标处的符号", "Collapse the symbol under the cursor" },
      { "expand_all", "Expand all symbols", "展开所有符号", "Expand all nodes in the tree" },
      { "collapse_all", "Collapse all symbols", "收起所有符号", "Collapse all nodes in the tree" },
    },
  },
  {
    id = "overseer", plugin = "overseer.nvim", ft = "OverseerList", en = "Task list", zh = "任务列表",
    need = { "Select a task in the task list.", "请先在任务列表中选择任务。" },
    rows = {
      { "output", "Open selected task output", "打开所选任务的输出", "Open task output" },
      { "float", "Open task output in a floating window", "在浮窗中查看任务输出", "Open task output in float" },
      { "quickfix", "Send task output to quickfix", "将任务输出发送到 quickfix", "Open task output in the quickfix" },
      { "preview", "Preview task output", "预览任务输出", "Toggle task output in a preview floating window" },
      { "edit", "Edit selected task", "编辑所选任务", "Edit task" },
      { "dispose", "Remove task from the list", "从列表移除所选任务", "Dispose task" },
    },
  },
  {
    id = "neotest.summary", plugin = "neotest", ft = "neotest-summary", en = "Test summary", zh = "测试摘要",
    need = { "Select a test in the test summary.", "请先在测试摘要中选择测试项。" },
    rows = {
      { "run", "Run selected test", "运行所选测试", "run (Neotest Summary)" },
      { "debug", "Debug selected test", "调试所选测试", "debug (Neotest Summary)" },
      { "stop", "Stop selected test", "停止所选测试", "stop (Neotest Summary)" },
      { "output", "Show selected test output", "查看所选测试的输出", "output (Neotest Summary)" },
      { "short", "Show short test output", "查看测试输出摘要", "short (Neotest Summary)" },
      { "jump", "Jump to selected test", "跳到所选测试的源码", "jumpto (Neotest Summary)" },
      { "mark", "Toggle test mark", "标记或取消标记测试", "mark (Neotest Summary)", aliases = "Neotest summary mark toggle" },
      { "marked", "Run marked tests in this suite", "运行当前测试套件中标记的用例", "run_marked (Neotest Summary)" },
      { "watch", "Watch selected test", "监视所选测试的变更", "watch (Neotest Summary)" },
      { "expand", "Expand or collapse selected test group", "展开或收起所选测试分组", "expand (Neotest Summary)" },
      { "attach", "Attach to selected test process", "连接到所选测试进程", "attach (Neotest Summary)" },
    },
  },
  {
    id = "dap-view", plugin = "nvim-dap-view", ft = "dap-view", en = "Debugger", zh = "调试器",
    need = { "Select the corresponding debugger view.", "请先选择相应的调试视图。" },
    rows = {
      { "edit_watch", "Edit watch expression", "编辑监视表达式", "edit expression" },
      { "remove_watch", "Remove watch expression", "移除监视表达式", "delete expression" },
      { "add_watch", "Append watch expression", "在列表末尾添加监视表达式", "append expression" },
      { "insert_watch", "Insert watch expression", "在当前位置插入监视表达式", "insert expression" },
      { "copy_value", "Copy watched value", "复制监视值", "copy value" },
      { "set_value", "Set variable value", "修改变量值", "set value" },
      { "frame", "Jump to stack frame", "跳到栈帧", "jump to frame" },
      { "breakpoint", "Jump to breakpoint", "跳到断点", "jump to breakpoint" },
      { "remove_breakpoint", "Remove breakpoint", "删除断点", "delete breakpoint" },
    },
  },
  {
    id = "mason", plugin = "mason.nvim", ft = "mason", en = "Mason", zh = "Mason",
    need = { "Select a package in the Mason window.", "请先在 Mason 窗口选择工具包。" },
    rows = {
      { "install", "Install selected package", "安装所选工具包", nil, "i" },
      { "update", "Update or reinstall selected package", "更新或重装所选工具包", nil, "u" },
      { "version", "Check selected package version", "检查所选工具包的版本", nil, "c" },
      { "outdated", "Check for outdated packages", "检查可更新的工具包", nil, "C" },
      { "update_all", "Update installed packages", "更新已安装的工具包", nil, "U" },
      { "uninstall", "Uninstall selected package", "卸载所选工具包", nil, "X" },
    },
  },
}

local explorer = {
  id = "snacks.explorer", plugin = "snacks.nvim", en = "File explorer", zh = "文件树",
  need = { "Focus the file explorer and select an entry.", "请先在文件树中选择条目。" },
  rows = {
    { "explorer_add", "Create a file or directory", "新建文件或目录", "explorer_add", aliases = "new file folder mkdir 创建文件 新建文件夹" },
    { "explorer_rename", "Rename file or directory", "重命名文件或目录", "explorer_rename", aliases = "rename path 文件改名 文件夹改名" },
    { "explorer_copy", "Copy files", "复制文件", "explorer_copy" },
    { "explorer_move", "Move files", "移动文件", "explorer_move" },
    { "explorer_del", "Delete files", "删除文件", "explorer_del" },
    { "explorer_yank", "Copy file paths to register", "复制文件路径到寄存器", "explorer_yank" },
    { "explorer_paste", "Paste files from register", "从寄存器粘贴文件", "explorer_paste" },
    { "explorer_open", "Open with system application", "使用系统应用打开文件", "explorer_open" },
    { "explorer_update", "Refresh file tree", "刷新文件树", "explorer_update" },
    { "explorer_up", "Go to parent directory", "转到上级目录", "explorer_up" },
    { "explorer_focus", "Use selected directory as root", "使用所选目录作为根目录", "explorer_focus" },
    { "explorer_close", "Collapse directory", "收起目录", "explorer_close" },
    { "explorer_close_all", "Collapse all directories", "收起所有目录", "explorer_close_all" },
    { "toggle_hidden", "Show or hide hidden files", "显示或隐藏隐藏文件", "toggle_hidden" },
    { "toggle_ignored", "Show or hide ignored files", "显示或隐藏被忽略的文件", "toggle_ignored" },
    { "explorer_git_next", "Next Git change in file tree", "文件树中的下一个 Git 变更", "explorer_git_next" },
    { "explorer_git_prev", "Previous Git change in file tree", "文件树中的上一个 Git 变更", "explorer_git_prev" },
    { "explorer_diagnostic_next", "Next diagnostic in file tree", "文件树中的下一个诊断", "explorer_diagnostic_next" },
    { "explorer_diagnostic_prev", "Previous diagnostic in file tree", "文件树中的上一个诊断", "explorer_diagnostic_prev" },
    { "explorer_warn_next", "Next warning in file tree", "文件树中的下一个警告", "explorer_warn_next" },
    { "explorer_warn_prev", "Previous warning in file tree", "文件树中的上一个警告", "explorer_warn_prev" },
    { "explorer_error_next", "Next error in file tree", "文件树中的下一个错误", "explorer_error_next" },
    { "explorer_error_prev", "Previous error in file tree", "文件树中的上一个错误", "explorer_error_prev" },
  },
}
groups[#groups + 1] = explorer

local function picker_for(ctx)
  local pickers = package.loaded["snacks.picker"]
  if not pickers or not vim.startswith(vim.bo[ctx.buf].filetype, "snacks_picker_") then return end
  for _, picker in ipairs(pickers.get({ source = "explorer", tab = false })) do
    if picker.list.win.win == ctx.win or picker.input.win.win == ctx.win then return picker end
  end
end

local function in_group(group, ctx)
  if group.ft then return vim.bo[ctx.buf].filetype == group.ft end
  if group == explorer then return picker_for(ctx) ~= nil end
  -- The editor already marks the CodeDiff tab on the public CodeDiffOpen/Close events.
  return vim.t[api.nvim_win_get_tabpage(ctx.win)].vv_bufferline_ignore == true
end

local function key_name(key)
  return vim.fn.keytrans(vim.keycode(key))
end

local function matches(row, name, desc)
  if desc and desc ~= "" then
    desc = vim.trim(desc)
    return desc == row[4] or desc == row[6]
  end
  return row.key and name == row.key
end

local trouble_methods = {
  vsplit = "jump_vsplit", auto_preview = "toggle_preview", folds_open = "fold_open_all", folds_close = "fold_close_all",
  filter_buffer = false, filter_severity = false,
}
local function trouble_method(row)
  local method = trouble_methods[row[1]]
  if method == nil then return row[1] end
  return method
end

local by_description, by_key, by_id = {}, {}, {}
for _, group in ipairs(groups) do
  for _, row in ipairs(group.rows) do
    row.id = group.id .. "." .. row[1]
    row.en, row.zh = group.en .. ": " .. row[2], group.zh .. "：" .. row[3]
    row.keywords = group.plugin .. " " .. (row[4] or row[1]) .. (row.aliases and " " .. row.aliases or "")
    if group.id == "trouble" and trouble_method(row) then
      row.keywords = row.keywords .. " Trouble diagnostics " .. trouble_method(row)
    end
    row.key = row[5] and key_name(row[5])
    by_id[row.id] = row
    if group == explorer and row[1]:match("^explorer_") then by_id[row[1]] = row end
    for _, field in ipairs({ 4, 6 }) do
      local desc = row[field]
      if desc then
        by_description[desc] = by_description[desc] or {}
        table.insert(by_description[desc], { group, row })
      end
    end
    if row.key then
      by_key[row.key] = by_key[row.key] or {}
      table.insert(by_key[row.key], { group, row })
    end
  end
end

-- Generic picker actions can be shared by many sources; their description does not identify an explorer.
local picker_labels = {
  confirm = { "Open selected entry", "打开所选条目" }, cancel = { "Close picker", "关闭选择器" },
  qflist = { "Keep results in quickfix", "将结果保留到 quickfix" },
  edit_split = { "Open in a horizontal split", "在水平分屏打开" },
  edit_vsplit = { "Open in a vertical split", "在右侧分屏打开" }, tab = { "Open in new tab", "在新标签页打开" },
  focus_input = { "Focus search field", "切换到搜索框" }, toggle_focus = { "Switch between search and results", "切换搜索框与结果列表" },
  list_down = { "Next result", "下一个结果" }, list_up = { "Previous result", "上一个结果" },
  list_top = { "First result", "第一个结果" }, list_bottom = { "Last result", "最后一个结果" },
  list_scroll_up = { "Scroll results up", "向上滚动结果" }, list_scroll_down = { "Scroll results down", "向下滚动结果" },
  list_scroll_top = { "Move result to top", "将结果移到顶部" }, list_scroll_bottom = { "Move result to bottom", "将结果移到底部" },
  list_scroll_center = { "Center selected result", "将所选结果居中" },
  preview_scroll_up = { "Scroll preview up", "向上滚动预览" }, preview_scroll_down = { "Scroll preview down", "向下滚动预览" },
  toggle_help_list = { "Show list shortcuts", "查看列表快捷键" }, toggle_help_input = { "Show input shortcuts", "查看输入框快捷键" },
  toggle_follow = { "Toggle following symbolic links", "切换跟随符号链接" },
  toggle_maximize = { "Toggle maximized picker", "切换选择器最大化" },
  cycle_win = { "Cycle picker windows", "轮换选择器窗口" }, inspect = { "Inspect selected entry", "查看所选条目详情" },
  print_path = { "Show selected path", "显示所选路径" },
  layout_left = { "Move picker left", "将选择器移到左侧" }, layout_right = { "Move picker right", "将选择器移到右侧" },
  layout_top = { "Move picker to top", "将选择器移到顶部" }, layout_bottom = { "Move picker to bottom", "将选择器移到底部" },
  select_and_next = { "Toggle selection and move to next entry", "切换选中状态并移到下一项" },
  select_and_prev = { "Toggle selection and move to previous entry", "切换选中状态并移到上一项" },
  select_all = { "Toggle selection of all entries", "切换所有条目的选中状态" },
  toggle_preview = { "Show or hide result preview", "显示或隐藏结果预览" },
  toggle_hidden = { "Toggle hidden files", "切换隐藏文件的显示" }, toggle_ignored = { "Toggle ignored files", "切换被忽略文件的显示" },
  terminal = { "Open terminal in selected directory", "在所选目录打开终端" },
  tcd = { "Use directory for current tab", "设为当前标签页的工作目录" },
}

function M.labels(name, desc, ctx)
  if desc then desc = vim.trim(desc) end
  local entry = by_id[name] or by_id[desc]
  if entry then return entry.en, entry.zh, entry.keywords end
  local candidates = by_description[desc or name] or (not desc or desc == "") and by_key[name]
  local picker_label = picker_labels[desc]
  if not candidates and not picker_label then return end
  ctx = ctx or { buf = api.nvim_get_current_buf(), win = api.nvim_get_current_win() }
  for _, pair in ipairs(candidates or {}) do
    local group, row = unpack(pair)
    if in_group(group, ctx) then return row.en, row.zh, row.keywords end
  end
  if picker_label and vim.startswith(vim.bo[ctx.buf].filetype, "snacks_picker_") then
    return picker_label[1], picker_label[2], "Snacks " .. desc
  end
end

local aerial_methods = {
  expand = "tree_open", collapse = "tree_close", expand_all = "tree_open_all", collapse_all = "tree_close_all",
}
local function public_action(group, row, ctx)
  local id = row[1]
  if group.id == "aerial" then
    local aerial = package.loaded.aerial
    if not aerial then return end
    if aerial_methods[id] then return aerial[aerial_methods[id]] end
    if id == "preview" then return function() aerial.select({ jump = false }) end end
    if id == "jump" or id == "vsplit" then
      return function()
        require("editor.reading.panels").aerial_jump(id == "vsplit")
      end
    end
  elseif group.id == "trouble" and trouble_method(row) then
    local trouble, view = package.loaded.trouble, vim.w[ctx.win].trouble
    if trouble and view then
      return function() trouble[trouble_method(row)]({ mode = view.mode }) end
    end
  end
end

local function mapped(row, maps)
  for _, map in ipairs(maps) do
    if matches(row, row.key and vim.fn.keytrans(map.lhsraw), map.desc) then return map end
  end
end

local function local_mapping(group, row, ctx)
  if (ctx.keymode or "n") ~= "n" or not in_group(group, ctx) then return end
  return mapped(row, api.nvim_buf_get_keymap(ctx.buf, "n"))
end

local function when_local(group, row, ctx)
  if not in_group(group, ctx) then return false, text(unpack(group.need)) end
  if group == explorer then
    if picker_for(ctx):current({ resolve = false }) then return true end
    return false, text("Select an entry in the file explorer.", "请在文件树中选择条目。")
  end
  if local_mapping(group, row, ctx) then return true end
  if public_action(group, row, ctx) then
    if group.id == "aerial" and package.loaded.aerial.num_symbols(ctx.buf) == 0 then
      return false, text("This outline contains no symbols.", "当前文件大纲没有符号。")
    end
    return true
  end
  return false, text("This action is not available at this position in the tool window.",
    "此工具窗口在当前位置没有提供该操作。")
end

function M.collect(items, ctx, plugins, page_only)
  local maps = api.nvim_buf_get_keymap(ctx.buf, "n")
  for _, group in ipairs(groups) do
    if plugins[group.plugin] then
      local active = in_group(group, ctx)
      for _, row in ipairs(group.rows) do
        -- The registry discovers these exact mappings, with their real keys and callbacks.
        -- Only supply an extra when there is no such mapping in the originating buffer.
        if (active or not page_only) and not (active and mapped(row, maps)) then
          items[#items + 1] = {
            id = row.id, en = row.en, zh = row.zh, keywords = row.keywords, page = active,
            when = function(c) return when_local(group, row, c) end,
            run = function(c)
              if group == explorer then
                local picker = picker_for(c)
                if picker then picker:action(row[1]) end
              else
                local map = local_mapping(group, row, c)
                if map then return require("editor.actions.context").replay(map.lhsraw, c) end
                local action = public_action(group, row, c)
                if action then action() end
              end
            end,
          }
        end
      end
    end
  end
end

return M
