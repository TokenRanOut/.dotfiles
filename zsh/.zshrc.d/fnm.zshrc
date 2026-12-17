has_command fnm || return 0

# Generate a private multishell while Sheldon loads. Join before the first prompt.
exec {_fnm_env_fd}< <(fnm env --use-on-cd --shell zsh)
_finish_fnm_init() {
    unfunction _finish_fnm_init
    source /dev/fd/$_fnm_env_fd
    exec {_fnm_env_fd}<&-
    unset _fnm_env_fd
}
