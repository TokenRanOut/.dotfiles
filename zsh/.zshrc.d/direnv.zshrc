has_command direnv || return 0

_init_direnv() {
    local REPLY
    precmd_functions=(${precmd_functions:#_init_direnv})
    cached_init "$commands[direnv]" hook zsh && eval "$REPLY"
    unfunction _init_direnv
}

# Only skip the initial export in a plain interactive session outside a project.
() {
    local dir=$PWD
    if [[ ! -t 0 || ! -o zle || -n $ZSH_EXECUTION_STRING || $dir != ${PWD:A} ||
          -n $DIRENV_DIR || -n $DIRENV_DIFF ]]; then
        _init_direnv
        return
    fi
    while [[ ! -f $dir/.envrc && ! -f $dir/.env ]]; do
        if [[ $dir == / ]]; then
            precmd_functions+=(_init_direnv)
            return
        fi
        dir=${dir:h}
    done
    _init_direnv
}
