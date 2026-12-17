---
name: review-code
description: Independently review local code for business logic, coding standards, change necessity, responsibility boundaries, and capability reuse. Use for read-only reviews of directories, files, and Git changes, including targets established by the conversation. Implementation and code walkthroughs are separate tasks.
---

# review-code

Use the child session workflow when the delegation requests it. Use the parent session workflow for user review requests.

## Activation

- Manual example: "Use review-code to review the changes in this repository."
- Automatic activation: The user requests a code review, a review of completed changes, or an independent assessment of responsibility boundaries and reuse in local code.
- Independent review requires a fresh child session. Before launching it, verify explicit delegation authorization and active permissions. If authorization is missing, ask for it; if the mode or tools block delegation, report the coverage gap. A request for a walkthrough or ordinary self-check stays in the main session.

## Parent session workflow

1. Resolve the review target before delegating. Honor the current request's explicit scope. Fill in omitted details from the active task and conversation: for example, review the files or changes from the work just completed, or the module already identified. Use read-only file and Git metadata to confirm paths, commits, and candidate diffs as needed. Resolve user-supplied relative paths from the current working directory.
2. When the request and conversation leave the comparison open, first check the Git repository containing the designated location, or the current Git repository if no location was designated. If it has uncommitted changes, prioritize all staged and unstaged changes and untracked source and related project files within the applicable scope, even if the repository also has recent commits. For a general code review without a designated scope or uncommitted changes, use the current Git repository root or the current working directory if it is a verified project directory. For a request specifically about changes, use the comparison supported by the context or Git metadata once the uncommitted-changes default has been considered. Ask a focused question if no target can be verified or multiple materially different scopes remain after applying these rules.
3. Prepare the delegation message using only the template below. Its permitted content is the fixed skill-loading instruction and review locators: `Directory`, `Paths`, `Commit`, `Comparison`, and `Untracked files`. Use the resolved absolute directory (the repository root for Git reviews). Include `Paths` only to limit the scope to specific files or directories, `Commit` only for a single-commit review, and `Comparison` only for another Git diff. State each comparison's endpoints, using resolved commit IDs for revision endpoints and the empty tree if the repository has no commits. For all uncommitted changes, include the comparisons that have changes (HEAD or the empty tree to index, and index to working tree), and list in-scope untracked files separately. Omit unused fields.
4. Keep change motives, requirement background, acceptance criteria, design documents and their references, implementation explanations, conversation summaries, prior conclusions, and expected findings in the parent session. Use that context only to resolve the review locators. Before sending, verify that every line matches the template and contains only its designated locator value. Start a fresh subagent session with the label `Independent code review` and this message as its complete task input. The child independently establishes review evidence from the target code, tests, and applicable project standards.
5. If delegation fails or the reviewer reports a blocker, stop and report the cause and coverage gap. Limit pre-delegation inspection to establishing scope. Inspect source in the parent session to verify returned findings or to conduct a substitute review with explicit user authorization.
6. Once the subagent reports back, verify its findings against the cited sources in the reviewed version and present the result by review dimension. Include a `file:line` reference for each confirmed finding and list open questions separately. State any gap in review coverage. Keep the directory unchanged, including caches and generated files.

```text
Load the review-code skill and follow its child session workflow.
Directory: {directory}
Paths: {paths relative to the directory}
Commit: {commit}
Comparison: {from endpoint -> to endpoint; repeat for each comparison}
Untracked files: {in-scope paths relative to the directory, when applicable}
```

## Child session workflow

Read [review-instructions.md](references/review-instructions.md) relative to the skill base directory returned by the `skill` tool. Apply those instructions to the delegated scope. If the instructions or target scope are inaccessible, report the blocker and coverage gap.
