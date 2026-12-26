# Usage

Install for dev machine:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- dev
```

Install for server machine:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- server
```

## Sync dotfiles

The full installer runs `dotfile stow` automatically. To link all packages from a manual checkout or migrate existing directory symlinks, run `bash ~/.dotfiles/script/.script/bin/dotfile stow` with GNU Stow installed. This creates real directories, links individual files, and installs `~/.stowrc` so manual Stow commands also disable directory folding for all packages. For Neovim alone, follow the [Neovim instructions](#neovim) instead.

Run `dotfile link` (alias: `dotfile stow`) after adding, removing, or renaming files. `dotfile update` pulls with `--ff-only` and re-links after a successful pull.

### Windows: Skills only

Enable Developer Mode for symbolic links and check that your PowerShell execution policy permits local scripts. From the checkout root in PowerShell 7.2+, run once:

```powershell
.\script\.script\bin\dotfile.ps1 init
```

This adds the checkout's command directory to the current session and user `PATH`, then links files from `agents/.agents/skills` into `%USERPROFILE%\.agents\skills`. Keep the checkout in place. Sign out and back in if other terminals still use the old `PATH`.

Run `dotfile link` (or `dotfile stow`) from any directory to add missing links. Existing local files are preserved and conflicts are reported. Remove obsolete links manually after upstream deletions or renames. `dotfile update` requires Git and runs `git pull --ff-only` in the checkout before linking.

## Local Git settings

Keep machine-specific `includeIf` rules in `git/.gitconfig.local`. Put your GitHub `[user]` settings and optional `[commit]` signing settings in `git/.gitconfig-github.local`. Both files are ignored. Run `dotfile stow` after creating them.

## Neovim

On macOS, install Xcode Command Line Tools first if you lack a C compiler.

For Neovim alone, check out the repository at `~/.dotfiles` and run this as your regular user:

```sh
bash ~/.dotfiles/script/.script/bin/dotfile install nvim
```

This installs any missing tools (Neovim 0.12+, Git, ripgrep `rg`, `fd` or `fdfind`, GNU Stow, tree-sitter CLI >=0.26.1, a C compiler, `curl` and `tar`), links only the Neovim configuration, installs missing plugins and runs diagnostics. The full `dev` installer uses the same plugin initialization after linking the dotfiles. The `server` profile skips that step.

On Linux x86-64 and ARM64, if the CLI is missing or too old, the installer verifies the SHA-256 digest of the official v0.27.3 binary and installs it under `~/.local/bin`. Keep that directory first on your PATH. If a CLI already exists at that path, upgrade it manually.

If `dotfile` is not on your PATH, use `bash ~/.dotfiles/script/.script/bin/dotfile` in its place below.

| Command | Purpose |
| --- | --- |
| `dotfile install nvim` | Install required tools, link the Neovim configuration, install missing plugins from `editor-lock.json` and check the result. Rerun after fixing a dependency or connection issue. |
| `dotfile doctor nvim` | Check configuration links, required tools and plugin revisions, then test startup and IntelliJ plugin setup in an isolated session. |
| `dotfile sync nvim` | Align plugins with the checked-out lockfile after pulling repository changes. Save local plugin edits first. |

These commands run without a UI. Language servers, debuggers and parsers are optional; use `:Mason` and `:TSInstall` for the languages you work with.

Open a project with `nvim .`. Press `Space Space` for the command palette; search in English or Chinese for an action, theme or interface language. Use `Space /` to search project code and `gd` to jump to a definition. [English guide](config/.config/nvim/doc/editor-guide.md) · [中文指南](config/.config/nvim/doc/editor-guide.zh-CN.md)
