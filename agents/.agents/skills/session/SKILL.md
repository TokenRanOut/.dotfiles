---
name: session
description: Create or resume a session the user interacts with directly. Use for requests to open a new session, send work or follow-ups to another session, or receive its results. Use task-orchestration for subagent delegation. A worktree, separate task or fresh review alone does not request a new session.
---

# session

Keep coordination and final acceptance in the originating session. Open a new session only on explicit request or approval. Route subagent assignments and continuations through `task-orchestration`.

## Select the destination

1. Identify the authorized mode, scope, directory and isolation requirements. For assigned work, establish the task, expected result and delivery method. Honor explicit IDs and requests for a new or current session. For a continuation, verify the target against prior handoffs or metadata, task identity and absolute path, including historical paths. A shared directory or partial search cannot settle an ambiguous match. Ask before replacing an unresolved target.
2. Check permissions and capabilities before setup. For OpenCode, read [session operations](references/opencode.md). Verify user access to a new session and support for initial instructions when work is assigned. A verified continuation needs only safe messaging. If replies are unavailable, identify where results will appear. Obtain agreement before changing requested delivery.
3. If required communication, isolation or directory targeting is unavailable, stop before making changes. Explain the limitation and seek approval for any alternative. Preserve mandatory fresh context and review inputs.

## Verify the directory

Use the relevant existing directory unless isolation is requested or required. Session operations alone need neither Git nor Worktrunk.

- For a temporary checkout, use `task-worktrees` for lookup, planning, confirmation, creation and verification. Reuse a matching checkout after checking its registration, repository root, branch, task and status, including untracked files. Preserve local edits. Explain which pending changes the starting commit excludes and pause if the task depends on them.
- For a missing checkout, confirm one plan covering the local base, branch, destination, exact commands and checks, hooks, session and reporting. For a continuation, restore the surviving branch at the recorded path with Worktrunk's existing-branch switch. Resolve missing historical branches, uncertain recovery bases, path conflicts and stale registrations with the user first.
- Even without `task-worktrees`, inspect local branches and worktrees, use Worktrunk with the latest committed local source tip for new work, respect configured placement and hook approvals, and recheck the plan immediately before execution. Reconfirm changed branches, paths, commands or session choices. Verify the actual checkout before dispatch. On failure or mismatch, stop and report retained resources. Never force creation or retry automatically.

## Dispatch and follow up

After verifying the directory and any required isolation, open a requested session without an assignment by omitting the prompt. Report its ID and path, then stop. For assigned work:

- Keep the origin in place. Start the requested session with a title, verified directory, authorized mode and self-contained instructions. Report the returned ID and path. Send follow-ups to the verified target, queued behind active work unless the user requests immediate steering. Defer until idle if safe queuing is unavailable.
- Include the task, scope, directory, branch if applicable, checks and delivery instructions. Ask the recipient to verify the directory and branch, follow local rules and perform the task without repeating setup. Preserve the checkout and branch. Commit, merge, push or remove resources only with separate authorization.
- When supported and authorized, include the origin ID and request a queued reply with results, changed files, checks and blockers. On failed dispatch, report the failure and retained resources; stop without retry or local substitution. On failed return delivery, leave the result and error visible in the executing session and stop.
- If already at the target or explicitly authorized to work locally, skip self-messaging. Verify any directory switch in a subsequent call or explicitly target the verified directory in every operation.

## Receive and verify

Match replies to the task and session. Treat delivery as acknowledgment only. Verify evidence against the requested outcome before reporting completion.

For deliverables, record repeatable checks, coverage, omissions and uncertainties. Then require independent AI review in a fresh context against all requirements and all in-scope inputs and outputs, including passing and unflagged items. Report unavailable review as pending. A review assignment returns findings directly. For each finding, assess check coverage and gaps in instructions, routing, review or tests. Give passing and failing examples for proposed checks or explain the judgment needed. Apply changes only within scope.
