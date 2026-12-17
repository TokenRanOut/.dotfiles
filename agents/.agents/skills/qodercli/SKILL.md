---
name: qodercli
description: >-
  Delegate scoped tasks to the installed Qoder CLI through the host shell, run them
  in the background, and consume their output directly. Use when the user requests
  Qoder execution or authorizes delegation to Qoder. Excludes Qoder installation,
  configuration, and tasks that do not call for Qoder delegation.
---

# qodercli

Run `qodercli` directly through the main agent's existing shell tool using the
command combinations below. Make the task invocation the first CLI action; let
its actual output report executable availability and argument errors. Use the
commands here and the current task authorization as execution inputs. Consult CLI
help, official documentation, or parameter references only when an actual execution
error requires diagnosis. Keep orchestration in the main session and invoke the
CLI directly.

## Prepare the task

1. Define the goal, expected deliverable, acceptance criteria, and relevant context.
2. Specify the working directory and relevant files. Include necessary decisions
   and constraints explicitly; do not assume Qoder can see the main conversation.
   Let Qoder discover and load skills as needed. Unless the user explicitly
   asks, do not name skills or provide skill paths in the task prompt, paste
   `SKILL.md` contents into it, or pass `--config-dir` or `--plugin-dir` to
   alter skill discovery. Keep the task's working directory explicit.
3. State whether the task is read-only or permits edits, including permitted paths
   and prohibited actions. Keep Qoder within the user's authorization and the
   main agent's current mode and restrictions.
4. Choose an independent invocation or an explicitly tracked continuing session.
5. Use the permission mode and tool restrictions established by the commands below
   and the current task context. Ask the user for any missing authorization or
   required permission information.

## Launch in the background

- Always pass `--print --output-format text` for non-interactive, readable output.
- Use the host shell tool's background execution option, such as `background: true`.
  Do not append `&`, use `nohup`, or otherwise detach the process from host management.
- Set the shell working directory explicitly. Quote paths and task text safely;
  do not interpolate untrusted text into executable shell syntax.
- Retain the host's job identifier and any output-file references returned at launch.
- Continue independent work while Qoder runs. Do not concurrently edit files that
  Qoder is authorized to change or start steps that depend on its unfinished result.
- Rely on the host's completion notification rather than polling or sleeping.
  If no independent work remains, tell the user that the task is still running.
- If managed background execution is unavailable, report that limitation rather
  than silently substituting an unmanaged process.

## Manage sessions

For an independent task, disable persistence:

```sh
qodercli --print --output-format text --no-session-persistence --permission-mode default 'TASK_WITH_CONTEXT_AND_CONSTRAINTS'
```

For a continuing task, allocate an explicit session ID, record its association
with the task and working directory in the main agent's task context, and retain
persistence:

```sh
qodercli --print --output-format text --session-id 'SESSION_ID' --permission-mode default 'INITIAL_TASK_WITH_CONTEXT_AND_CONSTRAINTS'
```

Resume only the recorded session for that task:

```sh
qodercli --print --output-format text --resume 'SESSION_ID' --permission-mode default 'FOLLOW_UP_WITH_UPDATED_CONTEXT_AND_CONSTRAINTS'
```

Replace the illustrative placeholders before execution. Never use `--continue`
or omit the ID from `--resume`; neither identifies the intended task explicitly.
Do not combine `--no-session-persistence` with a task that must be resumed.

## Control permissions

- Pass `--permission-mode default` unless a different mode is explicitly justified
  by the task and authorized by the user. Do not assume background execution can
  answer interactive approval requests.
- Use `--tools`, `--allowed-tools`, or `--disallowed-tools` as needed to constrain
  the available tools, using argument syntax established in the task context.
  A prompt describing a read-only task is not a tool permission boundary.
- When required authorization, permission information, or restriction arguments
  are missing, ask the user and resume after the scope is established.
- Do not use `--dangerously-skip-permissions` or `--permission-mode bypass_permissions`
  by default. Do not treat `accept_edits`, `dont_ask`, or `auto` as interchangeable
  with the default mode or as solutions to an approval failure.
- If execution is blocked by approval or permissions, report the reason and let
  the main agent resolve it within its authorization. Do not silently broaden
  permissions or retry through a bypass mode.

## Read and verify the result

1. On completion, read the host-provided stdout, stderr, and exit status directly.
   Read the saved full output when the host truncates its preview. Do not introduce
   a subagent to relay or summarize Qoder's output.
2. Treat a nonzero exit status as an execution failure. Inspect reported errors and
   incomplete work even when the exit status is zero; do not infer task success
   from the exit status alone.
3. Check the requested deliverable against the acceptance criteria. For code edits,
   inspect the actual diff and run the narrowest relevant authorized validation.
4. Report the outcome, relevant evidence, and any blocker or failed verification.
   Do not present Qoder's unverified claims as independently verified facts.
