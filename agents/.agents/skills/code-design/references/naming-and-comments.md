# Naming and Comments

Read this reference when changing names, comments, or flow readability.

## Names

- Use project business terminology and names that accurately express responsibility, behavior, values, and important side effects.
- Give layers and units names that convey their actual distinction. If a unit is hard to name, examine mixed responsibilities, unclear boundaries, and the suitability of the abstraction.

## Comments

- Prefer clear names and structure. Retain brief comments for purpose, business reasons, design trade-offs, and rules that are easy to misunderstand. A simple method usually needs at most one sentence when its name leaves essential context implicit.
- Explain information that prevents a concrete misuse and is hard to infer from names, types, or nearby code. Add field details, null handling, queries, logging, exception propagation, or transaction notes only when they meet that criterion.
- Describe the class or method's own responsibility and contract. Keep the caller's business scenario, purpose, trigger, timing, and surrounding workflow out of the callee's comments. Explain them at the call site only when needed.
- Document a calling constraint on the callee only when it is a verified part of its contract required to protect a business invariant. Sharing a transaction alone is insufficient.
- Check the boundary by imagining another caller using the same contract. If the comment would need rewriting just because the caller changed, remove the caller-specific detail. For example, document which cached result a method clears; explain why a particular event triggers that cleanup at the call site.
- Before rewriting or moving an existing comment, decide whether its information remains necessary. Remove redundant and obsolete comments and commented-out code.
- Keep comments near the relevant code and use the project's comment language and format. Use documentation comments where required by project conventions or a public contract.
- Update comments with behavior changes. For temporary workarounds, explain the reason and removal condition and link a tracking issue when needed. Keep conversational and edit history in artifacts intended to record history.
