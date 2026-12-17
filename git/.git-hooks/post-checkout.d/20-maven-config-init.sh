#!/usr/bin/env bash

set -euo pipefail

git_at() (
  unset $(git rev-parse --local-env-vars)
  git -C "$@"
)

link_config() {
  local root="$1" source="$2" name="$3"
  local target="$root/.mvn/$name"

  if [[ -e "$target" || -L "$target" ]] \
    || git_at "$root" ls-files --error-unmatch -- ".mvn/$name" >/dev/null 2>&1; then
    return 0
  fi
  [[ -f "$source" ]] || return 0
  mkdir -p "$root/.mvn"
  ln -s "$source" "$target"
}

worktree_root=$(git rev-parse --show-toplevel)
[[ -f "$worktree_root/pom.xml" ]] || exit 0

main_worktree=''
while IFS= read -r line; do
  case "$line" in
    "worktree "*) main_worktree="${line#worktree }"; break ;;
  esac
done < <(git worktree list --porcelain)
[[ -n "$main_worktree" && -f "$main_worktree/pom.xml" ]] || exit 0

parent=$(dirname "$main_worktree")
if [[ -f "$parent/maven.config" && -f "$parent/settings.xml" ]]; then
  for name in maven.config settings.xml; do
    link_config "$main_worktree" "$parent/$name" "$name"
  done
fi

if [[ "$worktree_root" != "$main_worktree" ]]; then
  for name in maven.config settings.xml; do
    link_config "$worktree_root" "$main_worktree/.mvn/$name" "$name"
  done
fi
