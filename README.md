# Dotfiles

## Installation

### macOS / Linux

Development machine:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- dev
```

Server:

```shell
curl -sSf https://dotfiles.yejun.me/install.sh | bash -s -- server
```

### Windows

```powershell
irm https://dotfiles.yejun.me/install.ps1 | iex
```

## Update

```shell
dotfile update
```

## Commands

| Command | Description |
|---|---|
| `dotfile update` | Pull and apply the latest changes. |
| `dotfile link` | Apply local changes without pulling. |
