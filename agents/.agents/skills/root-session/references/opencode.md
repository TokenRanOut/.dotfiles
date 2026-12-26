# OpenCode root session operations

Use only operations available in the current environment and permitted by the user's request. These examples reflect OpenCode v2.6.3.

- **Discover:** Run `opencode session list --format json` from the relevant project. It lists the newest 100 top-level sessions by default. Increase `--max-count` when needed. Compare `id`, `directory`, `projectId`, `title` and prior handoffs; check historical paths from an existing project directory. A partial list cannot rule out an older session.
- **Create:** From the origin call `tools.opencode.session.create` with `title`, verified existing `directory`, an authorized primary `agent` and a self-contained `prompt`. Include the originating session ID for authorized replies. Record the returned `sessionID` and `directory`.
- **Continue or report:** Call `tools.opencode.session.prompt` with the verified `sessionID`, `text` and `queue: true`. Use `queue: false` for explicitly requested immediate steering. Check `delivered`; successful delivery alone does not establish completion. Verify a restored directory matches the recorded session path before resuming.
- **Move locally:** Only for authorized current-session execution, call `tools.opencode.session.move` with `directory`. Verify the working directory in a subsequent tool call before any directory-dependent operation.
