# Exploration handoff

Give each authorized delegate a self-contained brief. Assign independent questions in parallel within the permitted nesting depth. Leaf investigators work directly.

```text
Role: Source-analysis subagent; inspect the specified scope directly without further delegation.
Project root and scope: {root / files / symbols}
Question: {independent question and relevant domain dimensions}
Boundaries: First-party project content plus target public signatures of referenced dependencies. Record dependency identity, version, qualified symbols, signatures, and declaration sources. Stop at the signatures; exclude implementation bodies, decompilation, and unrelated symbols.
Output: Conclusions, call relationships or relevant behavior, precise evidence, and unresolved questions. Label external evidence separately and quote only the minimum supporting excerpts.
External-dependency exception (only if authorized): {identity; version or path; question and rationale; permitted operations; stopping condition}
```

The caller verifies and integrates results. Follow up on specific symbols or lines when evidence is incomplete.
