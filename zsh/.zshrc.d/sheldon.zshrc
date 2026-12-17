load_when_idle() {
    if [[ -o zle && -t 0 ]] && (( $+functions[zsh-defer] )); then
        # Give the first keystroke priority and avoid rerunning precmd hooks.
        zsh-defer -a +r -t "${_idle_delay:-0}" "$@"
        unset _idle_delay
    else
        "$@"
    fi
}

if has_command sheldon; then
    _idle_delay=0.1
    cached_init "$commands[sheldon]" --config-dir ~/.sheldon --data-dir ~/.sheldon source && eval "$REPLY"
    unset REPLY _idle_delay
fi

_fzf_complete_git() {
  local lbuf=$1 revision path_query
  local -a command_words
  command_words=(${(z)lbuf})

  if [[ $command_words[2] == show && $prefix == *:* ]]; then
    revision=${prefix%%:*}
    path_query=${prefix#*:}
    local prefix=$path_query
    _fzf_complete -- "$lbuf$revision:" < <(
      command git ls-tree -r --name-only "$revision" 2>/dev/null
    )
    return
  fi

  _fzf_path_completion "$prefix" "$lbuf"
}
