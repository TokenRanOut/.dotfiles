if has_command wt; then
    cached_init "$commands[wt]" config shell init zsh && eval "$REPLY"
    unset REPLY
fi
