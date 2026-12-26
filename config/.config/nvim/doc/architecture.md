# 编辑器业务职责

本文面向维护此 Neovim 配置的开发者。运行入口是 `init.lua → editor.setup()`；`features` 组合阅读、语言、工作区、Git 和工具能力。插件规格由这些能力提供，版本以 `editor-lock.json` 为准。`lua/config/lazy.lua` 和 `lua/plugins` 保留旧入口实现；当前入口使用 `lua/editor`，`after/ftplugin` 仍参与文件类型设置。

`dotfile install nvim` 补装缺失的必需工具（Neovim 0.12+、Git、ripgrep `rg`、`fd` 或 `fdfind`、GNU Stow、tree-sitter CLI >=0.26.1、C 编译器、`curl` 和 `tar`），仅链接 Neovim 配置，再初始化插件并运行诊断。完整安装时，`dev` 在 Stow 完成后复用同一插件初始化流程，`server` 跳过该流程。

macOS 上若缺少 C 编译器，需先安装 Xcode Command Line Tools。语言服务和语法解析器由用户分别通过 `:Mason` 和 `:TSInstall` 按需安装。

`setup/.setup/installer/nvim.sh` 检查版本，再以 `nvim -u NONE -l` 运行同目录的 `nvim.lua`，避开日常启动的项目恢复和插件自动安装。`editor.plugins` 复用五组功能声明，按锁文件补装缺失插件；`dotfile sync nvim` 在切换版本前检查本地修改。`editor.health` 为 `dotfile doctor nvim` 和 `:checkhealth editor` 提供配置、依赖和版本检查。`doctor` 还在隔离会话中加载日常配置，验证 Java/Kotlin 后端探测和 IntelliJ 插件初始化。修改插件声明时同步维护锁文件，并运行 `sh tests/bootstrap.sh` 验证初始化和同步。

新增或调整页面时，按[编辑器交互设计规范](interaction.md)确定按键作用域、页面帮助、状态反馈与焦点恢复，并逐项验收。

## 能力入口与协作

| 业务能力 | 入口 | 拥有的流程 |
| --- | --- | --- |
| 工作区 | `editor.workspace` | 项目身份、切换保护、会话和刷新 |
| 项目分析 | `editor.analysis` | 服务准备、后端选择、查询和状态 |
| 动作 | `editor.actions` | 定义、可用性、上下文及统一执行 |
| 导航 | `editor.navigation` | 来源、资源定位、异步有效性和历史 |
| 工具 | `editor.tools` | 启动环境、任务、测试和调试 |
| 视图 | `editor.views` | 内容身份、显示、隐藏和恢复 |

能力模块以 Lua table 公开业务操作。调用方提交请求、读取结果或快照；能力内部持有状态并组织完整流程。查询与任务具有操作生命周期，使用相应句柄。适配模块封装插件 API，组装入口连接事件和业务能力。

新增后端沿统一定义获得候选、启动、预热及协议接入；新增动作沿注册入口获得快捷键、菜单及 Ex 执行；新增分析来源提供查询差异与目标，沿用查询操作和导航；视图适配提供内容身份及显示操作，沿用恢复流程。

## 项目身份与发现

`workspace.current(buf)` 返回 `{ buf, session_directory, worktree, build_root, discovery }`。`open(path)` 先检查修改文件、用户草稿与运行终端，再保存会话、切换目录、恢复文档及刷新项目。`refresh(buf)` 为来源文档所属工作树触发发现。`workspace.buffers` 拥有内容保留规则和会话快照期间的工具缓冲区处理。

`editor.project.context` 分别解析：

- `session_directory()`：会话保存、恢复和切换使用全局工作目录，标签页和窗口的局部目录仅作用于各自范围。
- `worktree(buf)`：当前文档所属 Git 工作树；空白页使用会话目录定位。
- `build_root(buf)`：JVM 构建根，依据 Maven 模块归属与 Gradle 标记解析。

会话切换比较会话目录，文件阅读使用文档工作树。`build_root()` 在 Git 工作树内解析 JVM 构建；启动适配器再根据语言确定服务根，JVM 可回退到构建标记目录、文件目录，Python 使用自己的项目标记。`editor.root()` 保留文档项目范围入口，显式会话操作直接调用 `session_directory()`。

`editor.project.discovery` 持有工作树发现快照：

```text
{ worktree, roots = { { kind, root, path } }, kinds, revision }
```

发现范围是 Git 已跟踪文件以及遵循 Git 忽略规则的未跟踪文件。构建文件保存、重命名、目录切换会触发刷新；`:EditorProjectRefresh` 提供显式刷新。扫描与发布失败后允许重试，扫描期间再次失效会安排新扫描。发现模块只发布构建根；语言运行时根据完整快照协调服务。Git 外项目通过打开源码触发对应语言的附着流程。

## 工作区会话

`integrations.workspace_projects` 将自动会话接入工作区，按会话目录保存到 `stdpath("state")/editor/auto-session/sessions`。正常 `:q` / `:qa` 退出触发自动保存；再次运行 `nvim` 或 `nvim .` 恢复该目录的文档布局。初次 `nvim .` 提供可直接输入的编辑区。`workspace.buffers` 用缓冲区身份和修改计数识别原始占位页。最后一个编辑窗口退出前，`QuitPre` 清理闲置面板和占位页，交由原生退出流程处理保存提示。工具窗口需要保留时，提前保存有效文档快照。

会话使用 `buffers,curdir,folds,tabpages,winsize,localoptions`，记录已访问文档、目录、折叠、分屏尺寸、标签页及局部选项，并恢复光标、滚动位置和活动标签页。保存要求用户编辑已处理且至少存在一个具名普通文档窗口；只有工具窗口时保留已有会话。显式文件参数按原参数列表打开，标准输入保留在当前编辑缓冲区。显式文件启动仅在已接入会话或当前目录尚无会话时允许自动保存，从而保护已有项目会话。

`workspace.buffers` 区分工具渲染与用户编辑：普通文档和 quickfix 的修改参与保存、恢复及项目切换保护；已识别工具的特殊缓冲区渲染允许继续会话操作。项目切换还保护有内容的可编辑 `nofile` / `nowrite` / `prompt` 用户草稿及运行终端，提示先处理资源。保存或恢复前的用户修改检查保留原会话，强制退出含修改文档时同样沿用该规则。

快照期间，quickfix、`nowrite` 及已识别的具名工具缓冲区临时使用 `nofile` 和 unlisted 身份；保存完成后恢复其原属性，现场窗口继续显示。重开会话只恢复普通文档，工具视图按需重建。Diff 审阅标签页中的工作树文件按普通可编辑文档记录，历史侧保留临时资源身份；快照期间暂时启用文档 `modifiable`，清除工作树窗口的 `diff`、`scrollbind`、`cursorbind`、`winfixbuf`，保存后恢复现场原值。局部选项仍参与会话持久化，Diff 专属窗口状态由这一快照流程处理。

## 项目分析

`editor.analysis` 是项目分析的业务入口。`ensure(context)` 组织源码附着与项目发现，`query(request)` 创建查询操作，`selection/current/status` 提供选择及运行事实，`select_backend(choice, done)` 执行后端交接。启动接线也由该能力的 `setup()` 完成。

查询调用方提交业务上下文、查询种类、文本及范围：

```lua
local query = require("editor.analysis").query({
  kind = "workspace_symbols",
  context = require("editor.workspace").current(),
  text = "Order",
  scope = "project",
})
local unsubscribe = query:subscribe(function(snapshot)
  -- 使用 snapshot.phase、items、errors、pending 呈现结果。
end)
query:cancel()
unsubscribe()
```

`analysis.operation` 拥有请求、服务就绪等待、超时、取消、观察者及终态。查询实现通过 `request` 提交 LSP 请求，通过 `defer` 接入带取消操作的异步本地来源，以 `add/fail/mark` 写入结果、错误及事实；传输计数与资源释放沿同一流程执行。结果快照为独立副本，外部通过句柄取消查询；旧回包仅属于其原操作。

`analysis.symbols` 负责工作区符号的项目范围、依赖过滤及延迟位置解析，按单次查询缓存 URI 来源分类。`analysis.documents` 负责定义、实现、类型定义、引用、文档符号、调用层级和上级声明查询。两者共用查询操作；延迟解析的中间结果合并发布，终态立即发布。文档查询捕获来源行列和修改版本，源码发生修改时取消旧查询并关闭关联选择器。

`gO` 和 picker 文档符号入口均提交分析查询，优先使用已就绪且支持查询的 LSP。服务准备结束后仍缺少该能力时，分析能力选择 Aerial 本地来源；`integrations.analysis_outline` 通过公开 hooks 接收符号快照，按文档修改版本保存数据。各查询独立订阅和取消，共用 `analysis.operation` 的结果、进度及终态。

`analysis.source_rank` 提供源码、项目测试和依赖的来源事实，工作区符号及调用关系沿相同规则分类。`source_rank` 分别为 `1/2/3`，Python 虚拟环境与 `site-packages` 属于依赖。默认工作区符号查询包含源码与测试；扩大范围后加入依赖，界面按来源事实排序。

`analysis.target` 将协议位置转换为字节列和资源目标。`reading.analysis_results` 将快照转换为 picker 条目，负责展示和界面关闭时取消。成功结果与局部失败可同时呈现；搜索进度放在标题，候选列表持续可见。

### 后端决策与生命周期

- `language.preferences`：持久化全局选择和工作树覆盖。
- `language.catalog`：用后端定义声明语言、候选、发现类型及 `binary/available/root/prepare/start` 契约；目录由定义产生。
- `language.backends`：解析有效选择、交接客户端、协调预热租期。
- `language.adapter`：驱动后端定义，统一可用性、原生启用和预热；`language.providers` 封装启动配置及扩展协议差异。
- `analysis`：连接启动事件、文件类型事件与发现快照，并向界面提供同一份选择及状态。
- `language.status`：分别管理启动、切换、授权和查询的恢复条件。

菜单与 JVM 工具动作使用 `analysis.selection/current`，共享实际运行时的选择规则。候选状态由分析能力产生，菜单负责格式化和收集选择。配置来源优先级为工作树覆盖、全局选择、自动检测。

Java、Kotlin、Python 使用可切换后端。其切换顺序为准备候选、等待初始化、附着文件、保存偏好、退役旧客户端；失败撤回新增附着。Java 与 Kotlin 共用 IntelliJ 时保留另一语言的客户端需求。其余单候选语言通过原生 `vim.lsp.enable` 管理源码附着，发现快照另行维护预热租期；菜单展示其唯一候选。

IntelliJ 候选探测按服务安装目录、插件内置目录、PATH 的顺序检查启动器和同目录 `lsp-router`，仅在实际使用时加载插件。Neovim 0.13 要求 `FileType` 事件具有有效匹配模式，因此注册时传入 `java` 和 `kotlin`，保持 `autostart = false`。注册后清空插件用于批量附着已打开文件的列表，由后端选择器按语言和工作树决定附着范围。

`backends.sync(snapshot)` 根据完整发现快照更新预热需求，重试失败启动，释放失去需求且没有源码占用的客户端。探测、异步根解析和客户端创建前启动都属于准备阶段，由 `backends.preparing(buf, workspace)` 提供事实；查询沿该事实等待就绪。准备任务保留需求身份，迟到客户端按当前租期、真实文档及共享语言需求决定保留或回收。预热标记缓冲区通过显示或加入缓冲区列表晋升为用户文档。

后端交接返回实际变化的 `{ repo, root, language, before, after }` 列表，分析能力据此取消受影响的查询；工作树覆盖及其他语言查询继续执行。发现完成、客户端初始化、项目导入和查询完成属于各自独立的事实；标准 LSP 初始化成功只证明协议连接就绪。

JDT 适配集中处理全局服务 JVM、项目 `.sdkmanrc` / `JAVA_HOME`、Maven settings 和 Mason Lombok。实际标准库与生成方法通过真实 JDT 项目验收确认。

## 动作

`actions.register` 深复制业务定义并返回稳定 ID，`available` 和 `execute` 接收 ID、动作引用或动态动作表；已注册动作的引用按 ID 解析当前定义，`entries` 返回独立快照。同一作用域内重新注册相同 ID 会更新定义、快捷键和 Ex 命令，并清理仍由原动作持有的旧入口。新入口安装成功后发布定义；安装失败时保留原定义及入口。快捷键、命令面板、鼠标菜单和自有 Ex 命令共享动作定义。函数回调及带条件的快捷键经过 `execute`；省略 `when` 的纯 RHS 快捷键直接使用原生映射，保留 Vim 的按键语义。注册方式如下：

```lua
require("editor.actions").register({
  id = "workspace.refresh",
  en = "Refresh project discovery",
  zh = "刷新项目发现",
  command = "EditorProjectRefresh",
  run = function(ctx) require("editor.workspace").refresh(ctx.buf) end,
})
```

`actions.setup` 统一初始化注册表、按键和命令生命周期；注册动作时也会完成初始化。`actions.context` 捕获执行上下文并恢复原窗口、视口与选区，计数及寄存器通过原生重放传入，Ex 参数保存于 `ctx.ex`。`actions.keymaps` 保留原生 expr、remap 和按键重放语义；`actions.commands` 管理命令参数及补全。`bindings` 是简写注册入口，其初始化交给动作能力。动态第三方映射和原生命令由注册表转成可执行动作，执行前检查来源映射身份。

自有 Ex 操作同步完成自身执行；原生重放隔离并恢复后续输入。表达式寄存器保存表达式原文，沿 Vim 的粘贴时机求值。必填参数动作进入原生命令行时按命令声明传入计数或寄存器，按行地址命令传入选区范围；打开及提交时核验命令归属与作用域。命令被替换或被局部命令遮蔽时取消执行并提示原因，取消后恢复来源。语言刷新只更新仍归动作所有的入口，原生 `unique` 与 `force` 约束用于新入口注册。

## 导航

`editor.navigation` 提供 `capture/target/open/confirm/back/forward`。目标形式为 `{ resource = { path | buf | uri }, location = { cursor | quickfix | resolve } }`。`cursor` 的行号从一开始、字节列从零开始；`quickfix` 保留原生条目语义，包括一基列号、虚拟列和零行号。普通结果列表的 quickfix 与 location list 跳转交给原生命令，其他路径由导航转换位置。`resolve` 可提供延迟位置及取消操作。

`position(target)` 使用同一位置规则返回目标缓冲区中的实际落点，并恢复查询前的窗口视口；失败结果遍历据此处理文件编辑后的行列截断。`await(source, receive, apply)` 将异步结果绑定到来源有效期，来源失效后释放待处理导航并忽略迟到结果；来源提供取消回调时调用该回调。

- 入口在临时 UI 打开前捕获来源。
- picker、大纲、诊断和 quickfix 提交目标及上下文。
- 普通编辑由 `navigation.edit` 处理，工作树审阅由 `git.diff_navigation` 处理。
- `navigation.focus` 管理面板与源码窗口往返。

导航能力校验窗口、缓冲区、标签页和结果列表身份；新的导航、历史遍历或离开标签页会取消该标签页的待完成导航。延迟位置、Diff 打开和历史遍历共用该生命周期。Diff 适配器按 CodeDiff 会话持有原位置与历史，Diff 捕获值为 `{ session_id, tab }`，`navigation.snapshot()` 提供独立历史副本。

Diff 接管范围为带 Git 根的普通 explorer 审阅模式，来源为工作文件侧或能力识别的工具面板；跨文件目标须为当前审阅工作树内的可读文件。显式分屏或标签页动作走普通导航，依赖 URI 使用普通旁开窗口。有效自有历史目标由 Diff 接管，历史边界交回原生 jumplist。普通面板来源的文件导航选择编辑窗口，并保存面板视口用于返回。

## 工具

`tools.run/debug/stop` 接收运行、测试和调试请求。`tools.context` 捕获本次启动的文档、窗口、工作区、标签页和源码行；工作目录优先级为显式 `cwd`、构建根、工作树、会话目录。任务选择和调试配置选择使用该快照，后续窗口切换保留本次启动身份。调试配置保留 `__call` 动态生成契约，并将生成结果绑定原启动上下文；普通任务与调试前置任务沿相同规则解析相对工作目录。

动态配置函数、协程结果及 IntelliJ 光标命令调用使用捕获的启动环境。调试前置和后置任务按原项目发现局部模板并解析工作目录。`tools.tests` 保存全局最近一次可重跑测试记录，按适配层的请求提交或任务启动通知更新；重跑沿该记录调用 Neotest、JDT、IntelliJ 或原任务句柄。

测试界面通过 `tools.test_summary/test_output/show_failed_tests/jump_failed_test` 请求摘要、输出、失败列表及前后定位。`tools.tests` 在请求发起时按启动标签页保存输出后端，标签页关闭时释放记录；重跑沿原启动标签页更新输出来源。输出路由与全局重跑记录各自持有状态，初始输出入口为 Neotest 面板，任务测试对应任务列表，JDT 对应 REPL，IntelliJ 对应共享构建日志。`tools.test_results` 汇总适配层提取的 Neotest、JUnit、TestNG 和 IntelliJ 失败位置，列表与前后定位共用这一集合。列表按文件和报告行列排序，遍历按文件及导航解析后的实际落点选择相邻目标。导航能力负责异步结果的来源校验、取消和定位；到达结果边界时保留当前位置并提示。视图能力负责显示选定的测试输出，IntelliJ 构建日志通过 `views.show_intellij_build_log()` 交给插件维护的共享窗口。

项目任务返回具有 `snapshot/stop/restart` 操作的句柄，`tools.stop(handle)` 使用同一任务身份。任务实例与可变运行状态保留在 `tools.tasks` 内部；业务调用方通过深拷贝快照观察任务 ID、状态、启动上下文及错误。任务列表和输出视图复用 Overseer 的原生任务展示，视图适配器按任务 ID 连接对应内容。

`tools.python_runtime` 在调试启动时解析解释器及适配器；`integrations.tools_adapters` 使用启动配置的 `cwd`，缺省时使用当前文档项目，为两者确定同一次启动上下文。配置显式提供的 `python` 或 `pythonPath` 保持优先。适配层保留插件的 attach 协议及配置补全行为。

## 视图与反馈

`views.show/hide/toggle/restore` 拥有标签页局部恢复状态。`current/last/visible` 提供内容身份及窗口查询。视图身份表达内容：任务输出为 `{ kind = "task-output", task_id }`，终端使用 `instance`，诊断使用 `mode`，quickfix 使用列表 `id`，审阅使用 `session_id`。原内容仍存在时，窗口重新创建后按相同内容身份恢复尺寸；光标和滚动位置还要求缓冲区相同。任务已释放时恢复返回 `false`。

`views.reading/tools` 负责插件窗口适配；界面入口调用视图能力，窗口焦点、尺寸、滚动位置及最近工具记录沿统一流程管理。输入法的会话原始快照与最近编辑选择独立保存。

界面负责展示已有决策与状态。搜索进度放标题；列表只承载候选或完成后的空结果原因。授权恢复只更新授权状态，查询成功只恢复查询状态。

## 验证

```sh
sh tests/check.sh
nvim -u NONE -i NONE -n -l tests/jdt_startup.lua
```

第一项包含独立业务契约测试和真实 UI 场景。UI 副本要求插件提交匹配锁文件且检出干净。第二项依赖本机 Mason JDT LS、Lombok 和兼容全局 JDK，验证真实启动、项目 JVM、Maven settings 及生成访问器。

协议夹具验证选择、回滚、状态隔离和过期回包；真实插件验收验证适配接口；真实项目验收验证分析能力。各层测试结果按自身覆盖范围解释。
