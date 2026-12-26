---
name: codexcli
description: >-
  Delegate scoped tasks to the installed Codex CLI through the host shell, run
  them in the background, and read their output directly. Use when the user
  requests Codex execution or authorizes delegation to Codex. Excludes installation,
  configuration, general CLI questions, and tasks without Codex delegation.
---

# codexcli

Run `codex exec` directly through the main agent's shell tool. Keep orchestration
and result handling in the main session. Make the task invocation the first CLI
action. Consult help or documentation only to diagnose an actual execution error.

## Prepare the task

1. Supply a self-contained goal, relevant files and decisions, constraints,
   deliverable, and acceptance criteria. Codex starts independently of the main
   conversation. Let Codex discover and load skills. Pass through the user's
   explicit skill requirements unchanged. Include skill names, paths, or contents
   only when the user requests them.
2. Set the host working directory to the verified project directory. Use
   `--skip-git-repo-check` only for an explicitly authorized non-Git workspace.
3. Specify allowed operations and paths. Preserve the user's authorization,
   current mode, and enforced file and tool restrictions on every turn.
   Apply the permission rules below and resolve missing scope or enforcement
   before launch.

## Launch in the background

- Require managed background execution with completion notifications and
  retrievable output. Report missing capabilities before launching. Use the
  host's background option (e.g. `background: true`); avoid `&` and `nohup`.
- Replace placeholders using safe argument passing or shell-specific quoting.
  The examples use literal strings in POSIX shells and PowerShell. Keep task
  text separate from shell syntax and prevent unintended piped input.
- Retain the host job ID and output references for each invocation. Reserve its
  files and defer dependent steps. Continue independent work until notified;
  avoid polling or sleeping. If only the job remains, report it as running.

## Manage sessions

For an independent task, disable session persistence:

```sh
codex exec --sandbox read-only --ephemeral --json 'TASK_WITH_CONTEXT_AND_CONSTRAINTS'
```

For an explicitly requested continuation, confirm permission to retain the
session before starting the initial task without `--ephemeral`:

```sh
codex exec --sandbox read-only --json 'INITIAL_TASK_WITH_CONTEXT_AND_CONSTRAINTS'
```

Read `thread_id` from the `thread.started` JSONL event. Associate this Codex
session UUID with the task, directory, permissions, and separate host job ID.
Resume only an explicitly requested, verified persistent session after completion:

```sh
codex exec --sandbox read-only resume --json 'THREAD_UUID' 'FOLLOW_UP_WITH_UPDATED_CONTEXT_AND_CONSTRAINTS'
```

Keep the sandbox option before `resume`. Verify the returned thread ID matches.
If the record is ambiguous, missing, or inconsistent, stop and resolve it.
Never substitute `--last`, a host job ID, or a new session for a requested resume.

## Control permissions

- Use `--sandbox read-only` for inspection. For authorized workspace edits,
  substitute `--sandbox workspace-write` only where its write scope is allowed.
  Neither the prompt nor a shell sandbox alone restricts every tool or service.
- Require a policy compatible with unattended execution. Report approval or
  sandbox failures and ask for the necessary decision. Never silently expand
  writable roots, persist trust, enable automatic approvals, or bypass controls.
- Keep secrets and raw logs private. Preserve existing files outside the
  authorized changes.

## Read and verify the result

1. Read the host exit status, stderr, and complete stdout directly, including
   saved output if truncated. Parse JSONL, inspect `error`, `turn.failed`,
   failed items and denials, and read completed `agent_message` items. Require
   exit zero and `turn.completed`; investigate missing events or partial work.
2. Verify the deliverable against the acceptance criteria.
   Inspect actual diffs and new files for edits. Run the narrowest authorized
   deterministic checks and record skipped inputs and limits.
3. After checks, require fresh-context independent AI review of all requirements
   and complete in-scope inputs and outputs, including passing material. Report
   unavailable review as pending. Assess each finding for a repeatable check or
   skill gap; keep improvements within scope.
4. Report evidence, blockers and verification limits. Distinguish Codex's claims
   from verified results.
