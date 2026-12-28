# OpenCode session operations

Check the live tool catalog and permissions before use. Use session messaging only for requested communication or as needed in an explicitly requested cross-session workflow. Subagents return results through their own final responses.

- **Find a session:** From an existing directory in the relevant project, run `opencode session list --format json`. By default the CLI lists the newest 100 sessions without a parent in that project. Increase `--max-count` as needed. Compare ID, project, title, directory and prior handoffs. Include historical paths when checking a missing checkout.
- **Create:** From the origin, call `tools.opencode.session.create` with `title`, an existing `directory` and an authorized `agent` when specified. Include `prompt` only for assigned work, with the origin's `sessionID` for requested replies. Check the returned `sessionID` and `directory`.
- **Follow up or return results:** Call `tools.opencode.session.prompt` with the verified destination `sessionID`, `text` and `queue: true`. Use `queue: false` only for explicitly requested immediate steering. Check `delivered` and verify the task result separately.
- **Move locally:** Only for authorized current-session execution, call `tools.opencode.session.move` with `directory`. Verify the working directory in a later call before operating there.
