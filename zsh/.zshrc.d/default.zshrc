export TERM=xterm-256color
export EDITOR=nvim
add_path "$HOME/.script/bin"
add_path "$HOME/.local/bin"
add_path "$HOME/bin"
add_path "$HOME"/Library/Python/*/bin(N)
add_path "/usr/local/bin"
add_path "/opt/homebrew/bin"

# Match the completion path OrbStack adds in .zprofile so alternating login
# and non-login shells can reuse the same Oh My Zsh completion dump.
[[ -d "$HOME/.orbstack/shell/completions/zsh" ]] && fpath+=("$HOME/.orbstack/shell/completions/zsh")
