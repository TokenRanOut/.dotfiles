---
name: code-design
description: >
  Use when code changes or proposals require judgment about responsibility boundaries,
  state ownership, reuse, extraction, execution order, or how names and comments
  express a contract. Skip mechanical edits, routine local changes with settled
  design, read-only call tracing, and summaries of settled decisions.
---

# code-design

## Decide how the code should work

1. Inspect the relevant implementation and callers, or use complete supplied facts. Identify the observable behavior, existing contract, and decision that remains open.
2. For methods, classes, contracts, and control flow, read [responsibility-and-flow.md](references/responsibility-and-flow.md). Trace who owns each rule and state transition, including side effects, ordering, failure paths, and cleanup.
3. Reuse the operation that owns the complete workflow. Before moving a responsibility or extracting a method, identify the concrete problem it solves. Keep independent rules separate even when their code looks similar. Introduce general-purpose abstractions only with explicit authorization.
4. For naming, comments, or readability, read [naming-and-comments.md](references/naming-and-comments.md). Check the wording against the actual contract and callers. Preserve executable behavior for comment-only work.

## Verify the decision

Explain the chosen owner, call order, and preserved behavior where relevant. Match the detail to the requested decision, proposal, or implementation. Check affected branches and invariants with repeatable checks where possible. Distinguish proposed checks from executed ones.

After checks, obtain fresh independent review of the complete scope against the requirements, including passing cases. Report coverage limits and pending review. For findings, assess whether a regression check or skill improvement would help.
