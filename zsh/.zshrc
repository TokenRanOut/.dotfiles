typeset -gaU path fpath

has_command() {
  # Resolve only this name instead of populating the entire command table.
  builtin hash "$1" 2>/dev/null
}

add_path() {
  local dir result=0

  for dir in "$@"; do
    if [[ -d "$dir" ]]; then
      path=("$dir" "${path[@]}")
    else
      result=1
    fi
  done

  return "$result"
}

add_fpath() {
  local dir result=0

  for dir in "$@"; do
    if [[ -d "$dir" ]]; then
      fpath=("$dir" "${fpath[@]}")
    else
      result=1
    fi
  done

  return "$result"
}

# Only cache shell code that is independent of the session and working directory.
cached_init() {
  local bin=$1 cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/init"
  local cache="$cache_dir/${bin:t}.zsh" signature="${(j: :)@}" header
  if [[ -s $cache && $cache -nt $bin ]] &&
     [[ ${bin:t} != sheldon || ( -f ~/.sheldon/plugins.lock &&
        $cache -nt ~/.sheldon/plugins.lock && $cache -nt ~/.sheldon/plugins.toml ) ]] &&
     IFS= read -r header < "$cache" && [[ $header == "# $signature" ]]; then
    REPLY=$(<"$cache")
    return
  fi

  REPLY=$("$@") || return
  # The generated code is usable even if the cache directory is read-only.
  (
    umask 077
    zmodload -F zsh/files b:zf_mkdir b:zf_mv
    [[ -d $cache_dir ]] || zf_mkdir -p "$cache_dir" || exit 1
    print -r -- "# $signature"$'\n'"$REPLY" >| "$cache.$$" &&
      zf_mv -f "$cache.$$" "$cache"
  )
  return 0
}

# source all .zshrc files in .zshrc.d directory
zsh_rc_dir="$HOME/.zshrc.d"
for rc_file in "$zsh_rc_dir"/*.zshrc(N); do
  source "$rc_file"
done

(( $+functions[_finish_fnm_init] )) && _finish_fnm_init

# Added by Antigravity CLI installer
export PATH="$HOME/.local/bin:$PATH"
