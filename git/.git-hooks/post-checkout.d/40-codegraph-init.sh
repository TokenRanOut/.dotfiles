#!/usr/bin/env bash

set -euo pipefail

find_codegraph() {
  local candidate

  candidate=$(command -v codegraph 2>/dev/null || true)
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    printf '%s\n' "$candidate"
    return
  fi

  for candidate in \
    "${HOME:-}/.local/bin/codegraph" \
    /opt/homebrew/bin/codegraph \
    /usr/local/bin/codegraph \
    "${FNM_DIR:-${XDG_DATA_HOME:-${HOME:-}/.local/share}/fnm}/aliases/default/bin/codegraph" \
    "${HOME:-}/Library/Application Support/fnm/aliases/default/bin/codegraph"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done
}

initialize_codegraph() {
  local codegraph_bin git_dir lock_file log_file

  codegraph_bin=$(find_codegraph || true)
  [[ -n "$codegraph_bin" ]] || return 0
  [[ -f "$worktree_root/.codegraph/codegraph.db" ]] && return 0

  git_dir=$(git rev-parse --absolute-git-dir)
  lock_file="$git_dir/codegraph-init.lockfile"
  log_file="$git_dir/codegraph-init.log"

  nohup /usr/bin/perl -MFcntl=:flock,F_SETFD -e '
    use strict;
    use warnings;

    my ($codegraph, $worktree, $lock_file, $log_file) = @ARGV;
    open my $lock, ">>", $lock_file or die "$lock_file: $!";
    flock($lock, LOCK_EX | LOCK_NB) or exit 0;
    exit 0 if -f "$worktree/.codegraph/codegraph.db";

    open STDOUT, ">", $log_file or die "$log_file: $!";
    open STDERR, ">&", \*STDOUT or die "$log_file: $!";

    # Keep the lock open across exec so CodeGraph holds it until it exits.
    fcntl($lock, F_SETFD, 0) or die "$lock_file: $!";
    exec {$codegraph} $codegraph, "init", $worktree or die "$codegraph: $!";
  ' "$codegraph_bin" "$worktree_root" "$lock_file" "$log_file" \
    </dev/null >/dev/null 2>&1 &
}

worktree_root=$(git rev-parse --show-toplevel)
main_worktree=''
while IFS= read -r line; do
  case "$line" in
    "worktree "*) main_worktree="${line#worktree }"; break ;;
  esac
done < <(git worktree list --porcelain)
[[ -n "$main_worktree" && "$worktree_root" != "$main_worktree" ]] || exit 0

initialize_codegraph
