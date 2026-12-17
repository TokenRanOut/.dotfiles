---
name: impl-in-worktree
description: Use when the user asks to implement a specific change in a separate Git worktree based on the current local branch, especially when multiple sessions are working from that branch. Do not use for ordinary edits in the current directory, iteration or release branch setup, or worktree cleanup.
---

# impl-in-worktree

Create a fresh task branch and worktree from the current local branch's committed `HEAD`, then implement the requested change only in that worktree.

## Inspect and confirm

1. Identify the target repository and inspect its Git root, checked-out branch, status (including untracked files), local branch names, and registered worktrees. If the repository is ambiguous, `HEAD` is detached, or the current branch has no commit, ask the user to clarify before proceeding. Require Worktrunk (`wt`); if it is unavailable, stop and report it.
2. Leave existing changes where they are. Tell the user when staged, unstaged, or untracked changes are present and clarify that they are not part of the starting commit. If the task depends on changes that exist only in the source working tree, ask how to proceed. Do not stage, commit, stash, or copy them yourself.
3. Propose a fresh task branch name using the repository's naming conventions, or `impl/<task-id>` if none apply. Use the Worktrunk path resolution procedure in `create-worktrees`: inspect effective `worktree-path` with `wt config show` and resolve it for the proposed branch using the primary repository. Use only that path procedure; do not use the other skill's baseline, fetch, or branch reuse rules. Stop if the path cannot be determined, and propose a different name if a local branch, registered worktree, or filesystem entry conflicts. Do not fetch to check for remote branches.
4. Present the source branch, task branch, destination path, and complete creation command. Mention that configured Worktrunk lifecycle hooks remain enabled. Ask the user to confirm before creating anything, and repeat confirmation if either branch name or the destination changes.

## Create and implement

1. Immediately before creation, verify the source is still on the confirmed branch and that the task branch name and destination are still available with the effective Worktrunk configuration. Pass the local source branch name so Worktrunk uses its tip at creation. New commits on that branch do not require reconfirmation:

   ```sh
   wt -C "<source-root>" switch --create "<task-branch>" --base "<source-branch>" --no-cd
   ```

   Do not override the destination, force creation, reuse existing worktrees, or bypass hook approvals. If creation fails or needs approval that the tool cannot collect, stop and report the error and any worktree or branch already created. Do not retry automatically.

2. Verify the registered worktree path, its Git root, and checked-out task branch against the confirmed values. Inspect its status for changes made by hooks; preserve them and stop if they conflict with the task or prevent verification. Do not implement in the source directory if verification fails.
3. Move the session to the verified worktree using the session-directory tool when available (in OpenCode, `tools.opencode.session.move`). Verify the new working directory in a subsequent tool call before editing. When no session move tool exists, explicitly target the worktree in every file and shell operation. If the worktree cannot be reliably targeted, stop before making any edits.
4. Follow the new worktree's repository instructions. Implement only the requested change there, run relevant checks there, and report the worktree path, task branch, and verification results. Leave the branch and worktree in place; do not automatically commit, merge, push, or remove them.
