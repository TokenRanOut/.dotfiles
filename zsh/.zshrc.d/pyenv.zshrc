add_path "${PYENV_ROOT:-$HOME/.pyenv}/bin"
if has_command pyenv && [[ -z ${VIRTUAL_ENV:-} ]]; then
    export PYENV_ROOT="${PYENV_ROOT:-$HOME/.pyenv}"
    export PYENV_SHELL=zsh

    # Load shell commands in the calling shell, not in a hook's command substitution.
    _pyenv_init() {
        unfunction pyenv _pyenv_init
        eval "$(command pyenv init - --no-rehash zsh)"
    }

    pyenv() {
        _pyenv_init
        pyenv "$@"
    }

    # Rehash creates and removes a lock in shims, updating its directory mtime.
    for pyenv_dir in "$PYENV_ROOT"/versions "$PYENV_ROOT"/versions/*/bin(N) "${commands[pyenv]}"; do
        if [[ ! -d "$PYENV_ROOT/shims" || "$pyenv_dir" -nt "$PYENV_ROOT/shims" ]]; then
            command pyenv rehash
            break
        fi
    done
    unset pyenv_dir
    add_path "$PYENV_ROOT/shims"

    if has_command pyenv-virtualenv-init || [[ -x "$PYENV_ROOT/plugins/pyenv-virtualenv/bin/pyenv-virtualenv-init" ]]; then
        # Hand off to the plugin as soon as the first virtualenv exists.
        _pyenv_wait_for_virtualenv() {
            local ret=$?
            local -a envs=("$PYENV_ROOT"/versions/*/{bin/activate,conda-meta}(N)
                           "$PYENV_ROOT"/versions/*/envs/*/{bin/activate,conda-meta}(N))
            (( $#envs )) || return $ret

            (( $+functions[_pyenv_init] )) && _pyenv_init
            precmd_functions=(${precmd_functions:#_pyenv_wait_for_virtualenv})
            eval "$(command pyenv virtualenv-init - zsh)"
            _pyenv_virtualenv_hook
            return $ret
        }
        typeset -ga precmd_functions
        precmd_functions=(_pyenv_wait_for_virtualenv ${precmd_functions:#_pyenv_wait_for_virtualenv})
    fi
fi
