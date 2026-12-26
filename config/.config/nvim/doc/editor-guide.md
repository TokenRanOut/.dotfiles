# Neovim reading editor

[简体中文](editor-guide.zh-CN.md)

Open a file with `nvim path/to/file` or a project with `nvim .`. In Normal mode, **press Space twice** to open the command palette. In a document the list starts with search and navigation; browse it or search in English or Chinese, then press `Enter` to run an action. The palette includes actions without shortcuts, Neovim commands, and commands for the current file or tool window. Open it from Visual mode to use the original selection. `Space f` finds a file; `Space /` searches project code.

The interface starts in English. Search for **Interface Language / 界面语言** to switch languages, or **Color Theme / 颜色主题** to change the colors of the editor, status line and window tabs. In the theme list, move to preview, press `Enter` to remember a theme, or `Esc` to restore the previous colors. Both preferences survive a restart. Search for **Editor guide** to open this guide in the current language.

## Read and navigate

Run `:EditorProjectStatus` or search for **Project and analysis status** in the command palette to see the session directory, current Git worktree, JVM build root, discovery progress, selected language backend and reported issues. Project import and indexing may continue after server initialization.

Run `:EditorProjectRefresh` after adding or removing build modules to refresh discovery and reconcile language services. Saving build files and changing directories also refresh discovery. Maintainer responsibilities are documented in [architecture.md](architecture.md).

Type a command prefix after `:` to see completions. `Tab` selects a candidate; `Enter` executes the command currently on the line. Multi-line output such as `:ls` stays visible until you press `Enter`.

On macOS with `macism` installed, `Esc` switches to ABC for navigation. Entering Insert mode or searching text (`/`, `?`, `Space /`) restores the input source last used for text. The `:` command line and `Space s` symbol search start in ABC. Quitting the editor restores the input source active at startup.

Automatic switching defaults to on. Run `:lua vim.g.editor_auto_input_source = false` for manual input selection, or set it to `true` to resume automatic switching on the next mode change. Put the setting in `init.lua` to keep it across restarts.

After a pause, automatic management adopts the current input source for editing while preserving the original session snapshot for restoration on exit.

Inside Git, the worktree is the project boundary. Opening a directory or README discovers build roots and warms the available language services in the background. `Space s` searches symbols across ready services in that worktree, even from an empty buffer. File actions such as `gd` use the service attached to the current source file.

Press `Space Space` and search **Switch language server**, or run `:EditorSwitchLanguageServer`. For languages with several configured backends, select one, then choose **Global default** or **This worktree**. A worktree override takes priority; choose **Follow global** to remove it. A new session reads your saved choices. The menu lists backend availability and known failures; `Space s` reports the outcome of its own query.

Cross-worktree index reuse defaults to `auto`. A supporting backend (currently IntelliJ Server 1.0.86+) can seed a new workspace from the matching build root in the main worktree. Each workspace maintains its own index afterward. Set `vim.g.editor_lsp_index_reuse = "off"` at startup to disable seeding, e.g. `nvim --cmd "let g:editor_lsp_index_reuse='off'"`.

`Space gd` opens the current file's read-only working-tree diff. It keeps your position inside a change or takes you to the first change. **Hunk 2/5 · +8 −3** means the second of five changes, with eight lines added and three removed across the file. Use `[c` / `]c` for changes, `[f` / `]f` for files in a multi-file review, and `q` to return to the source.

Use `gd`, `gri`, `grr`, `g[`, or the context menu on the working side. Selecting a target in the same worktree keeps the diff tab: changed files show their differences; clean files show identical sides in the side-by-side layout. Use `Ctrl-o` to return to the previous file and position, or `Ctrl-i` to go forward.

Right-click in the text to open the grouped shortcut menu. Copy (`"+y`) and Paste here (`"+P`) use the system clipboard. Right-click inside a selection to keep it; pasting replaces that selection. Each action shows its shortcut. Click a category to browse, **‹ Back** to return, or `Esc` to close.

### Shortcut rules

`Space wc` closes a document in this window. `:q` closes the window. One `:q` exits when only the file tree, an unedited results list or the startup placeholder accompanies the last editor window. A blank document you created remains a separate document.

Use global keys to enter a tool. Once inside, check the status line for frequent actions or press `Space ?` in Normal mode to see page actions. `Space Space` searches across the editor, with page actions first.

- For frequent actions, choose an easy-to-remember shortcut with no required prefix. Use a `Space` group when no suitable key is available or the action is less frequent. An action can also stay palette-only.
- In each mode and buffer where it applies, a custom shortcut must not replace an existing binding or create a prefix conflict that delays or disables an existing sequence. Use at most one shortcut per action; the command palette remains an entry point.
- An existing Neovim key may enhance its own action when the context supports it. Otherwise, it runs the original action; it is never reused for an unrelated action.
- Plugin-provided window keys keep their defaults. Added window-specific shortcuts follow the same rules.

| Normal mode | Action |
| --- | --- |
| `Space Space` or `:Editor` | Command palette |
| `Space ?` or `:EditorPageActions` | Browse and run actions for this page. Plain `?` searches backward in source files. |
| `Space f` / `Space b` | Find a file / switch between open buffers |
| `/` / `Space /` | Search this file / find literal text throughout the project |
| `Space .` | Search project code for the word at the cursor or the selected text |
| `Space s` / `gO` | Workspace symbols / symbols in this file |
| `gd` / `gD` / `K` | LSP definition (falls back to local declaration search) / native global declaration search / documentation |
| `Space cp` | Preview definition |
| `g[` | Jump to a super declaration: a parent class or interface, or the declaration a method overrides or implements |
| `gri` / `grt` / `grr` | Implementations / type definition / references |
| `Space i` / `Space o` | Incoming / outgoing calls |
| `Ctrl-o` / `Ctrl-i` / `Space j` | Back / forward / search the jump list |
| `Space e` / `Space x` | Open the file explorer / problems on demand |
| `Space wv` | Show the current document in a right-hand split |
| `Space wB` / `Space wb` | Previous / next document in this split |
| `Space ws` / `Space wc` | Save / close the current document |
| `Space pp` / `Space po` | Recent projects / open a project |
| `Space pd` / `Space ps` | Discover projects / save the current session (save edits first and keep a named document visible) |
| `Space ma` / `Space mm` | Annotate a bookmark / find a bookmark |
| `Space wp` | Hide or reopen the last bottom tool |
| `Space wh` | Hide the current tool panel where available |

Searches stay open even with one result. Use `Ctrl-n` / `Ctrl-p` or the arrow keys to preview without leaving the source. `Enter` opens in the current split, `Ctrl-v` opens to the right, and `Esc` returns to the original position. Narrow windows give the list the available width; wide windows show the code preview beside it. An explicit definition, implementation or type jump goes straight to a unique target; multiple targets open a temporary picker. The same file in two splits shares its unsaved edits.

For `g[`, IntelliJ and JDT LS resolve method declarations by their exact source locations, including overloads. Servers with only standard LSP type hierarchy support can jump from a type name to its parent types; a method lookup does not fall back to jumping to its parent class. A unique target opens directly, multiple targets open a picker, and quickfix stays closed unless requested.

`Space s` starts with project symbols, including tests and sibling modules in the worktree. Press `Ctrl-g` in the picker to include dependencies returned by the language servers or to return to project scope. The search text stays in place; project results precede entries marked `[Dependency]`.

Results remain selectable when some servers fail. If the title shows **Partial failure (F2)**, press `F2` to see the server names and error details.

For a Java `Class#method` reference, find the class with `Space s` and the method with `gO`. Search the command palette for **document outline** if you want to keep an outline beside the source. Workspace symbols and call hierarchies cover the projects indexed by the attached language server.

`nvim .` or `nvim path/to/project` restores the project's source files, positions and splits when a session exists. With no session you get an empty editor; the file tree stays closed. Explicit file arguments open the files you named. `Space pp` lists saved sessions and `Space ps` saves the layout without closing the active panel. Background tab order within each split is not saved. `Space pd` also finds projects in `~/dev` and `~/projects`; set `vim.g.editor_project_dirs` to choose other parent directories.

From a search, **`Ctrl-q` keeps the results** in the quickfix list. Search the palette for **Open quickfix locations** to reopen it, or `chistory`, `colder` and `cnewer` to revisit earlier queries. In the list, `Space q+` expands context and `Space q-` collapses it. `Enter` opens a result, and `Space wv` opens it to the right. `Ctrl-o` and `Ctrl-i` can move between an open result row and its source; otherwise they use Neovim's jump history. Apply edits with **Quickfix: apply edits to source buffers** or `:w` in the list. Save the source buffers separately.

## Edit, run and review

- **Completion:** `Ctrl-n` / `Ctrl-p` select; `Ctrl-y` accepts; `Ctrl-e` dismisses. `Enter` inserts a newline.
- **Code actions:** `Space cr` previews the server's symbol rename. If the change includes a file operation outside the text preview, nothing is applied. `Space cR` requests a direct rename. `Space cf` previews formatting (`Esc` cancels, `Enter` applies to the buffer). `Space co` organizes imports. To extract code, select it and use `Space ce`, or press Space twice and search **extract method**. The available refactorings come from the language server.
- **Git:** `Space gg` opens repository changes, `Space gD` shows the index, `Space gd` opens the current file diff, and `Space gl` opens file history. Press `Space we` to show the change tree. In ordinary source files, `Space gN` / `Space gn` go to the previous / next hunk. `Space gs` stages a hunk. In a source window `Space gS` stages the buffer; in the change tree it stages or unstages the file on disk.
- **Tasks:** `Space tp` lists project tasks; they run without opening the task list. Use `Space th` for history and output. Add a `problemMatcher` to `.vscode/tasks.json` if you want failure locations available after a build.
- **Tests:** `Space tt` runs the test at the cursor. Depending on the backend, `Space ta` runs the current language's Neotest suite, IntelliJ module tests, or a project test task. Neotest and JDT failure reports notify you while preserving focus. Search the palette for **failed tests** to view Neotest and JVM failures together; `Space tN` / `Space tn` navigate the same result set. `Space tL` uses the global last-test record and its original backend. `Space to` follows the current tab's output route: the Neotest output panel by default, task history for project tasks, REPL for JDT, or the shared IntelliJ build log.
- **Debug:** `Space db` toggles a breakpoint and `Space ds` starts or continues. During a session use `Space df` for the call stack, `Space dv` for variables and `Space dt` to stop. When paused, `Space dn` steps over, `Space di` steps into and `Space dO` steps out. These session keys are released when debugging ends. Search for **Debug console** to see IntelliJ Run output. Hiding a panel keeps its process running.
- **Terminal:** press `Space` followed by the backtick key to toggle a shell in the project directory. In a terminal, `Ctrl-\` followed by `Ctrl-n` returns to Normal mode.

To revisit a notification, search the command palette for `messages`.

```json
{
  "version": "2.0.0",
  "tasks": [
    { "label": "Go: test project", "type": "process", "command": "go", "args": ["test", "./..."], "group": "test", "problemMatcher": "$go" }
  ]
}
```

## Set up a machine

On macOS, install Xcode Command Line Tools first if you lack a C compiler.

For Neovim alone, check out the repository at `~/.dotfiles` and run this as your regular user:

```sh
bash ~/.dotfiles/script/.script/bin/dotfile install nvim
```

This installs any missing tools (Neovim 0.12+, Git, ripgrep `rg`, `fd` or `fdfind`, GNU Stow, tree-sitter CLI >=0.26.1, a C compiler, `curl` and `tar`), links only the Neovim configuration, installs missing plugins and runs diagnostics. The full `dev` installer uses the same plugin initialization after linking the dotfiles. The `server` profile skips that step.

If `dotfile` is not on your PATH, use `bash ~/.dotfiles/script/.script/bin/dotfile` in its place below.

- `dotfile install nvim` installs missing plugins and checks the result. Retry after fixing dependencies or connectivity.
- `dotfile doctor nvim` checks configuration links, tools and plugin revisions, then starts an isolated Neovim session to check Java/Kotlin backend discovery and IntelliJ plugin setup. The IntelliJ server is optional. Required failures yield a nonzero exit code.
- After pulling repository changes, use `dotfile sync nvim` to match `editor-lock.json`. Save local plugin edits first.

New installs fetch only the pinned revision with a shallow fetch. For transient transfer errors, install and sync retry after 1, 2 and 4 seconds using HTTP/1.1 for that Git command only. TLS verification stays enabled. Failed plugins are listed at the end and the command exits with a nonzero status. Fix the reported issues and rerun the same command to keep the successful installs.

All three commands run headlessly. Inside Neovim, you can also press Space twice and choose **Install editor plugins**, then restart.

First installation checks out the lazy.nvim revision pinned in `editor-lock.json`. After installing a language server with Mason, run `:EditorSwitchLanguageServer` in a source file and select the sole backend to retry activation.

Install language servers and syntax parsers as needed. Use `:Mason` for language servers and `:TSInstall` for parsers (for example, `:TSInstall go python java kotlin`). Compiler, test runner and debugger output is shown in the language of the underlying tool.

For Java, the `nvim-jdtls` plugin connects to Eclipse JDT LS. Use `:MasonInstall jdtls` to install the server, then choose **Java → JDT LS → Global default**. Kotlin has its own preference. IntelliJ Server can serve both languages; use `:IntellijServerInstall` to install it and `:IntellijServerLicense` to manage its license. For diagnostics use `:checkhealth editor` or `:checkhealth vim.lsp`.

To pin the JVM that runs JDT LS, set `vim.g.editor_jdtls_java` to the absolute path of its `bin/java`. By default the editor searches user and system JDKs in the macOS JavaVirtualMachines directories, SDKMAN (`~/.sdkman/candidates/java`), and `/usr/lib/jvm`. For JDT LS 1.63 it prefers Java 25, then the next higher installed major version. This choice applies only to the language server; the shell and project build keep their own Java settings.

Project analysis has its own JDK mapping. At JDT LS startup the editor looks from the build root up to the Git worktree root for the nearest `.sdkmanrc` with a `java=` declaration. It registers the installed JDK using its actual Java version (for example, `8.0.504-amzn` as `JavaSE-1.8`). A missing candidate produces a startup error naming the version and file. With no declaration, a valid inherited `JAVA_HOME` supplies the mapping; otherwise JDT LS uses its defaults. Maven and Gradle import each module's build model, compiler level and toolchain. Restart Neovim after changing `.sdkmanrc`.
