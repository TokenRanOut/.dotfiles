local api = vim.api
local labels = { "Origin", "Definition", "Implementation", "Type", "Reference", "Caller", "Callee", "DocumentSymbol",
  "ProjectSymbol", "Other" }

-- 只替代外部语言服务器，保留 Neovim 的真实 LSP 客户端和交互。
local function transport(capabilities, answer)
  return function(dispatch)
    local request, closed = 0, false
    return {
      request = function(method, params, reply, ack)
        request = request + 1
        local id = request
        vim.schedule(function()
          if ack then ack(id) end
          local result, err, defer
          if method == "initialize" then result = { capabilities = capabilities }
          else result, err, defer = answer(method, params) end
          local function respond() reply(err, result, id) end
          if defer then defer(respond) else respond() end
        end)
        return true, id
      end,
      notify = function(method)
        if method == "exit" then closed = true; dispatch.on_exit(0, 0) end
        return true
      end,
      is_closing = function() return closed end,
      terminate = function() closed = true end,
    }
  end
end

local function start_server(t, name, capabilities, answer, handlers)
  assert(vim.lsp.start({ name = name, cmd = transport(capabilities, answer), root_dir = t.root, handlers = handlers }))
  t.until_true("临时语言服务器已附加到源码", function() return #vim.lsp.get_clients({ bufnr = 0, name = name }) == 1 end)
end

local function attach(t)
  local path = t.root .. "/nav.txt"
  local lines = vim.tbl_map(function(name) return "  " .. name end, labels)
  lines[9] = ""
  assert(vim.fn.writefile(lines, path) == 0)
  local external = t.root .. "/project-symbol.txt"
  assert(vim.fn.writefile({ "  " .. labels[9] }, external) == 0)
  t.keys(":edit nav.txt<CR>")
  local uri = vim.uri_from_fname(path)
  local function item(line)
    local span = { start = { line = line - 1, character = 2 }, ["end"] = { line = line - 1, character = #labels[line] + 2 } }
    return { name = labels[line], kind = vim.lsp.protocol.SymbolKind.Function, uri = uri, range = span, selectionRange = span }
  end
  local function loc(line) return { uri = uri, range = item(line).range } end
  local function answer(method, params)
    if not params then return end
    if method == "textDocument/prepareTypeHierarchy" then
      local line = params.position.line + 1
      if line == 4 then return { item(1) } end
      return line <= 3 and { item(line) } or {}
    end
    if method == "typeHierarchy/supertypes" then
      if params.item.name == labels[1] then return { item(4), item(4) } end
      if params.item.name == labels[2] then return { item(4), item(8) } end
      return {}
    end
    if params.textDocument and params.textDocument.uri ~= uri
      or params.position and (params.position.line ~= 0 or params.position.character ~= 2) then return {} end

    if method == "textDocument/documentSymbol" then return { item(8), item(10) } end
    if method == "workspace/symbol" then
      return { { name = labels[9], kind = vim.lsp.protocol.SymbolKind.Function,
        location = { uri = vim.uri_from_fname(external), range = {
          start = { line = 0, character = 2 }, ["end"] = { line = 0, character = 2 + #labels[9] },
        } } } }
    end
    if method == "textDocument/prepareCallHierarchy" then return { item(1) } end
    if method == "callHierarchy/incomingCalls" then
      return { { from = item(6), fromRanges = { item(6).range } }, { from = item(10), fromRanges = { item(10).range } } }
    end
    if method == "callHierarchy/outgoingCalls" then
      return { { to = item(7), fromRanges = { item(1).range } }, { to = item(10), fromRanges = { item(1).range } } }
    end
    if method == "textDocument/references" then return { loc(5), loc(10) } end
    if method == "textDocument/definition" then return { loc(2) } end
    if method == "textDocument/implementation" then return { loc(3) } end
    if method == "textDocument/typeDefinition" then return { loc(4) } end
    if method == "textDocument/hover" then return { contents = { kind = "plaintext", value = "Fixture documentation" } } end
  end
  start_server(t, "fixture-navigation", {
    documentSymbolProvider = true, workspaceSymbolProvider = true, referencesProvider = true, callHierarchyProvider = true,
    definitionProvider = true, implementationProvider = true, typeDefinitionProvider = true, hoverProvider = true,
    typeHierarchyProvider = true,
  }, answer)
end

local function navigation(t)
  for _, key in ipairs({ "gD", "gI", "gy", "<Space>r", "<Space>cs" }) do
    t.equal(vim.fn.maparg(key, "n"), "", key .. " 没有阅读配置的覆盖或旧别名")
  end
  t.keys(":new<CR>")
  api.nvim_buf_set_lines(0, 0, -1, false, { "int token;", "", "return token;" })
  api.nvim_win_set_cursor(0, { 3, 7 })
  vim.cmd.normal({ args = { "gd" }, bang = true })
  local native = api.nvim_win_get_cursor(0)
  t.equal(native, { 1, 4 }, "原生 gd 找到局部声明")
  api.nvim_win_set_cursor(0, { 3, 7 })
  t.keys("gd")
  t.until_true("未附着 LSP 时 gd 回退到原生声明查找", function()
    return vim.deep_equal(api.nvim_win_get_cursor(0), native)
  end)
  t.keys("g[")
  t.until_true("不支持继承查询时提示且不移动光标", function()
    return vim.deep_equal(api.nvim_win_get_cursor(0), native)
      and vim.fn.execute("messages"):find("No language server supports super declarations for this file.", 1, true)
  end)
  assert(not t.window("snacks_picker_list"), "无 LSP 时不应打开选择器")
  t.keys(":close!<CR>")
  attach(t)
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local function at(line) return api.nvim_get_current_win() == win and api.nvim_get_current_buf() == buf
    and vim.deep_equal(api.nvim_win_get_cursor(0), { line, 2 }) end
  vim.fn.setqflist({}, " ", { title = "Previous query", items = { { bufnr = buf, lnum = 1, col = 1, text = "Kept" } } })
  local function results() return vim.fn.getqflist({ id = 0, items = 0, title = 0, winid = 0 }) end
  local kept = results()
  local symbols = t.open_picker("gO")
  t.until_true("gO 列出当前文件的符号", function() return t.find_row(symbols, labels[8]) end)
  t.keys("<Esc>")
  t.closed()

  t.keys("gg3|g[")
  t.until_true("唯一上级类型直接跳转，重复结果不弹选择框", function()
    assert(not t.window("snacks_picker_list"), "重复上级类型没有去重")
    return at(4)
  end)
  t.keys("2G3|")
  local parents = t.open_picker("g[")
  t.until_true("多条上级类型显示可选的父类和接口", function()
    return t.find_row(parents, labels[4]) and t.find_row(parents, labels[8])
  end)
  t.keys("<Esc>")
  t.closed()
  assert(at(2), "取消上级类型选择没有回到原处")
  parents = t.open_picker("g[")
  t.select_match(parents, labels[8], labels[8])
  t.keys("<CR>")
  t.closed()
  t.until_true("按回车跳到选中的上级类型", function() return at(8) end)
  t.keys("3G3|g[")
  t.until_true("没有上级类型时提示而不跳转", function()
    return at(3) and vim.fn.execute("messages"):find("No super declaration found.", 1, true)
  end)
  if t.width == 80 then
    vim.rpcnotify(1, "editor_test_hit_enter",
      { "No type name at the cursor", "is unavailable.", "Press ENTER" })
  end
  t.keys("4G3|g[")
  t.until_true("标准后端返回外围类型时不误跳", function()
    return at(4) and vim.fn.execute("messages"):find("super method lookup is unavailable.", 1, true)
  end)
  t.equal(results(), kept, "查找上级类型不自动打开或覆盖 quickfix")

  for _, target in ipairs({ { "s", 9 }, { "i", 6 }, { "o", 7 } }) do
    local key, line = unpack(target)
    t.keys("gg3|")
    local list = t.open_picker("<Space>" .. key)
    t.select_match(list, labels[line], labels[line])
    t.equal(results(), kept, "Space " .. key .. " 查询不打开或覆盖结果列表")
    t.keys("<CR>")
    t.closed()
    if key == "s" then
      t.until_true("按回车跳到另一个文件的工作区符号", function()
        return api.nvim_get_current_win() == win and t.path() == t.root .. "/project-symbol.txt"
          and vim.deep_equal(api.nvim_win_get_cursor(0), { 1, 2 })
      end)
      t.keys(":edit nav.txt<CR>")
    else
      t.until_true("回车跳到 " .. labels[line] .. " 的准确行列", function() return at(line) end)
    end
    t.equal(results(), kept, "选择位置后保留先前的 quickfix")
  end

  for _, target in ipairs({ { "gd", 2 }, { "gri", 3 }, { "grt", 4 } }) do
    local key, line = unpack(target)
    t.keys("gg3|" .. key)
    t.until_true(key .. " 直接跳转到唯一的 " .. labels[line], function()
      assert(not t.window("snacks_picker_list"), key .. " 对唯一目标仍要求手动选择")
      return at(line)
    end)
    t.equal(results(), kept, key .. " 不另开结果")
  end

  t.keys("gg3|")
  local list = t.open_picker("<Space>cp")
  t.until_true("Space cp 能预览定义位置", function() return t.find_row(list, labels[2]) end)
  t.keys("<Esc>")
  t.closed()
  assert(at(1), "取消定义预览没有回到源码位置")
  t.keys("K")
  t.until_true("K 显示当前符号的文档", function() return t.find_row(nil, "Fixture documentation") end)
  t.keys("l")
  t.until_true("移动光标关闭原生悬浮文档", function() return not t.find_row(nil, "Fixture documentation") end)
  t.keys("gg3|")
  t.equal(results(), kept, "文档与预览不改变结果列表")

  list = t.open_picker("grr")
  t.until_true("两条引用均已可见", function() return t.find_row(list, labels[5]) and t.find_row(list, labels[10]) end)
  t.keys("<C-q>")
  t.closed()
  t.until_true("Ctrl-q 打开 quickfix 并导出两条引用", function()
    local qf = results()
    if qf.winid == 0 or qf.id == kept.id then return end
    local locations = {}
    for _, hit in ipairs(qf.items) do
      locations[#locations + 1] = { t.path(hit.bufnr), hit.lnum, hit.col }
    end
    table.sort(locations, function(a, b) return a[2] < b[2] end)
    return vim.deep_equal(locations, { { t.root .. "/nav.txt", 5, 3 }, { t.root .. "/nav.txt", 10, 3 } })
  end)
end

local function super_methods(t)
  local lines = {
    "class Child implements Parent {",
    "  public void run(int n) {}",
    "  public void run(String s) {}",
    "}",
    "interface Parent {",
    "  void run(String s);",
    "  void run(int n);",
    "}",
  }
  local path = t.root .. "/hierarchy.txt"
  assert(vim.fn.writefile(lines, path) == 0)
  t.keys(":edit hierarchy.txt<CR>")
  local buf = api.nvim_get_current_buf()
  local function location(line, col)
    return { uri = vim.uri_from_fname(path), range = {
      start = { line = line - 1, character = col }, ["end"] = { line = line - 1, character = col + 3 },
    } }
  end
  local function target(pos)
    t.equal(pos.character, 14, "后端收到方法名位置，不以名字猜测重载")
    return pos.line == 1 and location(7, 7) or location(6, 7)
  end
  local function jumped(line)
    return vim.deep_equal(api.nvim_win_get_cursor(0), { line, 7 }) and vim.fn.getqflist({ winid = 0 }).winid == 0
  end
  start_server(t, "intellij-server", {}, function(method, params)
    if method ~= "intellij/superDeclarations" then return end
    t.equal(params.enclosing, false, "只查询声明名")
    return { { targets = { { location = target(params.positions[1]), implements = true } } } }
  end)
  t.keys("2G15|g[")
  t.until_true("IntelliJ 精确跳到 int 重载的接口方法名", function() return jumped(7) end)
  vim.lsp.buf_detach_client(buf, vim.lsp.get_clients({ bufnr = buf, name = "intellij-server" })[1].id)
  start_server(t, "jdtls", {}, function(method, params)
    if method ~= "java/findLinks" then return end
    t.equal(params.type, "superImplementation", "JDT LS 使用上级实现协议")
    return { target(params.position.position) }
  end)
  t.keys("3G15|g[")
  t.until_true("JDT LS 精确跳到 String 重载的接口方法名", function() return jumped(6) end)
end

local function extract_method(t)
  local path = t.root .. "/extract.cpp"
  local original = { "void assemble() {", "  before();", "  prepare();", "  finish();  // keep", "  after();", "}" }
  assert(vim.fn.writefile(original, path) == 0)
  local disk = vim.fn.readfile(path, "b")
  t.keys(":EditorLanguage zh<CR>:rightbelow vsplit extract.cpp<CR>")
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local extract, unrelated = "Extract to function", "Swap if branches"
  local request
  start_server(t, "fixture-refactor", { codeActionProvider = true }, function(method, params)
    if method ~= "textDocument/codeAction" then return end
    request = params
    local only = params.context.only
    -- 两个动作均由服务器标记为 refactor；更窄的 refactor.extract 请求不会返回它们。
    if only and #only > 0 and not vim.list_contains(only, "refactor") then return {} end
    local function action(title, replacement)
      return { title = title, kind = "refactor", edit = { changes = {
        [params.textDocument.uri] = { { range = params.range, newText = replacement } },
      } } }
    end
    return { action(unrelated, "swapped();"), action(extract, "extracted();") }
  end)

  t.keys("3G^vj0f;")
  t.equal(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = "v" }),
    { "prepare();", "  finish();" }, "选中两行源码，保留选区外的缩进和行尾注释")
  local palette = t.open_picker("<Space><Space>")
  t.select_match(palette, "提取方法", "提取")
  t.keys("<CR>")
  t.until_true("从可视模式的命令面板发出代码操作请求", function() return request end)
  t.equal({ request.textDocument.uri, request.range }, { vim.uri_from_fname(path),
    { start = { line = 2, character = 2 }, ["end"] = { line = 3, character = #"  finish();" } } },
    "服务器收到原源码及选区的准确起止行列")

  local list = t.picker("")
  local row = t.until_true("未筛选的动作列表包含 Extract to function", function() return t.find_row(list, extract) end)
  assert(not t.find_row(list, unrelated), "无关的通用 refactor 出现在提取候选中")
  t.until_true("提取动作是唯一候选", function() return t.rows(api.nvim_get_current_win())[1]:match("%f[%d]1/1%f[%D]") end)
  t.equal(api.nvim_buf_get_lines(buf, 0, -1, false), original, "确认前源码保持原样")
  t.select_row(list, row)
  t.keys("<CR>")
  t.closed()
  t.until_true("确认后提取动作已修改源缓冲区", function() return vim.bo[buf].modified end)
  t.equal({ api.nvim_get_current_win(), api.nvim_get_current_buf() }, { win, buf }, "返回原源码分屏")
  t.equal(api.nvim_buf_get_lines(buf, 0, -1, false),
    { original[1], original[2], "  extracted();  // keep", original[5], original[6] }, "只有两行原选区被替换")
  t.equal(vim.fn.readfile(path, "b"), disk, "源文件未写入磁盘")
end

local function workspace_symbols(t)
  local workspace = require("editor.analysis")
  local project = require("editor.project.context")
  local calls, ids, queries = {}, {}, {}
  local left, right = t.root .. "/service", t.root .. "/service-copy"
  local function repo(root, markers)
    assert(vim.fn.mkdir(root .. "/docs", "p") == 1)
    assert(vim.system({ "git", "init", "-q", root }):wait().code == 0)
    for _, marker in ipairs(markers) do assert(vim.fn.writefile({}, root .. "/" .. marker) == 0) end
    assert(vim.fn.writefile({ "# Entry" }, root .. "/docs/README.md") == 0)
  end
  repo(left, { "go.work" })
  repo(right, { "go.mod" })
  local module = left .. "/components/engine"
  assert(vim.fn.mkdir(module, "p") == 1)
  local symbol = "SharedSymbol"
  local dependency = symbol .. "Dependency"
  local dependency_path = right .. "/dependency.txt"
  assert(vim.fn.writefile({ dependency }, dependency_path) == 0)
  for _, root in ipairs({ left, right }) do
    assert(vim.fn.writefile({ symbol }, root .. "/target.txt") == 0)
  end
  for _, marker in ipairs({ "Cargo.toml", "go.mod" }) do
    assert(vim.fn.writefile({}, module .. "/" .. marker) == 0)
  end
  assert(vim.fn.writefile({ "ignored/" }, left .. "/.gitignore") == 0)
  assert(vim.fn.mkdir(left .. "/ignored") == 1)
  assert(vim.fn.writefile({}, left .. "/ignored/pom.xml") == 0)
  vim.cmd.enew()
  local function start(kind, root, marker)
    local repo_root = vim.fs.root(root, ".git")
    if repo_root ~= left and repo_root ~= right then return end
    calls[repo_root] = calls[repo_root] or {}
    table.insert(calls[repo_root], { kind, root, vim.fs.basename(marker) })
    local key = vim.fs.basename(repo_root) .. "-" .. kind
    local path = repo_root .. "/target.txt"
    ids[key] = assert(vim.lsp.start({
      name = key, root_dir = root,
      cmd = transport({ workspaceSymbolProvider = true }, function(method, params)
        if method ~= "workspace/symbol" then return end
        queries[key] = params.query
        local matches = {}
        for _, entry in ipairs({ { dependency, dependency_path }, { symbol, path } }) do
          local name, file = unpack(entry)
          if name:find(params.query, 1, true) then
            matches[#matches + 1] = { name = name, kind = vim.lsp.protocol.SymbolKind.Function, location = {
              uri = vim.uri_from_fname(file), range = {
                start = { line = 0, character = 0 }, ["end"] = { line = 0, character = #name },
              },
            } }
          end
        end
        return matches
      end),
    }, { attach = false }))
    return ids[key]
  end
  require("editor.project.discovery").setup(function(snapshot)
    for _, entry in ipairs(snapshot.roots) do start(entry.kind, entry.root, entry.path) end
  end)
  local function enter(dir) vim.cmd.cd(vim.fn.fnameescape(dir)) end
  local function clients()
    return vim.tbl_map(function(client) return client.id end, workspace.clients(0, "workspace/symbol"))
  end
  enter(left .. "/docs")
  t.until_true("空窗口从子目录识别 Go 和 Rust 工作区", function() return #clients() == 2 end)
  t.equal(api.nvim_buf_get_name(0), "", "预热保留空窗口")
  t.equal(project.worktree(0), left, "空窗口按当前目录定位 Git 根目录")
  t.equal(#calls[left], 2, "同类标记只启动一次")
  local by_kind = {}
  for _, call in ipairs(calls[left]) do by_kind[call[1]] = { call[2], call[3] } end
  t.equal(by_kind.rust_analyzer, { module, "Cargo.toml" }, "嵌套 Rust 包使用自己的根目录")
  assert(by_kind.gopls and by_kind.gopls[1] == left
    and vim.list_contains({ "go.mod", "go.work" }, by_kind.gopls[2]), "Go 模块复用上级工作区")
  local left_ids = clients()
  table.sort(left_ids)
  enter(right)
  t.until_true("切换到相似名称的独立仓库后只暴露该仓库的服务", function()
    local active = clients()
    return calls[right] and #active == 1 and active[1] == ids["service-copy-" .. calls[right][1][1]]
  end)
  vim.cmd.edit(vim.fn.fnameescape(left .. "/docs/README.md"))
  t.until_true("README 按文件所在项目查询，与当前目录隔离", function()
    return vim.deep_equal(vim.fn.sort(clients(), "n"), left_ids)
  end)
  t.equal(workspace.clients(0, "textDocument/definition"), {}, "按请求能力筛选")
  t.equal(#vim.lsp.get_clients({ bufnr = 0 }), 0, "README 保持无附加客户端")
  t.equal(project.worktree(0), left, "README 按文件路径定位 Git 根目录")

  local list = t.open_picker("<Space>s")
  t.keys(symbol)
  local function project_only()
    return queries["service-gopls"] == symbol and queries["service-rust_analyzer"] == symbol
      and t.find_row(list, symbol) and not t.find_row(list, dependency)
      and t.rows(api.nvim_get_current_win())[1]:match("%f[%d]1/1%f[%D]")
  end
  t.until_true("默认范围只显示一个去重后的工作树符号", project_only)
  t.keys("<C-g>")
  list = t.picker(symbol)
  t.until_true("Ctrl-g 保留查询词，项目符号排在带标注的依赖符号之前", function()
    local project_row, dependency_row = t.find_row(list, symbol .. " "), t.find_row(list, dependency)
    if not (project_row and dependency_row and project_row < dependency_row) then return end
    local rows, top = t.rows(list)
    return rows[dependency_row - top + 1]:find("[Dependency]", 1, true)
      and not rows[project_row - top + 1]:find("[Dependency]", 1, true)
      and t.rows(api.nvim_get_current_win())[1]:match("%f[%d]2/2%f[%D]")
  end)
  t.keys("<C-g>")
  list = t.picker(symbol)
  t.until_true("再次 Ctrl-g 保留查询词并切回工作树", project_only)
  t.keys("Dependency")
  t.until_true("仅匹配外部依赖时，空结果提示可按 Ctrl-g 扩大范围", function()
    local hint = table.concat(t.rows(list), " "):lower()
    return queries["service-gopls"] == dependency and queries["service-rust_analyzer"] == dependency
      and not t.find_row(list, dependency) and hint:find("ctrl-g", 1, true) and hint:find("dependencies", 1, true)
  end)
  t.keys(string.rep("<BS>", #"Dependency"))
  t.until_true("恢复项目查询后可以选择工作树符号", project_only)
  t.keys("<CR>")
  t.closed()
  t.equal(t.path(), left .. "/target.txt", "回车进入所选项目符号")
  t.equal(queries["service-copy-" .. calls[right][1][1]], nil, "另一个仓库没有收到请求")
  t.equal({ #calls[left], #calls[right] }, { 2, 1 }, "目录和缓冲区切换复用已启动的服务")
end

local function native_skip(t)
  local backends = require("editor.language.backends")
  local catalog = require("editor.language.catalog")
  local repo = t.root .. "/deno"
  assert(vim.system({ "git", "init", "-q", repo }):wait().code == 0)
  local ts = catalog.get("ts_ls")
  ts.binary = function() return "/usr/bin/true" end
  local marker = repo .. "/package.json"
  assert(vim.fn.writefile({ "{}" }, marker) == 0)
  assert(vim.fn.writefile({ "{}" }, repo .. "/deno.jsonc") == 0)
  local buf = vim.fn.bufadd(repo .. "/main.ts")
  vim.fn.bufload(buf)
  vim.bo[buf].filetype = "typescript"
  backends.attach(buf)
  t.equal(backends.preparing(buf, false), false, "ts_ls 跳过 Deno 文档后立即结束准备")
  backends.sync({ worktree = repo, roots = { { kind = "ts_ls", root = repo, path = marker } } })
  t.equal(backends.preparing(buf, true), false, "ts_ls 跳过 Deno 预热后立即结束准备")
  t.equal(require("editor.language.status").get("ts_ls", repo), nil, "主动跳过保留空故障状态")
  local nested = repo .. "/node"
  vim.fn.mkdir(nested, "p")
  assert(vim.fn.writefile({}, nested .. "/yarn.lock") == 0)
  local node = vim.fn.bufadd(nested .. "/index.ts")
  t.equal(require("editor.language.adapter").root("ts_ls", node), nested, "更近的 Node 锁文件优先")
  t.equal(require("editor.language.adapter").skipped("ts_ls", node), false, "嵌套 Node 项目继续启动")
  local rust = catalog.get("rust_analyzer")
  rust.binary = ts.binary
  rust.probe = function(_, _, ready) ready(true) end
  t.equal(vim.fn.executable("cargo"), 0, "隔离环境缺少 Cargo")
  local manifest = repo .. "/Cargo.toml"
  assert(vim.fn.writefile({}, manifest) == 0)
  backends.sync({ worktree = repo, roots = { { kind = "rust_analyzer", root = repo, path = manifest } } })
  t.equal(backends.preparing(buf, true), false, "缺少 Cargo 时 rust_analyzer 跳过根解析")
end

local function startup_roots(t)
  local status = require("editor.language.status")
  local backends = require("editor.language.backends")
  local servers = require("editor.language.adapter")
  local repo = t.root .. "/multi-build"
  assert(vim.system({ "git", "init", "-q", repo }):wait().code == 0)
  local left, right = repo .. "/a", repo .. "/b"
  for _, root in ipairs({ left, right }) do
    vim.fn.mkdir(root, "p")
    assert(vim.fn.writefile({}, root .. "/pyproject.toml") == 0)
  end
  assert(require("editor.language.preferences").set("python", repo, "worktree", "pyright"))
  local original, binary, failed, ids = servers.start_backend, servers.binary, true, {}
  servers.start_backend = function(name, buf, root)
    if root == left and failed then error("Build A startup failed", 0) end
    ids[root] = assert(vim.lsp.start({
      name = name, root_dir = root, cmd = transport({}, function() end),
      on_init = function(client) status.started(client) end,
    }, { attach = false, bufnr = buf }))
    return ids[root]
  end
  local ok, err = xpcall(function()
    backends.warm("python", left, left .. "/pyproject.toml")
    t.equal(status.get("pyright", left), "Build A startup failed", "启动失败保存到实际构建根")
    backends.warm("python", right, right .. "/pyproject.toml")
    t.until_true("构建 B 初始化完成", function()
      return ids[right] and vim.lsp.get_client_by_id(ids[right]).initialized
    end)
    t.equal(status.get("pyright", repo), "Build A startup failed", "构建 B 成功后菜单继续展示 A 的故障")
    status.startup_error("pyright", "Repository build failed", repo)
    status.switch_error("pyright", "Switch failed", repo)
    status.clear_switch("pyright", repo)
    t.equal(status.get("pyright", repo), "Repository build failed; Build A startup failed",
      "切换操作恢复保留仓库根及子构建根的启动故障")
    status.started(vim.lsp.get_client_by_id(ids[right]))
    t.equal(status.get("pyright", repo), "Repository build failed; Build A startup failed",
      "子构建根再次初始化仅清理自身状态")
    failed = false
    backends.warm("python", left, left .. "/pyproject.toml")
    t.until_true("构建 A 恢复后清除自身故障", function()
      return ids[left] and vim.lsp.get_client_by_id(ids[left]).initialized and status.get("pyright", left) == nil
    end)
    t.equal(status.get("pyright", repo), "Repository build failed", "A 恢复保留仓库根的独立故障")
    status.switch_error("pyright", "Switch failed", repo)
    status.startup_error("pyright", "New build failure", left)
    servers.binary = function(name) return name == "pyright" and "fixture" or binary(name) end
    local switched
    backends.switch("python", "pyright", "worktree", repo, function(success, reason)
      assert(success, reason)
      switched = true
    end)
    t.until_true("各构建根完成后端切换", function() return switched end)
    t.equal(status.get("pyright", repo), "Repository build failed; New build failure",
      "成功切换清除操作错误并保留复用客户端的启动故障")
    status.clear_startup("pyright", left)
    status.started({ name = "pyright", root_dir = repo })
    t.equal(status.get("pyright", repo), nil, "各构建根分别恢复后菜单状态清除")
  end, debug.traceback)
  servers.start_backend = original
  servers.binary = binary
  assert(ok, err)
end

local function workspace_symbol_resolve(t)
  local path = t.root .. "/resolved.txt"
  assert(vim.fn.writefile({ "header", "  ResolvedSymbol" }, path) == 0)
  t.keys(":edit resolve-query.txt<CR>")
  local resolved, requests = {}, {}
  start_server(t, "fixture-resolve", { workspaceSymbolProvider = { resolveProvider = true } }, function(method, params)
    if method == "workspace/symbol" then
      requests[params.query] = true
      if params.query == "" or params.query == "u" then return {} end
      return { { name = "ResolvedSymbol", kind = vim.lsp.protocol.SymbolKind.Function,
        data = params.query, location = { uri = vim.uri_from_fname(path) } } }
    end
    if method == "workspaceSymbol/resolve" then
      resolved[params.data] = true
      if params.data == "e" then return nil, { code = -32603, message = "Resolve failed" } end
      if params.data == "em" then return params end
      params.location.range = { start = { line = 1, character = 2 }, ["end"] = { line = 1, character = 16 } }
      return params
    end
  end)
  start_server(t, "fixture-unresolved", { workspaceSymbolProvider = true }, function(method, params)
    if method ~= "workspace/symbol" or params.query ~= "u" then return {} end
    return { { name = "UnresolvedSymbol", kind = vim.lsp.protocol.SymbolKind.Function,
      location = { uri = vim.uri_from_fname(path) } } }
  end)
  local list = t.open_picker("<Space>s")
  t.keys("e")
  t.until_true("位置解析失败显示真实原因", function()
    return resolved.e and t.find_row(list, "Resolve failed")
  end)
  t.keys("m")
  t.until_true("解析响应缺少位置时显示明确原因", function()
    return resolved.em and t.find_row(list, "Symbol location unavailable")
  end)
  t.keys("<BS><BS>u")
  t.until_true("服务缺少解析能力时保留失败提示", function()
    return requests.u and t.find_row(list, "Symbol location unavailable")
  end)
  t.keys("<BS>ok")
  t.until_true("延迟位置解析成功后提供可跳转候选", function()
    return resolved.ok and t.find_row(list, "ResolvedSymbol")
  end)
  t.keys("<CR>")
  t.closed()
  t.equal({ t.path(), api.nvim_win_get_cursor(0) }, { path, { 2, 2 } }, "解析后的符号定位准确行列")
end

local function workspace_symbol_searching(t)
  local path = t.root .. "/search-target.txt"
  local dependency = t.root .. "/vendor/search-target.txt"
  vim.fn.mkdir(t.root .. "/vendor", "p")
  assert(vim.fn.writefile({ "target" }, path) == 0)
  assert(vim.fn.writefile({ "dependency" }, dependency) == 0)
  t.keys(":edit search-target.txt<CR>")
  local waiting, seen = {}, {}
  local function symbols(query, slow)
    if query == "" or query == "Zero" then return {} end
    if query == "Error" then return nil, { code = -32603, message = "Search fixture offline" } end
    return { { name = query .. (slow and "Slow" or "Fast"), kind = vim.lsp.protocol.SymbolKind.Function,
      location = { uri = vim.uri_from_fname(slow and dependency or path), range = {
        start = { line = 0, character = 0 }, ["end"] = { line = 0, character = 6 },
      } } } }
  end
  for _, slow in ipairs({ false, true }) do
    start_server(t, slow and "fixture-slow" or "fixture-fast", { workspaceSymbolProvider = true }, function(method, params)
      if method ~= "workspace/symbol" then return end
      local result, err = symbols(params.query, slow)
      if slow and params.query ~= "" then
        return result, err, function(reply)
          waiting[#waiting + 1] = { query = params.query, reply = reply }
        end
      end
      seen[params.query] = true
      return result, err
    end)
  end
  local list = t.open_picker("<Space>s")
  local function title_contains(fragment)
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      local title = api.nvim_win_get_config(win).title or ""
      if type(title) == "table" then title = table.concat(vim.tbl_map(function(chunk) return chunk[1] end, title)) end
      if title:find(fragment, 1, true) then return true end
    end
    return false
  end
  local function marks()
    return api.nvim_buf_get_extmarks(api.nvim_win_get_buf(list),
      api.nvim_get_namespaces()["editor.reading.empty"], 0, -1, { details = true })
  end
  local function pending(query, count)
    t.until_true(query .. " 的快速候选与查询标题同时可见", function()
      return #waiting == count and seen[query] and title_contains("Searching")
        and t.find_row(list, query .. "Fast")
    end)
    t.remains("延迟服务期间候选保持完整", 100, function()
      t.equal(marks(), {}, "候选列表清除空态覆盖")
      assert(t.find_row(list, query .. "Fast"), "快速候选保持可见")
      assert(not t.find_row(list, "Searching"), "查询进度仅显示在标题")
      assert(title_contains("Searching"), "延迟请求期间保留查询标题")
    end)
  end
  t.keys("A")
  pending("A", 1)
  t.keys("B")
  pending("AB", 2)
  t.keys("C")
  pending("ABC", 3)
  t.keys("<C-g>")
  pending("ABC", 4)
  assert(title_contains("Project + dependencies"), "Ctrl-g 切换到包含依赖的范围")
  for i = 1, 3 do waiting[i].reply() end
  t.remains("旧查询回包保留当前查询状态", 100, function()
    assert(title_contains("Searching"), "当前查询保持进行中")
    assert(t.find_row(list, "ABCFast"), "当前查询候选保持可见")
    assert(not t.find_row(list, "ASlow") and not t.find_row(list, "ABSlow"), "列表仅包含当前查询候选")
    t.equal(marks(), {}, "旧查询回包后列表保持清晰")
  end)
  waiting[4].reply()
  t.until_true("当前查询完成后清除查询标题并显示依赖候选", function()
    return t.find_row(list, "ABCFast") and t.find_row(list, "ABCSlow") and not title_contains("Searching")
  end)
  t.equal(marks(), {}, "最终候选列表清除空态覆盖")
  local previous = "ABC"
  for _, target in ipairs({ { "Zero", "No matches" }, { "Error", "Search fixture offline" } }) do
    local count = #waiting + 1
    t.keys(("<BS>"):rep(#previous) .. target[1])
    t.until_true("新查询等待延迟服务", function() return #waiting == count and title_contains("Searching") end)
    t.equal(marks(), {}, "等待期间空列表保持空白")
    assert(not t.find_row(list, "Searching"), "空列表的查询进度也仅显示在标题")
    waiting[count].reply()
    t.until_true("查询完成显示 " .. target[2], function()
      return t.find_row(list, target[2]) and not title_contains("Searching")
    end)
    t.equal(#marks(), 1, "完成后显示单个空态提示")
    previous = target[1]
  end
  t.keys("<Esc>")
  t.closed()
end

local function workspace_symbol_errors(t)
  local symbol, message = "QueryTarget", "Index offline"
  local path = t.root .. "/symbol-target.txt"
  assert(vim.fn.writefile({ "header", symbol }, path) == 0)
  t.keys(":edit query.txt<CR>")
  vim.cmd("noautocmd setlocal filetype=java")
  local source = api.nvim_get_current_buf()
  assert(require("editor.language.preferences").set("java", t.root, "worktree", "intellij-server"))
  local caps = { workspaceSymbolProvider = true }
  local seen = {}
  local status = require("editor.language.status")
  local notices, notify = {}, vim.notify
  vim.notify = function(msg, ...)
    if msg:match("^intellij%-server:") or msg:match("^fixture%-symbols:") then
      notices[msg] = (notices[msg] or 0) + 1
    else
      return notify(msg, ...)
    end
  end
  start_server(t, "intellij-server", caps, function(method, params)
    if method ~= "workspace/symbol" then return end
    seen.idea = params.query
    if params.query == "Q" or params.query == symbol then return nil, { code = -32603, message = message } end
    if params.query == "Que" then
      return nil, { code = -32802, message = "Request refused: no active JetBrains license. Run 'intellij-server license login' to activate." }
    end
    return {}
  end, require("intellij-server.licensing").handlers())
  start_server(t, "fixture-symbols", caps, function(method, params)
    if method ~= "workspace/symbol" then return end
    seen.peer = params.query
    if params.query == "Q" then return nil, { code = -32603, message = message } end
    if params.query ~= symbol then return {} end
    return { { name = symbol, kind = vim.lsp.protocol.SymbolKind.Function, location = {
      uri = vim.uri_from_fname(path), range = {
        start = { line = 1, character = 0 }, ["end"] = { line = 1, character = #symbol },
      },
    } } }
  end)

  local idea = vim.lsp.get_clients({ name = "intellij-server" })[1]
  local license = "No active JetBrains license"
  local function push(state)
    idea.handlers["jetbrains/licensing/state"](nil, state, { client_id = idea.id })
  end
  push({ featuresDeclined = true })
  push({ featuresDeclined = true })
  t.equal(status.get(idea.name, t.root), license, "授权通知记录项目状态")
  t.equal(status.get(idea.name, t.root .. "/other"), nil, "授权状态按项目隔离")
  push({ activeLicense = { status = "Valid", source = "trial" } })
  t.equal(status.get(idea.name, t.root), nil, "授权恢复清除状态")
  for _, order in ipairs({ { "startup", "authorization", "query" }, { "query", "startup", "authorization" },
    { "authorization", "query", "startup" } }) do
    local raise = {
      startup = function() status.startup_error(idea, "Startup failed") end,
      authorization = function() push({ featuresDeclined = true }) end,
      query = function() status.query_error(idea, message) end,
    }
    for _, source in ipairs(order) do raise[source]() end
    t.equal(status.get(idea.name, t.root), "Startup failed; " .. license .. "; " .. message,
      "菜单汇总交错到达的三种状态")
    status.clear_query(idea)
    t.equal(status.get(idea.name, t.root), "Startup failed; " .. license, "查询成功只清查询状态")
    status.query_error(idea, message)
    push({ activeLicense = { status = "Valid", source = "trial" } })
    t.equal(status.get(idea.name, t.root), "Startup failed; " .. message, "授权恢复保留启动与查询状态")
    push({ featuresDeclined = true })
    status.started(idea)
    t.equal(status.get(idea.name, t.root), "Startup failed; " .. license .. "; " .. message,
      "再次观察同一客户端保留启动故障")
    status.clear_startup(idea)
    t.equal(status.get(idea.name, t.root), license .. "; " .. message, "启动恢复保留授权与查询状态")
    push({ activeLicense = { status = "Valid", source = "trial" } })
    status.clear_query(idea)
  end
  local repo = t.root .. "/git-project"
  assert(vim.system({ "git", "init", "-q", repo }):wait().code == 0)
  local build = repo .. "/build-root"
  vim.fn.mkdir(build, "p")
  status.report("fixture-symbols", message, build)
  t.equal(status.get("fixture-symbols", repo), message, "Git 根汇总子构建根的启动失败")
  status.clear("fixture-symbols", build)
  t.equal(status.get("fixture-symbols", repo), nil, "子构建根恢复后菜单状态清除")
  local peer = vim.lsp.get_clients({ name = "fixture-symbols" })[1]
  vim.lsp.handlers["window/showMessage"](nil, { type = 1, message = message }, { client_id = peer.id })
  t.equal(status.get(peer.name, t.root), message, "跨工作区重复通知仍更新各自状态")

  local list = t.open_picker("<Space>s")
  local function title_contains(fragment)
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      local title = api.nvim_win_get_config(win).title or ""
      if type(title) == "table" then title = table.concat(vim.tbl_map(function(chunk) return chunk[1] end, title)) end
      if title:find(fragment, 1, true) then return true end
    end
    return false
  end
  local function expect_hint(query, suffix, hint)
    t.keys(suffix)
    local ok, reason = pcall(t.until_true, query .. " 在列表中显示 " .. hint, function()
      local rows = t.rows(list)
      return seen.idea == query and seen.peer == query and rows[1]:find(hint, 1, true)
    end)
    if not ok then
      error(reason .. "\n" .. vim.inspect({
        seen = seen, first_row = t.rows(list)[1],
        selection = require("editor.language.backends").selection(source),
        clients = vim.tbl_map(function(client)
          return { name = client.name, root = client.config.root_dir, attached = client.attached_buffers }
        end, vim.lsp.get_clients({ _uninitialized = true })),
      }))
    end
  end
  expect_hint("Q", "Q", message)
  t.equal(status.get(idea.name, t.root), message, "记录查询失败")
  assert(not title_contains(message), "空列表的原因仅出现在结果区")
  push({ featuresDeclined = true })
  expect_hint("Qu", "u", "No matches")
  t.equal(status.get(idea.name, t.root), license, "成功空查询保留授权状态")
  push({ activeLicense = { status = "Valid", source = "trial" } })
  t.equal(status.get(idea.name, t.root), nil, "授权有效事件清除授权状态")
  expect_hint("Que", "e", license)
  assert(not t.find_row(list, "IntellijServerLicense") and not title_contains(license), "授权原因仅占一行")
  t.equal(status.get(idea.name, t.root), license, "查询拒绝与授权通知使用同一简短原因")

  t.keys("ryTarget")
  t.until_true("部分成功时保留候选", function()
    return seen.idea == symbol and seen.peer == symbol and t.find_row(list, symbol)
      and (title_contains("Partial failure: " .. message) or title_contains("Partial failure (F2)"))
      and not t.find_row(list, message)
  end)
  local compact = title_contains("Partial failure (F2)")
  if compact then
    local detail = "intellij-server: " .. message
    local before = notices[detail] or 0
    t.keys("<F2>")
    t.until_true("按需查看查询失败的服务与原因", function() return notices[detail] == before + 1 end)
  end
  t.keys("<CR>")
  t.closed()
  t.equal({ t.path(), api.nvim_win_get_cursor(0) }, { path, { 2, 0 } }, "部分成功的候选可跳转到目标行")
  vim.notify = notify
  t.equal(notices, {
    ["intellij-server: " .. message] = compact and 1 or nil,
    ["intellij-server: " .. license] = 1,
    ["intellij-server: Startup failed"] = 1,
    ["fixture-symbols: " .. message] = 1,
  }, "同一后端的每种错误仅提示一次")
end

local function intellij_setup(t)
  local backends = require("editor.language.backends")
  local provider = require("editor.language.providers.intellij")
  for _, lang in ipairs({ "java", "kotlin" }) do
    if not backends.selected(lang, t.root) then
      backends.warm(lang, t.root, t.root .. "/build.gradle.kts")
      t.equal(backends.selected(lang, t.root), nil, "缺少可选服务时跳过预热")
    end
    assert(not package.loaded["intellij-server"], "探测候选服务时提前加载了 IntelliJ 插件")
  end
  local server = require("intellij-server")
  local function registrations()
    local result = {}
    for _, event in ipairs(api.nvim_get_autocmds({ group = "IntellijServer", event = "FileType" })) do
      result[event.pattern] = event.id
    end
    return result
  end
  local events = registrations()
  assert(events.java and events.kotlin, "缺少 Java 或 Kotlin 的 FileType 事件")
  t.equal(server.config.autostart, false, "选择器负责启动服务")
  t.equal(#server.config.filetypes, 0, "插件跳过跨语言批量附加")
  server.start = function() return 42 end
  t.equal(provider.start(nil, provider.options(), api.nvim_get_current_buf()), 42, "使用已配置的服务")
  t.equal(registrations(), events, "相同服务路径复用已有配置")
end

return {
  { id = "intellij-setup", label = "IntelliJ 候选探测、插件初始化和复用", run = intellij_setup },
  { id = "lsp-native-skip", label = "Deno 跳过原生服务准备及嵌套 Node 根解析", run = native_skip },
  { id = "workspace-symbol-searching", label = "多服务查询进度、快速输入与范围切换", run = workspace_symbol_searching },
  { id = "lsp-startup-roots", label = "多构建根启动故障与恢复隔离", run = startup_roots },
  { id = "workspace-symbol-resolve", label = "工作区符号延迟位置解析与失败提示", run = workspace_symbol_resolve },
  { id = "workspace-symbol-errors", label = "工作区符号查询的失败、恢复与部分成功", run = workspace_symbol_errors },
  { id = "workspace-symbols", label = "无源码窗口的项目预热、隔离与符号查询", run = workspace_symbols },
  { id = "lsp-navigation", label = "符号、引用、调用关系、定义与悬浮文档", run = navigation },
  { id = "lsp-super-methods", label = "从重载方法精确跳到上级声明", run = super_methods },
  { id = "lsp-extract", label = "从可视选区提取方法并过滤无关重构", run = extract_method },
}
