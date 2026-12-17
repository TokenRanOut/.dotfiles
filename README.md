# Usage

Install for dev machine:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- dev
```

Install for server machine:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- server
```

## Local Git settings

Keep machine-specific `includeIf` rules in `git/.gitconfig.local`. Put your GitHub `[user]` settings and optional `[commit]` signing settings in `git/.gitconfig-github.local`. Both files are ignored. Run `dotfile stow` after creating them.

## Neovim

Open a project with `nvim .`. Press `Space Space` for the command palette; search in English or Chinese for an action, theme or interface language. Use `Space /` to search project code and `gd` to jump to a definition. [English guide](config/.config/nvim/doc/editor-guide.md) · [中文指南](config/.config/nvim/doc/editor-guide.zh-CN.md)
