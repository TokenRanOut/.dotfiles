# Neovim 交互验收

统一导航的接口职责、真实 CodeDiff / picker / 面板验收结果见 [导航验收证据](navigation-evidence.md)。

在 Neovim 配置目录运行。完整验收需要 Neovim 0.12+、`rg`、`fd`、Git、GNU Stow、`rsync`，以及已按 `editor-lock.json` 安装的插件。UI 自检和列出用例只需要 Neovim。

```sh
sh tests/bootstrap.sh                 # 隔离 HOME，验证独立安装、传输重试、失败恢复、诊断和锁定版本同步
sh tests/check.sh                    # 业务契约独立脚本与真实 UI 全量验收
nvim -u NONE -i NONE -n -l tests/jdt_startup.lua # 真实 JDT、项目 JVM、Maven settings 和 Lombok
sh tests/run.sh --self-test           # 独立验证 UI 驱动
sh tests/run.sh                       # 全部交互场景，分别使用 80×34 和 140×34
sh tests/run.sh --list                # 查看单项名称
sh tests/run.sh --case intellij-setup # Java/Kotlin 候选探测保持惰性，实际注册 FileType 并复用配置
sh tests/run.sh --case theme          # 双语查找、实时预览、取消和重启
sh tests/run.sh --case commands       # 执行内置和临时注册的 Ex 命令
sh tests/run.sh --case seeded-search  # 光标词、选区、可视模式面板
sh tests/run.sh --case lsp-navigation # 符号、引用、调用关系与定义跳转
sh tests/run.sh --case workspace-symbols # 空白页预热与 README 跨构建根查符号
sh tests/run.sh --case workspace-symbol-errors # 服务故障、查询恢复与部分成功
sh tests/run.sh --case analysis-cancel-jump # 取消含唯一候选的查询后留在来源窗口
sh tests/run.sh --case lsp-native-skip # Deno 跳过与嵌套 Node 项目
sh tests/run.sh --case export-history # 回看旧列表后导出并保留较新结果
sh tests/run.sh --case palette-priority # 优先可用动作并显示禁用原因
sh tests/run.sh --case task-selection # 任务模板取消与零候选
nvim -u NONE -i NONE -n -l tests/backend_switch.lua # 全局偏好、工作树覆盖与 LSP 客户端交接
nvim -u NONE -i NONE -n -l tests/action_contract.lua # 动作入口、计数、寄存器与选区
nvim -u NONE -i NONE -n -l tests/action_definitions.lua # 定义快照隔离、稳定 ID、重新注册及入口同步
nvim -u NONE -i NONE -n -l tests/action_counts.lua # 快捷键、面板及 Ex 的原生计数与寄存器
nvim -u NONE -i NONE -n -l tests/action_native_input.lua # Ex 同步顺序、表达式寄存器及带参数命令
nvim -u NONE -i NONE -n -l tests/analysis_query.lua # 查询取消、部分成功、编码、范围、就绪等待与超时
nvim -u NONE -i NONE -n -l tests/analysis_documents.lua # 定义、引用、符号、调用层级和上级声明协议
nvim -u NONE -i NONE -n -l tests/analysis_outline.lua # 真实 Aerial 来源、空结果、取消与 LSP 优先
nvim -u NONE -i NONE -n -l tests/analysis_sources.lua # 源码、测试及虚拟环境依赖的统一来源分类
sh tests/run.sh --case outline-analysis # 统一文档符号列表的大纲回退与取消
nvim -u NONE -i NONE -n -l tests/analysis_selection.lua # 后端交接的查询范围与工作树覆盖
nvim -u NONE -i NONE -n -l tests/analysis_status.lua # 异步准备故障、Git 外服务根与状态恢复
nvim -u NONE -i NONE -n -l tests/backend_contract.lua # 后端定义、原生启用和预热契约
nvim -u NONE -i NONE -n -l tests/backend_preparation.lua # 异步准备、迟到客户端回收及共享需求
nvim -u NONE -i NONE -n -l tests/navigation_contract.lua # 资源目标、延迟解析与来源有效性
nvim -u NONE -i NONE -n -l tests/view_contract.lua # 视图内容身份、隔离与恢复
nvim -u NONE -i NONE -n -l tests/tools_capability.lua # 启动快照、任务生命周期、失败结果遍历与测试输出归属
nvim -u NONE -i NONE -n -l tests/tools_plugin_contract.lua # 真实 DAP 动态配置、Overseer 监听器和任务面板
nvim -u NONE -i NONE -n -l tests/workspace_projects.lua # 项目切换时的草稿、文件和终端保护
nvim -u NONE -i NONE -n -l tests/input_source.lua # 输入法开关、编辑选择与退出恢复
sh tests/run.sh --case diff-history  # Diff 自建历史与原生回退
sh tests/run.sh --case diff-async-cancel # Diff 回包期间后退及换标签页
sh tests/run.sh --case panel-picker  # 面板来源的文件选择与编辑窗口往返
sh tests/run.sh --case task-output   # 任务列表与具体任务输出的恢复
nvim -u NONE -i NONE -n -l tests/project_jdk.lua # 项目 JDK 声明、工作树边界及环境回退
nvim -u NONE -i NONE -n -l tests/python_runtime.lua # 按当前项目解析调试适配器
sh tests/run.sh --case lsp-extract    # 可视选区、通用 refactor 候选和编辑范围
sh tests/run.sh --case auto-quit      # nvim 实际 :q 退出后重开
sh tests/run.sh --case auto-directory # nvim . 实际 :q 退出后重开
sh tests/run.sh --case directory      # nvim . 实际 :qa 退出后恢复源码分屏
sh tests/run.sh --case explicit-files # 显式文件参数与原会话保护
sh tests/run.sh --case session-layout # 分屏、标签页、光标和双向滚动
sh tests/run.sh --case session-windows # 逐窗 :q 与已访问文档
sh tests/run.sh --case session-tool-last # 结果列表随最后一个源码窗口退出
sh tests/run.sh --case session-tree-last # 文件树随最后一个源码窗口退出
sh tests/run.sh --case session-placeholder # 区分启动占位和新建文档
sh tests/run.sh --case session-dirty-results # 保留未应用的 quickfix 编辑
sh tests/run.sh --case session-projects # 两个项目交替切换与重启
sh tests/run.sh --case session-protection # 用户编辑、草稿和运行终端保护
sh tests/run.sh --case session-panels # 文件树、诊断、任务面板与自动会话
sh tests/run.sh --case session-dirty-exit # :q! 含修改文档时保留原会话
sh tests/run.sh --case session-diff   # Diff 退出后恢复可编辑工作树文件
sh tests/run.sh --case session-diff-live # 显式保存后保留现场 Diff 状态
sh tests/run.sh --case session-diff-historical # 纯历史审阅退出后保留源码会话
sh tests/run.sh --case stdin          # 已有会话时输入两行管道文本
sh tests/run.sh --case task-failure   # 后台任务真正退出、保存失败位置
sh tests/run.sh --case duplicates     # 候选行上的目录和 Ctrl-n/p 方向
sh tests/run.sh --case quickfix-edit  # Ctrl-q、quicker 编辑和磁盘内容
```

默认插件目录是 `${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy`。要使用另一套本地插件：

```sh
EDITOR_TEST_PLUGIN_STORE=/path/to/nvim/lazy sh tests/run.sh
```

### 验收内容

每个场景都从 `nvim --embed` 和配置副本的默认 `init.lua` 启动，先核对全新状态下的 `graphite`。驱动挂载真实 UI，用 `nvim_input()` 发送按键和 Ex 命令；通过屏幕、窗口、quickfix、临时文件及进程重启后的表现核对结果。

| 用例 | 用户可观察的结果 |
| --- | --- |
| `palette` | `:Editor` 和 `Space Space` 打开命令面板；输入完整快捷键 `Space f` 后选中文件动作，动作名称和键位同列可见，直接回车进入文件选择器。`Space ?` 和 F1 不会打开该面板。 |
| `language` | 全新状态显示英文。`:EditorLanguage zh-CN`、`en`、`zh` 均生效；不带参数可看见并选择 English / 简体中文。选择中文后重新启动，面板和 `:EditorGuide` 仍使用中文。 |
| `theme` | 英文界面输入 `主题`、中文界面输入 `theme` 均可执行无快捷键的颜色主题操作。确认浅色 `morning` 后，检查状态栏和左右分屏标签的颜色已随主题改变。再确认浅色 `retrobox`，临时切为深色，预览浅色 `peachpuff`；一次 Esc 返回深色 `retrobox`，重启恢复上次确认的浅色 `retrobox`。 |
| `commands` | 从右分屏打开、取消普通模式面板，光标和视口保持原样。未绑定按键的全局命令和缓冲区命令在首次打开面板后注册，均可搜索并在原窗口、原行列执行。内置 `:only` 也可从面板运行。 |
| `dap-unavailable` | 没有 DAP 会话，以及调试进程已启动但线程未暂停时，面板均能查到单步操作，并看见不可用原因。 |
| `cancel` | 在已横向、纵向滚动的长文档中按 `Space f`。80 列隐藏预览，140 列在列表右侧显示实际文件内容。在插入模式按一次 Esc 后，窗口、缓冲区、光标和滚动位置均恢复。 |
| `duplicates` | 两个 `same.txt` 的目录在各自候选行中同时可见；分别选择能打开不同的完整路径。从三个候选的中间项验证 Ctrl-n 向下、Ctrl-p 向上。 |
| `split` | 按 Ctrl-v 后右侧分屏和原窗口共用同一个缓冲区；修改在两侧可见，磁盘未被保存。 |
| `replace-search` | 用 `Space /` 搜索，替换查询后旧候选消失。再次输入并取消后打开新分屏，随后的刷新不会重开搜索窗或改变焦点。 |
| `seeded-search` | `Space .` 预填光标词；在可视模式下，直接按 `Space .` 或从 `Space Space` 面板执行该操作，均只搜索反向选择的 `A.[x]+`。取消可视模式的 `:Editor` 后保留原选区及方向。回车在原分屏跳转，Ctrl-v 在右侧打开，Esc 可取消；三者均不打开或覆盖旧的 quickfix。 |
| `lsp-navigation` | 无 LSP 时 `gd` 回退到原生局部声明查找。有 LSP 时，`gd`、`gri`、`grt` 跳到唯一目标；标准 LSP 的 `g[` 从类型名查父类或接口，去重后一个目标直跳、多个可选择或取消，在方法上不会因返回外围类型而误跳。`grr` 查引用，`gO` 查文档符号，`Space s` 查工作区符号，`Space i/o` 查调用关系，`Space cp` 预览定义，`K` 使用原生悬浮文档。上述操作保留旧 quickfix；引用列表按 Ctrl-q 才导出准确行列。 |
| `lsp-super-methods` | 通过 IntelliJ 和 JDT LS 协议夹具验证 `g[` 在两个同名重载上按准确的行列请求，并跳到对应的接口方法声明，不打开 quickfix。 |
| `lsp-extract` | 在源码分屏选中两行，通过 `Space Space` 搜索「提取方法」。受控语言服务器按原选区返回两个 `kind = refactor` 的动作，列表只提供 `Extract to function`。确认后只替换选区，前后缩进、注释与其他行保留，磁盘文件不变。无需安装 clangd。 |
| `quickfix-edit` | `A.[x]+` 只命中两个字面结果，排除仅正则能匹配的 `A0xxx`。Ctrl-q 打开结果窗口并保留准确位置；`Space q+` / `Space q-` 展开和收起上下文。在列表中 `:w` 后，源缓冲区变为已修改，磁盘内容不变。 |
| `result-history` | 从已打开的 quickfix 第二项进入准确行列，`G` 跳到文件末尾。连续 Ctrl-o 先撤回原生跳转，再返回原结果行；Ctrl-i 依次重走这两个位置。 |
| `native-jumps` | 普通文档中 `2<C-o>` 和 `2<C-i>` 保留原生计数语义。 |
| `sidebar`、`breakpoint` | 文件树显示临时目录和文件，原文档保留在右侧；在临时 Lua 源码中按两次 `Space db`，DAP 断点标记先设置再移除。 |
| `directory` | 没有会话时 `nvim .` 保留可直接输入的编辑区。带两个源码分屏和已打开的可编辑 quickfix 保存会话；再次 `nvim .` 恢复两份源码，不重开工具窗，隐藏缓冲区中也不出现 `quickfix-N` 伪文件。 |
| `explicit-files`、`stdin` | 先保存另一份源码的会话。带两个显式文件启动时，`:next` / `:previous` 仍按参数顺序切换；向 `nvim -` 输入管道文本时，两行原文留在当前未保存的缓冲区。 |
| `task-failure` | 从面板运行 `.vscode/tasks.json` 中的构建任务，切到另一分屏后让任务退出。收到失败通知，原窗口、光标和视口不动，没有新工具窗；用户可用 `:copen` 打开保留的文件、行与列。 |

### 启动与会话验收

`tests/startup.lua` 和 `tests/sessions.lua` 提供 UI 场景，由 `tests/ui.lua` 统一驱动，使用上面的 `--case` 命令运行。驱动在阶段断言通过后通过 `nvim_input()` 发送该阶段指定的退出命令，并等待进程退出、核对退出码；重启阶段复用原场景的项目和状态目录。省略退出命令的阶段使用 `qa!` 清理。自动保存用例通过实际退出再启动核对结果；`session-diff-live` 单独调用工作区保存入口检查现场。

| 用例 | 核对范围 |
| --- | --- |
| `auto-quit`、`auto-directory` | 分别以 `nvim`、`nvim .` 启动，打开文件后实际 `:q`，重开恢复原文件。 |
| `directory` | 首次目录启动可直接输入；两个源码分屏和可编辑 quickfix 打开后实际 `:qa`，再次 `nvim .` 只恢复源码分屏，并检查隐藏缓冲区中的资源身份。 |
| `explicit-files`、`stdin` | 先用 `:q` 建立旧会话，再分别验证显式参数的 `:next` / `:previous` 和两行管道原文；第三次启动确认原项目会话仍在。显式文件阶段用 `:qa` 退出，标准输入阶段用默认 `qa!` 清理。 |
| `session-layout` | `:qa` 后用 `nvim .` 重开，逐项比较文件、分屏树方向、窗口坐标和尺寸、标签页、光标及双向滚动，确认活动标签页。 |
| `session-windows`、`session-tool-last`、`session-tree-last`、`session-placeholder` | 逐窗 `:q` 后恢复最后文档及已访问缓冲区；最后一个源码窗与 quickfix、文件树或启动占位页一次退出，主动新建的空文档保留。 |
| `session-projects` | 两个项目交替切换并重启，分别恢复原文件和阅读行。 |
| `session-protection` | 修改源码、编辑 quickfix、三种用户草稿和运行终端分别触发切换保护，核对目录、资源原文和已保存会话；资源处理后切换成功。 |
| `session-panels` | 打开真实文件树、Trouble 诊断和 Overseer 任务面板，`:qa` 后恢复源码；重开这些面板再切换项目，核对源码布局和工具资源身份。 |
| `session-dirty-exit` | 建立会话后修改另一份文档，以 `:q!` 退出，重开仍恢复先前保存的文档。 |
| `session-diff` | 建立真实 Git 仓库并打开 CodeDiff，`:qa` 后用 `nvim .` 重开，逐窗确认只包含可编辑的普通工作树文件。 |
| `session-diff-live` | 显式保存前后逐窗比较缓冲区身份、`buftype`、`modifiable`、`diff`、`scrollbind` 和 `winfixbuf`，确认现场 Diff 布局及保护选项。 |
| `session-diff-historical` | 比较两个 Git 历史版本，退出后重开，核对有效源码会话完整保留，历史 URI 保持临时资源身份。 |

会话配置包含 `localoptions`。当前布局用例直接断言文件、窗口和阅读位置；Diff 现场用例覆盖上述局部选项，`cursorbind` 的保存后恢复由实现处理。`tests/workspace_projects.lua` 是独立业务契约测试，以会话适配器替身验证草稿、文件、quickfix、终端保护及切换次序；真实退出、会话文件和重启恢复由 UI 场景验证。

### 隔离与输出

每个场景、每个宽度有独立的临时项目、HOME、XDG 配置副本、数据、状态、缓存和运行目录。重启步骤复用该场景自己的目录。子进程禁用 ShaDa 与交换文件；文件搜索运行真实的 `fd` / `rg`。标准输入用单独的管道连接 `nvim_ui_attach` 的 `stdin_fd`。LSP 用例连接提供固定源码位置的进程内语言服务器，DAP 用例启动一个通过标准输入输出通信的临时调试适配器，不需要安装语言工具。失败任务是临时项目中的 Shell 进程。

子进程的 Git 忽略系统和用户配置，仓库查找限制在临时目录。驱动对锁中列出的本地插件执行 `git rev-parse` 校验版本，再把工作目录复制到临时依赖目录。

验收子进程在加载配置前令 Snacks 的 SQLite 模块不可用；访问频率和选择历史走插件自带的文件存储，数据只在当前用例的临时目录内。退出时脚本会清理整个目录。

退出码 `0` 表示全部通过；`1` 表示用例失败；`2` 表示参数或依赖不满足。断言失败时输出用例、尺寸、调用栈、屏幕和 `:messages`。启动超时会报告是否已进入 `VimEnter`、最后显示的 UI 网格和启动日志。依赖旧 `editor.*` 接口的回归材料保存在 [`legacy/`](legacy/README.md)，单独运行。
