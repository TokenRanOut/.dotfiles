---
name: task-worktrees
description: Create one or more temporary task worktrees from local branches, locate them, complete tasks by merging back, or abandon them with Worktrunk. Exclude long-lived project, iteration or requirement worktree setup, ordinary branch operations and general cleanup.
---

# task-worktrees

Use Worktrunk (`wt`, commands based on 0.82.0) and Git for local inspection and verification. On native Windows prefer `git-wt` in place of `wt` (Windows Terminal may own `wt`). Verify the executable and required options with installed help. If unsupported, report the limitation and stop. Pass each substituted path or branch as one literal argument in the host shell. Stay local: never fetch, pull or push. Preserve hook approvals; never bypass hooks or approve prompts on the user's behalf.

## Identify and plan

1. Run `wt -C <repo> --config-set list.full=false list --branches --format=json`. Match full local branch names to actual worktree paths. Distinguish a branch without a checkout from a missing branch. Keep no separate registry.
2. Name each task `<source>@task-<task-id>`. Preserve the entire source name and use English kebab-case for the ID. Reserve `@task-` for task boundaries. Split at the **last** delimiter: `release/v2@task-api@task-fix-cache` returns to `release/v2@task-api`. Resolve ambiguity with the user before acting.
3. For queries, report the repository, task, direct source, paths, tips and requested status read-only. For creation, completion or abandonment, first show the full ordered plan for every item: repository, branches, paths or configured placement, current tips, effects, losses and exact commands including checks. **Wait for explicit confirmation of that plan before any mutation.** Reconfirm changed scope, commands or losses.

## Create

Use any existing local source branch, including another task. Start from its latest committed tip even when its checkout is dirty or absent. Leave pending changes in place. Let Worktrunk choose the directory. Run once per approved task:

`wt -C <repo> switch --create <task> --base <source> --no-cd`

Re-list to verify the new branch, starting commit and actual path, including any partial creation after a hook failure.

## Complete

Complete only explicitly requested tasks. Trace direct-source dependencies and show the execution order in the plan. Serialize related tasks deepest first, even when an ancestor is listed first. Never add an unrequested intermediate task or skip over its branch as a merge target.

Target the direct source explicitly. Use its worktree as `<context>` when checked out; otherwise use a surviving repository context with the same explicit local target. Never create or switch a source checkout. Preserve source edits.

Include removal of the local task branch in the completion plan. Show the conditional command `git -C <context> branch -d -- <task>` and its checks below **before confirmation**. Use the same approved context throughout. If an earlier plan omitted this command, obtain confirmation of the revised cleanup plan before using it.

Inspect `git -C <task-path> status --porcelain=v1 --untracked-files=all` when planning and immediately before each merge. Pause on staged, unstaged or untracked changes. Leave them untouched.

Immediately before each merge, compare the task tip with its approved tip. Advance the expected tip only for a verified transition from that expected tip to the post-merge tip produced by an earlier child merge in the approved plan. For any other change, even with a clean checkout, update the plan and obtain fresh confirmation.

Serialize tasks sharing a source. Refresh the source tip for each task, rebase onto that latest tip and fast-forward only. Override merge defaults explicitly (0.82.0 accepts the positive flags even where help lists only their negatives):

`wt -C <context> merge --branch <task> <source> --no-commit --no-squash --rebase --ff --remove`

Stop on conflict, preserve the open rebase and report the task path and conflicting files. Check the merge output and local refs even on failure. Compare the target with the **rebased** tip; use `git -C <repo> merge-base --is-ancestor <old-source-tip> <new-source-tip>` to check ancestry. Ancestry alone cannot prove task integration.

After verifying integration, record the integrated **post-rebase task tip** from merge evidence, not from a later branch lookup. Never repeat the merge to finish cleanup.

1. Check background removal through its final result or removal log. Re-list from `<context>` and check the filesystem. Require successful removal and absence of both the task worktree registration and directory before attempting branch cleanup.
2. Inspect the exact local ref with `git -C <context> show-ref --verify --quiet refs/heads/<task>`. Skip deletion if already absent. Distinguish lookup errors from confirmed absence.
3. If retained, immediately before deletion read `git -C <context> rev-parse --verify refs/heads/<task>` and require the recorded post-rebase tip. Require `git -C <context> merge-base --is-ancestor <current-task-tip> refs/heads/<source>` to succeed against the current direct source, even without a source checkout. Neither context HEAD nor the task upstream proves this. Only then run the approved `git -C <context> branch -d -- <task>` once. Never force deletion.
4. Recheck the exact local ref after deletion. Report completion only when integration is verified and the registration, directory and local task branch are all gone. On pending removal, a moved tip, failed or uncertain checks, refused deletion or any remainder after integration, stop and report **merged, cleanup incomplete** with the reason and remaining state.

## Abandon

Inspect task status and commits unique to the task relative to its direct source. Record the exact path, branch and tip, and a content-sensitive snapshot of what would be lost (including staged, unstaged, untracked and ignored files at risk). Disclose the losses and obtain confirmation to remove **both** the named worktree and local task branch without merging.

Plan `wt -C <repo> remove --delete-branch --foreground <task>` from a surviving checkout. Always specify both flags: `--force-delete` alone conflicts with `[remove] delete-branch = false`. Add `--force-delete` only when Worktrunk considers the branch unmerged against its **default branch** integration target, not the task's direct source. For example, integration into `dev` alone does not suffice when `main` is the default and still lacks the changes. Add `--force` only for a dirty worktree.

Immediately before each removal, compare the current path, branch, tip and loss snapshot with the confirmed plan. Compare file contents or digests, not just names and status. If anything changed, stop, show the revised plan and obtain fresh confirmation before proceeding. Verify removal of the registration, directory and local branch. Report any remainder without escalating force or expanding scope.

## Verification and review

Report per-item evidence, skipped checks, failures and uncertainties. After deterministic checks, require independent AI review in a fresh context of all applicable requirements, inputs, plans, approvals, commands and results, including passing and unflagged items. Mark unavailable review pending. For each finding, assess existing checks and gaps in routing, instructions, review and tests. Propose a repeatable check with passing and failing examples or explain the judgment needed. Apply improvements only within authorization.
