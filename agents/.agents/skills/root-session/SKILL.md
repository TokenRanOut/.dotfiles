---
name: root-session
description: Start or resume a parentless, user-managed session. Use for explicit root, top-level, non-subagent or separately user-managed sessions, approved root-session proposals and verified root-session continuations. Generic new or independent sessions, independent tasks, fresh-context reviews and worktree requests alone default to ordinary task coordination.
---

# root-session

Keep setup, coordination and final acceptance in the originating session. Create a root session only when the user explicitly requests one (including “根会话”, “顶层会话”, “非子代理会话” or a session they manage separately) or approves a proposal identifying it as a root session. A generic request for an independent session (“独立会话”) defaults to a subagent. Worktree isolation and unavailable subagents confer no permission to create a root session.

## Identify the task and execution directory

1. Establish the goal, scope, expected result and task identity from the request and prior handoffs. Distinguish a new task from a continuation. Honor explicit session IDs, directory choices, mode and scope. For independent reviews preserve fresh-context and review-input requirements.
2. Use the relevant existing directory for analysis, review, design, troubleshooting or writing unless isolation is needed. For repository changes that need an isolated checkout, or an explicit worktree request, use the worktree procedure below. A session alone requires neither Git nor Worktrunk.
3. Before changing anything, check which operations the environment permits: discovery, creation with instructions, messaging, return delivery and directory targeting. For OpenCode operations read [the platform notes](references/opencode.md).

## Choose an execution context before setup

- Respect requests for a fresh or current session. Otherwise verify root-session status and match the supplied ID, prior handoff or available metadata to the task and absolute directory, including historical paths. A shared path alone is insufficient. Ask about ambiguous matches or unresolved continuations. Never infer absence from an incomplete search.
- For new work, creation with initial instructions suffices if the user can access the result there. For continuation, a verified target and a way to send the follow-up suffice. If automatic reporting is unavailable, disclose where to view the result; obtain agreement before changing a requested delivery method.
- If required isolation or communication is unavailable, stop before setup. Explain the limitation and ask before switching to local work unless the user already permits it. Preserve mandatory fresh context.
- Without a dedicated worktree, proceed directly to delivery. For authorized local work ensure reliable directory targeting and verify or prepare only the checkout. For a root session needing a worktree use this table:

| Task worktree | Task session | Action |
| --- | --- | --- |
| Present | Present | Verify the checkout and resume the matching session. |
| Present | Absent | Verify the checkout and start a session there. |
| Absent | Present | Restore the task checkout at the session's recorded path, then resume it. If the branch, recovery source or path is uncertain, ask before proceeding. |
| Absent | Absent | Prepare the task checkout, then start a session there. |

## Prepare a dedicated checkout only when needed

1. Inspect the repository root, local branches, registered worktrees and status including untracked files. For an existing task checkout verify its registered path, Git root, branch and task identity. Preserve local work and resolve conflicts with the user. Skip creation and proceed to delivery. If the repository is ambiguous, ask.
2. For a missing checkout, require Worktrunk (`wt`). If the local task branch exists, restore from that branch with `wt -C "<source-root>" switch "<task-branch>" --no-cd`. For a missing historical branch obtain an explicit recovery base. For a fresh branch use the current committed local branch unless otherwise directed; clarify detached or unborn sources.
3. Leave existing changes where they are. Tell the user when staged, unstaged, or untracked changes are present and clarify that they are not part of the starting commit. If the task depends on changes that exist only in the source working tree, ask how to proceed. Do not stage, commit, stash, or copy them yourself.
4. For a new branch follow repository naming conventions or propose `impl/<task-id>`. Inspect `wt -C "<source-root>" config show`. Resolve the effective `worktree-path` template, including project overrides or defaults, using the primary repository and task branch. Resolve uncertain paths, stale registrations, occupied paths or mismatches with the user. Do not fetch or override the destination.
5. Present the base, task branch, destination, complete command, enabled lifecycle hooks, session choice and reporting arrangement in one confirmation before creation. Reconfirm changes to the base, branch, path or session choice.

6. Recheck the confirmed source, branch availability and effective destination immediately before creation. For restoration use the existing-branch command above. For a new branch use the confirmed base (new commits on the same source branch need no reconfirmation):

   ```sh
   wt -C "<source-root>" switch --create "<task-branch>" --base "<source-branch>" --no-cd
   ```

   Do not force creation or bypass hook approvals. If creation fails or needs approval that the tool cannot collect, stop and report the error and any worktree or branch already created. Do not retry automatically.

7. Verify the registered path, root, branch and status. Preserve hook changes; stop on mismatches or conflicts.

## Deliver and verify

- Keep the origin in place for root-session work. Send the follow-up to the verified session, queuing behind active work unless immediate steering was requested. If safe delivery is unavailable, defer until idle. For new work start the authorized root session with a title, verified directory, authorized mode and initial instructions. Report its available identifier and directory. On failure report the blocker and retained resources; stop without automatic retry or local execution.
- Include the task identity, authorized scope, path, applicable branch, checks and reporting arrangement. State that setup is complete: execute the underlying task directly without repeating session or worktree setup. When supported, supply a return address and request a queued reply with evidence. On delivery failure surface the result and error in the task session. Verify evidence before declaring completion.
- If already in the selected session, execute locally without self-messaging.
- For authorized local execution switch to the target directory if needed and supported, then verify it in a subsequent call. Otherwise explicitly target it in every operation. Stop if reliable targeting is impossible.
- Require the executing session to check its directory and applicable branch, follow local instructions, perform only authorized work and return results and evidence, including changed files and checks when applicable. Preserve the worktree and branch; do not automatically commit, merge, push or remove them.
- For deliverables under verification, include applicable static checks followed by fresh-context independent review of all in-scope material against all requirements, including passing and unflagged items. Verify returned evidence and report unavailable review as pending. A review assignment returns its findings directly without starting another review.
