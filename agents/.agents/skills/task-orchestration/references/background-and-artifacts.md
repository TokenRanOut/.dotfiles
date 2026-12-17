# Background Work and Temporary Artifacts

Read this reference when coordinating background tasks or creating temporary verification artifacts.

## Background work

- Give background tasks the same scope, mode, and permission restrictions as other delegated work.
- A running background task has its own execution state. Check the main session's current mode before interacting with or changing that task; a mode transition alone leaves the task's state unchanged.
- For noisy commands, request a concise summary with the command, exit status, key errors, affected files, and likely next action. Retain full logs only where they support verification.
- Continue independent useful work while waiting. When no useful work remains, tell the user that the background task is still running and rely on completion notification where available.
- Treat successful process completion as execution evidence. Verify the resulting artifacts and behavior against the agreed acceptance conditions before delivery.

## Temporary artifacts

- Store baseline snapshots, comparison projects, ad hoc scripts, and logs in the environment-approved system temporary directory outside the project.
- Keep ordinary build outputs in the project's prescribed directories.
- Record the artifact path and purpose when another session needs it for comparison or verification. Retain it until that purpose is complete, then clean up agent-created temporary copies.
- Preserve user-created artifacts and existing work. Limit cleanup to copies created for the current task.
