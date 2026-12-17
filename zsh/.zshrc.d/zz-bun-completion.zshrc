# Load after Sheldon so Bun reuses Oh My Zsh's compinit.
[[ -s "$BUN_INSTALL/_bun" ]] && load_when_idle source "$BUN_INSTALL/_bun"
