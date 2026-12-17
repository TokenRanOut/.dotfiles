# 统一导航验收

## 接口与职责

- `editor.navigation.capture()` 捕获来源窗口、缓冲区、标签页及工作树 Diff 上下文；确认目标时验证窗口仍显示该缓冲区。
- `editor.navigation.target(item)` 统一 `{ resource, location }` 目标，资源支持文件、缓冲区及 URI；`cursor` 使用一基行号、零基字节列，`quickfix` 保留原生条目坐标约定。
- `editor.navigation.open(target, context, opts)` 管理延迟位置解析与取消，分派普通编辑及工作树 Diff。
- `editor.navigation.resolve(target)` 在当前窗口解析 quickfix 的 pattern、虚拟列及零行号位置；调用前须已进入目标缓冲区，pattern 优先于 lnum。`open` 流程负责该资源切换。
- `editor.navigation` 在普通与 Diff 导航成功后统一提交 tag stack；`navigation.edit` 负责窗口选择、分屏、资源切换及 location-list 定位。
- `editor.navigation.focus` 管理结果窗与源码窗往返，显式计数交给原生 jumplist。
- `editor.navigation` 统一管理位置解析、Diff 打开与历史遍历的取消生命周期；`editor.git.diff_navigation` 按 CodeDiff 会话持有历史。`navigation.snapshot()` 提供独立观察副本。

picker、Aerial、Trouble、quickfix 的确认入口均提交统一目标与上下文。Aerial 的命令面板动作复用同一入口。

工作树 Diff 适配允许修改侧窗口，以及导航能力识别的来源面板，包括 quickfix、Aerial、Trouble。历史侧 `nowrite` 窗口采用普通导航，picker 的主窗口明确使用当前历史侧窗口。

## 真实集成证据

以下命令在配置根目录执行，使用真实插件、嵌入式 Neovim 与 UI；每项覆盖 80×34、140×34。

| 命令 | 验证内容 | 结果 |
| --- | --- | --- |
| `sh tests/run.sh --case diff-history` | CodeDiff 原生计数、自有历史、真实文件 picker、quickfix 跨文件跳转、大纲符号、诊断跨文件跳转、来源窗往返、旁开普通编辑 | 2/2 |
| `sh tests/run.sh --case navigation-boundaries` | 真实 picker 异步切换来源缓冲区后确认；真实 CodeDiff 历史侧 picker 打开目标并保留工作树侧内容 | 2/2 |
| `sh tests/run.sh --case panel-picker` | 从 quickfix、Aerial、Trouble 打开文件 picker，保留面板并通过编辑窗口跳转及往返 | 2/2 |
| `sh tests/run.sh --case diff-async-cancel` | 控制真实 Diff 回包时序，验证后退及换标签页取消旧导航 | 2/2 |
| `sh tests/run.sh --case diff-history-fallback` | 自有历史目标删除后回退原生 jumplist | 2/2 |
| `sh tests/run.sh --case navigation-native` | 普通历史计数、菜单动作及同缓冲区延迟导航取消 | 2/2 |
| `sh tests/run.sh --case diff-panel-return` | 取消及失败保留已完成的面板返回关系 | 2/2 |
| `sh tests/run.sh --case diff-tagstack` | Diff 定义跳转提交 tagstack，原生 Ctrl-t 返回来源 | 2/2 |
| `sh tests/run.sh --case diff-list-index` | Diff 确认提交 quickfix 与 location-list 的原生选中索引 | 2/2 |
| `sh tests/run.sh --case result-history` | 普通编辑 quickfix 来源与原生 jumplist 往返 | 2/2 |
| `sh tests/run.sh --case lsp-navigation` | 真实 picker、LSP 夹具、定义、符号、引用及调用关系 | 2/2 |
| `sh tests/run.sh --case split` | picker 右侧分屏与未保存缓冲区共享 | 2/2 |
| `sh tests/run.sh --case native-jumps` | 普通编辑原生计数前进与后退 | 2/2 |

Diff 与来源边界用例位于 `tests/navigation_panels.lua`，普通结果历史、计数及分屏用例位于 `tests/cases.lua`，语言导航用例位于 `tests/lsp.lua`。工作树用例创建并提交临时 Git 夹具，通过 `:CodeDiff` 建立真实会话，检查目标文件、准确行列、原审阅窗口及来源面板身份。

quickfix 定位用例覆盖：`pattern="alpha"` 覆盖已有 lnum/col，`lnum=0` 配合锚定 pattern，含 Tab 行的 `vcol=1` 转为准确字节列，以及显式有效的零行号目标保持当前行并进入首个非空白字符。上述扩展、`navigation-boundaries` 与 `result-history` 在 80/140 列合计 6/6 通过。
