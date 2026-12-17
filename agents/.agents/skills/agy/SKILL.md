---
name: agy
description: >-
  Delegate scoped tasks to the installed agy CLI through the host shell, run them
  in the background, and consume their output directly. Use when the user requests
  agy execution or authorizes delegation to agy. Route installation, configuration,
  and general CLI questions to their respective workflows.
---

# agy

Run `agy` directly through the main agent's existing shell tool using the command
combinations below. Make the task invocation the first CLI action; let its actual
output report executable availability and argument errors. Use the commands here
and the current task authorization as execution inputs. Consult CLI help, official
documentation, or parameter references only when an actual execution error requires
diagnosis. Keep orchestration in the main session and invoke the CLI directly.

## Prepare the task

1. Define the goal, expected deliverable, acceptance criteria, and relevant context.
2. Specify the working directory and relevant files. Include necessary decisions
   and constraints explicitly; agy receives the task prompt as its context.
   Let agy discover and load skills through its normal discovery mechanism.
   Include skill names, paths, or contents only when explicitly requested.
3. State whether the task is read-only or permits edits, listing permitted paths
   and operations. Keep agy within the user's authorization and the main agent's
   current mode and restrictions.
4. Choose a fresh invocation or a continuation tied to a verified conversation ID.
5. Use the permission policy and tool restrictions already established in the task
   context. Ask the user for any missing authorization or required permission
   information. Treat task wording and enforced permissions as separate controls.

## Launch in the background

- Always pass `--print` with the complete task as its value. Use
  `--output-format text` for standalone human-readable results and
  `--output-format json` when conversation metadata is needed for continuation.
- Use the host shell tool's background execution option, such as `background: true`.
  Keep the process under host management.
- Set the shell working directory explicitly. Quote paths and task text safely,
  keeping untrusted task content separate from executable shell syntax.
- Retain the host's job identifier and any output-file references returned at launch.
- Continue independent work while agy runs. Reserve its authorized files for that
  invocation and start dependent steps after its result is available.
- Rely on the host's completion notification. If only the background task remains,
  tell the user that it is still running.
- When managed background execution is unavailable, report the required host
  capability and resolve it before launching.

## Manage conversations

For a fresh invocation, pass the task directly:

```sh
agy --print 'TASK_WITH_CONTEXT_AND_CONSTRAINTS' --output-format text
```

Use this command within the permission scope already established for the task.

For work that will continue, request JSON on the first invocation:

```sh
agy --print 'INITIAL_TASK_WITH_CONTEXT_AND_CONSTRAINTS' --output-format json
```

After completion, parse the JSON envelope, check `status` and any `error`, and read
the task output from `response`. Record `conversation_id` with the task, working
directory, and project when applicable. A verified existing conversation record
can also supply the ID. Resume only that recorded conversation:

```sh
agy --conversation 'CONVERSATION_ID' --print 'FOLLOW_UP_WITH_UPDATED_CONTEXT_AND_CONSTRAINTS' --output-format text
```

Replace the illustrative placeholders before execution. Use explicit conversation
IDs for continuation so concurrent tasks remain correctly associated. When the ID
is unavailable, recover it from a verified record or start a fresh task with
sufficient context.

## Control permissions

- Preserve the permission policy and tool restrictions already established for the
  task. Select mode or tool-restriction overrides only from settings whose effects
  and authorization are already established in the task context.
- For read-only tasks, use the established read-only enforcement boundary.
  Treat task wording, planning mode, and terminal sandboxing as separate from
  enforced file and tool permissions.
- When required authorization or permission information is missing, ask the user
  for that information and resume after the scope is established.
- Use permission expansion or automatic approval only with explicit user
  authorization for that policy and scope. Keep approval failures visible and
  resolve them within the existing authorization.
- Background execution requires a policy compatible with unattended operation.
  When approval blocks execution, report the reason and required decision.

## Read and verify the result

1. On completion, read the host-provided stdout, stderr, and exit status directly.
   Read the saved full output when the host truncates its preview. Keep result
   interpretation in the main session.
2. Treat a nonzero exit status as an execution failure. Inspect reported errors and
   incomplete work even when the exit status is zero; establish success from the
   deliverable and its verification. In JSON output, also require `status` to be
   `SUCCESS` and inspect `error`. Headless permission denials can appear on stderr
   while the process exits zero, so check which requested actions actually completed.
3. Check the requested deliverable against the acceptance criteria. For code edits,
   inspect the actual diff and run the narrowest relevant authorized validation.
4. Report the outcome, relevant evidence, and any blocker or failed verification.
   Distinguish agy's claims from independently verified facts.

## References

- [Official headless-mode documentation](https://antigravity.google/docs/cli/headless/):
  output envelopes, conversation IDs, and permission-denial reporting. Consult
  version-specific documentation when an actual execution error requires diagnosis.
