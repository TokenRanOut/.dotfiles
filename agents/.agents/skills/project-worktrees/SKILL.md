---
name: project-worktrees
description: Prepare Git project worktrees with Worktrunk for iterations, independent requirements within an iteration, or non-iteration development, including bulk setup from a technical design. Classify environment worktrees (dev, test, pre, release) as project worktrees with no environment-specific creation rules. Use task-worktrees instead for isolated tasks based on any local branch and merged back into it. Excludes ordinary branch operations, removal, and cleanup.
---

# project-worktrees

Determine which development directories the user needs. Recommend local branches, base references, and worktrees from the requirements and repository state; create only the confirmed items. Use Worktrunk for worktree creation and let its effective configuration determine new directories.

In all examples, `wt` denotes the verified Worktrunk executable. On native Windows, prefer `git-wt` when installed; `wt` can refer to Windows Terminal. Check command resolution before invoking it. Use the verified executable consistently for configuration, confirmation, and execution.

## Identify the development scope

- Classify environment worktrees such as `dev`, `test`, `pre`, and `release` as project worktrees. This classification defines no environment-specific branch naming, base, or path rules. Do not infer a creation method from an environment name alone. Continue to apply the rules for explicitly identified scenarios, including an explicitly specified production release branch or tag as a hotfix base.
- Distinguish project setup from the task lifecycle by the intended result. A dedicated requirement directory such as `V6.7-order-search` is project setup. For temporary development off any local branch with a merge back into that branch, use `task-worktrees` instead. Reserve `@task-` exclusively for task worktrees. Do not create, merge back, or clean up task worktrees here.
- Prefer `wt` with explicit repository, branch, and applicable base arguments as shown below. Use Git for supporting inspection, fetching, branch-only operations, and verification. Use `question` for user decisions when available, or ask directly and wait for the same explicit choice.
- Prefer requirements, technical designs, and repository information already in the conversation. Proceed to inspection when sufficient; do not require users to resubmit documents or use a fixed argument format. Read technical designs without modifying them.
- For each repository requiring changes, establish which development directories the user needs: iteration, independent requirement, or both, as applicable. List the iteration and requirement separately, and distinguish a branch-only request from a request for a dedicated worktree. Do not substitute one branch or directory for another, or assume both are wanted. A branch used only as a base is not a separate deliverable.
- Reuse decisions already confirmed in the conversation. Ask together only about unresolved choices that would change the deliverables or execution, such as which directory is needed, the version, or the repository. Do not guess project paths. When the requirement is clear but has no identifier, recommend one instead of immediately asking the user to name it.
- Create one worktree for multiple modules in the same Git repository for the same iteration or requirement. Do not create worktrees for referenced projects that need no changes.
- Follow the target workspace and repository instructions when locating projects. When worktree creation is needed, require Worktrunk to be available; if missing, report it and ask the user to install it rather than installing tools or silently falling back to `git worktree add`.

## Branches, directories, and base references

| Development scenario | Branch format | Example | Default base |
|---|---|---|---|
| Iteration development | `<version>` | `V6.7` | Fetched remote default-branch reference |
| Independent requirement within an iteration | `<version>-<requirement-id>` | `V6.7-order-search` | Corresponding version branch, e.g. `V6.7` |
| Non-iteration development, excluding production hotfixes | `<type>-<requirement-id>` | `opt-order-search` | Fetched remote default-branch reference |
| Production hotfix | `hotfix-<requirement-id>` | `hotfix-payment-timeout` | Explicit production release branch or tag |

Use the full iteration version as `<version>`. It starts with an uppercase `V`, as in `V6.7`; the branch templates use that value as supplied. If the input omits the prefix, confirm the full version before planning creation. Match the full branch name exactly, including case, in both local and remote references. A similarly named branch, such as `origin/6.7`, can serve as an alternative base only with explicit approval under the base selection rules below.

Choose the type of non-iteration development from the requirement:

| Type | Purpose |
|---|---|
| `feature` | New functionality |
| `opt` | Functionality, experience, or performance optimization |
| `fix` | Ordinary defect fix |
| `hotfix` | Urgent production fix |
| `refactor` | Code structure changes without changing external behavior |
| `chore` | Build, configuration, and other engineering maintenance |

- Use the term "requirement identifier" consistently. Prefer an existing requirement number or stable team name. Otherwise, recommend an accurate, concise English kebab-case name from the requirement context without unclear abbreviations. A translation or summary of a Chinese title is only a proposal pending confirmation. Iteration branches do not require a requirement identifier.
- Include the proposed identifier in the single pre-execution confirmation. For example, “优化订单搜索” can use `order-search`, producing `opt-order-search` outside an iteration or `V6.7-order-search` within `V6.7`.
- Use Worktrunk's effective `worktree-path`, including project-scoped user settings and the built-in default when unset. Inspect `wt -C "<source-repository>" config show` and the referenced configuration; derive the target path using the confirmed branch and the template's documented variables and filters. Resolve repository variables from the primary repository, not from the name of an arbitrary linked worktree. Use read-only template evaluation where applicable. If the path cannot be determined reliably, ask before creation rather than guessing or creating a worktree to discover it.
- Do not pass `--path`, impose a sibling-directory convention, or modify Worktrunk configuration as part of creation. Recalculate the target path when the branch or effective configuration changes.
- Use the scenario's default base only when the target branch exists neither locally nor remotely. For a new independent requirement branch within an iteration, use the existing local version branch first, then the fetched remote version reference. If the local version branch is also a requested deliverable and will be created in this plan, use it as the requirement base after it is ready. If only the requirement is requested, use an available version reference directly without creating a local version branch or worktree.
- If the required base is missing or ambiguous, ask before proceeding. Use an alternative for an unavailable iteration base only if the user explicitly approved it for the affected repository and deliverable. Do not automatically fall back to the remote default branch or treat an approved alternative as the default for other requirements. Do not assume the remote default branch is the production version for a hotfix.
- Treat the base as the starting point, not the upstream. Track an existing same-named remote branch when creating its local counterpart. Leave a new branch without an upstream when its same-named remote branch does not exist. Do not configure a future upstream, push, or create remote branches.
- Use local branch names, remote branch references, or tags as sources by default. Do not proactively resolve, display, or use commit IDs. Use them only when explicitly requested, and display and verify them as requested.

## Fetch remote information

- After local prechecks and excluding skipped projects, automatically fetch the relevant remotes before presenting the final creation list. Ask when the source is unclear; do not guess remotes or run `fetch --all`.
- Inspect the selected remote's fetch configuration. Use ordinary `fetch` for normal configurations. If refspecs update local branches or settings enable additional behavior such as pruning, explain the actual impact and ask how to proceed. Do not automatically change configuration or add defensive flags.
- Briefly identify the selected remote and explain that fetching updates remote-tracking references. No separate creation confirmation is needed for this step:

```sh
git -C "<source-repository>" fetch "<remote>"
```

- Determine target-branch status and choose the source from the updated remote-tracking references.
- On network, authentication, or fetch failure, report the specific error and use `question` to ask whether to continue with existing local references. If approved, explicitly state that references may be stale and remote branch existence is unconfirmed. Keep asking if the source remains unclear; do not silently fall back. Skip the item if the user declines.
- Do not run `pull`, merge, reset, additional pruning, or additional tag fetching. Do not use fetching to update existing local branches. Ask when a required hotfix base is unavailable.

## Handle existing branches

Choose the creation method in the following order. Use the fetch results for remote branches; use existing local references as a fallback only with explicit approval.

| Target branch state | Local branch action | Worktree action, only if requested |
|---|---|---|
| Exists locally and is not checked out in a worktree | Reuse without changing its commit position or tracking relationship | Create a worktree using that branch |
| Exists locally and is checked out in a worktree | Reuse without changing its commit position or tracking relationship | Report the verified existing worktree as reused; do not create another |
| Absent locally, present remotely under the same name | Create a same-named local tracking branch from the remote branch | Create a worktree for the new branch |
| Absent both locally and remotely | Create a local branch without an upstream from the scenario's default or explicitly approved base | Create a worktree for the new branch |

- Ask when the same branch exists on multiple remotes and the source cannot be uniquely determined.
- Prefer a local branch over a same-named remote branch. Do not merge, update, or reset it automatically. Default bases do not apply to existing branches.
- Prepare the command for the selected method:

```sh
# Use an existing local branch
wt -C "<source-repository>" switch "<existing-local-branch>" --no-cd

# Create a tracking local branch from the same-named remote branch
wt -C "<source-repository>" switch --create "<target-branch>" --base "<remote>/<target-branch>" --no-cd

# Create a branch and worktree from the confirmed base when neither local nor remote branch exists
wt -C "<source-repository>" switch --create "<target-branch>" --base "<base-branch-or-tag>" --no-cd

# Create only a local branch tracking an existing same-named remote branch
git -C "<source-repository>" branch --track=direct "<target-branch>" "<remote>/<target-branch>"

# Create only a local branch without upstream tracking
git -C "<source-repository>" branch --no-track "<target-branch>" "<base-branch-or-tag>"
```

- Specify the confirmed remote explicitly in `--base` for a remote-only branch. Worktrunk creates upstream tracking for a same-named remote base; verify it after creation.
- Use `--no-cd` to keep the current session directory unchanged. Do not pass `--no-hooks`; let Worktrunk run configured lifecycle hooks and preserve its approval prompts. Do not add `--yes` to bypass those prompts. If approval requires user interaction unavailable through the execution tool, stop and ask the user how to proceed.

## Recommend and inspect

1. Locate each project's Git root and inspect repository status, existing worktrees, branches, and remote configuration. Do not run `git pull`, `git reset`, deletion, or cleanup operations.
2. Skip repositories with tracked changes or untracked files. Do not stage, commit, discard, or move existing changes.
3. Determine target branches from the naming rules and calculate Worktrunk paths for requested new worktrees. Check existing branches, worktrees, and target directories. Reuse a verified worktree for the requested branch if it satisfies the requested directory; otherwise report the conflict. Do not substitute the primary checkout for a requested dedicated worktree. Treat an occupied target path as a conflict unless it is that verified worktree. Do not overwrite or adopt unrelated directories or use `--clobber`, `--force`, or `-B`.
4. Fetch the relevant remotes for remaining items as described above, then choose each creation method. Record dependencies on requested iteration branches that are not yet local. Use the confirmed source name directly in commands rather than replacing it with a commit ID.

## Confirm creation

1. In a single pre-execution presentation, first summarize each repository's requested iteration and requirement branches and development directories, with separate new and reused counts for local branches and worktrees. Then give the exact paths and full commands, with repository status, fetch results and any fallback, proposed requirement identifiers where applicable, branch status, base and upstream listed separately, dependencies, and any skip reasons. Give actual paths for reused worktrees; do not list a new directory or a `wt` command for branch-only items. State that configured Worktrunk lifecycle hooks will run for worktree creation.
2. Use `question` to offer “执行 / 修改 / 取消” (execute / modify / cancel).
3. For “修改”, adjust the requested base or branch and recalculate the target directory from Worktrunk's effective configuration. If the user requests a different directory, explain the current path rule and ask whether they want a separate Worktrunk configuration change; do not silently add `--path` or change configuration. Repeat prechecks, show the full commands, and confirm again.
4. For “取消”, create no local branches or worktrees. Retain previously fetched objects and references without rolling back the fetch.
5. Only after “执行”, run the displayed commands individually. Recheck the applicable branch status, worktree occupancy, source availability, effective path configuration, and target-directory availability immediately before each command. Stop an item if it differs from the confirmed list, then inspect and reconfirm rather than switching methods automatically. Work serially within a repository: prepare and verify the requested iteration items before creating requirement items that depend on them. Stop dependent items if their confirmed base is not ready; a failed or skipped item does not block unrelated items.

## Verify and deliver

- For each created or reused worktree, locate it with `git worktree list --porcelain` and compare its Git root and current branch with the confirmed path and branch. For a new local branch, verify its starting point matches the confirmed base reference without resolving or displaying commit IDs. Verify the intended upstream, including its absence for a new branch without a same-named remote branch and unchanged tracking for reused local branches. Account for hook-created changes or commits when checking the starting point; report them rather than resetting or discarding them. Report mismatches as verification failures, not successes.
- Compare the confirmed list with the commands and observed results using repeatable checks for names, paths, dependencies, tracking, and counts. Record what each check proves, skipped inputs, and judgments such as whether an identifier captures the requirement.
- After static checks, even if all pass, require independent AI review in a fresh context. Provide all applicable instructions, requests, decisions, plans, commands, and results, including passing and unflagged items and unresolved judgments. Report unavailable review as pending.
- For each finding, assess existing checks, possible deterministic checks, and gaps in instructions, routing, review, or tests. Within authorized scope, add eligible checks with passing and failing cases or record judgment boundaries with regression examples. Report deferred improvements and reasons; do not expand creation permissions.
- Summarize created, reused, skipped, and failed items, with separate counts for local branches and worktrees. List successful branch names, sources, and worktree paths where applicable. Preserve original errors for failures; do not automatically roll back or delete potentially created branches and directories.
- Limit AI-initiated operations to necessary fetching, local branch/worktree creation, and verification. Do not independently install dependencies, copy `.env` or other untracked files, start services, modify business code, or perform database operations. Worktrunk's configured lifecycle hooks remain enabled and may perform initialization; do not duplicate their work with extra commands.
