---
name: implementation-design
description: Choose concrete implementation approaches, responsibility boundaries, state ownership, and execution order for code changes or technical designs. Use for design judgment in behavior changes, reuse, extraction, and semantic naming or code-comment cleanup that requires understanding responsibilities and contracts. Mechanical edits, read-only call tracing, and standalone document wording belong to their respective workflows.
---

# implementation-design

## Activation

- Manual example: "Use implementation-design to choose how to add cancellation to this workflow."
- Automatic activation: A behavior change, refactor, or technical proposal requires deciding how to reuse existing capabilities, where rules and state belong, or how operations should be ordered.
- Semantic naming or comment cleanup also belongs here when deciding which responsibility, contract, or business reason needs expression. For comment-only work, inspect the relevant implementation and callers, use the naming-and-comments reference, and preserve executable behavior. Keep the result focused on the requested comments; spelling-only edits remain mechanical.
- Apply the relevant project and language standards alongside this skill. Match the deliverable to the user's requested decision, implementation, or proposal scope.

## Choose the implementation

1. Establish the behavioral goal, authorized scope, observable result, and existing contracts. Distinguish verified facts from open decisions. Inspect the relevant implementations and callers before proposing changes.
2. Identify existing capabilities and complete workflows that fulfill the same business meaning. Trace their state ownership, dependencies, side effects, and required ordering. Prefer reuse or a focused adjustment when the contract fits.
3. Describe the simplest direct solution. Explain which concrete requirement it fulfills and what existing behavior it preserves. Keep failure behavior tied to the established contract; let failures surface rather than inventing recovery requirements.
4. Identify a concrete structural gap before changing boundaries: mixed responsibilities, duplicated business meaning, hidden ordering constraints, misplaced state ownership, or a structure that obstructs correct behavior, rule consistency, or necessary verification. Use directly related extraction, orchestration changes, or responsibility transfers to close that gap.
5. Assign each rule, state transition, configuration decision, and lifecycle operation to its owning capability. Keep the main flow readable as business steps and key branches. Resolve inputs, outputs, side effects, call order, conditional execution, and cleanup.
6. Read [responsibility-and-flow.md](references/responsibility-and-flow.md) when defining or changing methods, classes, contracts, or abstractions. Read [naming-and-comments.md](references/naming-and-comments.md) when changing names, comments, or flow readability.
7. Compare choices by overall comprehension and maintenance effort. Use method, class, line, and duplication counts only as supporting evidence. Preserve independent business rules even when that requires a small amount of duplication.
8. Verify the resulting behavior and boundaries with checks tied to the changed contract. Match the response to the task: implement when authorized, explain a decision when requested, or hand resolved choices to the planning or document workflow.

## Scope and authorization

- Follow the project's existing architecture, naming, and code style. Keep adjustments within the current requirement.
- Use concrete module entry points and public class methods by default, and reuse applicable existing interfaces and inheritance.
- Introduce general-purpose interfaces, base classes, strategies, frameworks, or extension points only when the user explicitly authorizes that abstraction. Present broader opportunities as suggestions with benefits, costs, and applicable scenarios before seeking authorization.
- For authorized abstraction work, define concrete collaboration contracts first. Share behavior with the same business meaning and reason to change, and provide a complete workflow with explicit state ownership.

## Result

Make the behavioral goal, evidence for reuse, chosen direct approach, any structural gap, responsibility ownership, state changes, operation order, and verification clear. Scale the detail to the actual decision; simple changes can use a short explanation.
