#!/usr/bin/env bash

set -euo pipefail

link_agents_file() {
  local source_file="$main_worktree/AGENTS.md"
  local target_file="$worktree_root/AGENTS.md"

  # Do not replace repository-owned or worktree-specific instructions.
  if git ls-files --error-unmatch -- AGENTS.md >/dev/null 2>&1 \
    || [[ -e "$target_file" || -L "$target_file" ]] \
    || [[ ! -f "$source_file" ]]; then
    return
  fi

  ln -s "$source_file" "$target_file"
}

worktree_root=$(git rev-parse --show-toplevel)
main_worktree=''
while IFS= read -r line; do
  case "$line" in
    "worktree "*) main_worktree="${line#worktree }"; break ;;
  esac
done < <(git worktree list --porcelain)
[[ -n "$main_worktree" && "$worktree_root" != "$main_worktree" ]] || exit 0

link_agents_file
