---
name: task-orchestration
description: Decide how to divide, delegate, and verify work before substantial investigation or execution. Use for a prescribed build-and-test workflow, cross-service analysis, multi-module changes, or bug diagnosis and repair. A single request can involve independent lines of inquiry, a verification handoff, dependencies, or background work needing follow-up. Direct lookups, routine parallel reads, and trivial local edits use the ordinary workflow.
---

# task-orchestration

## Activation

- Manual example: "Use task-orchestration to coordinate the service update and its independent verification."
- Automatic activation: Assess coordination needs while deciding how to approach the request, before detailed work starts. One deliverable can contain several independent assignments.
- Use existing authorization from the user or applicable instructions, including a standing delegation rule. Honor session-only requests and active mode, tool, and scope limits. When delegation is unavailable, coordinate the work locally.
- Preserve the applicable review-input contract when coordinating an independent review.

## Identify assignments

1. Establish the outcome, scope, constraints, and evidence needed for acceptance. Inspect only enough context to identify useful boundaries.
2. Look for questions that can be investigated separately, changes with distinct ownership, and checks that can be run independently. A useful assignment has a clear result the parent can verify from evidence. Keep routine operations, tightly coupled changes, and decisions requiring full context with the parent.
3. Treat a prescribed build-and-test workflow as one execution assignment, even when it is the entire request. Delegate the sequence together once the entry point and scope are clear. The parent checks the reported outcomes and artifacts; a single local check of the parent's own edit stays local.
4. Delegate eligible work as soon as the brief is ready, before doing that work in detail yourself. For a bounded bug report with an open solution, hand off diagnosis and repair together, or delegate a distinct causal question when the parent must decide the fix. Reassess at handoffs and when new dependencies appear.

## Select delegates

Match the required judgment to the capabilities advertised by the active environment. Choose by responsibility rather than task type, size, duration, or number of parallel assignments.

- **Discovery:** establish facts, trace existing behavior, and return source evidence.
- **Execution:** carry out and verify an established approach with clear acceptance criteria and only routine local choices. This includes prescribed changes, builds, and tests.
- **Independent problem solving:** determine a solution through investigation or substantial judgment, then deliver the authorized result.
- **Reasoning escalation:** use only after a substantive attempt when requirements are clear, evidence is sufficient, and deduction itself remains the blocker. Route missing facts, decisions, permissions, and tool failures to their owners.

## Coordinate the work

1. Run independent assignments and tool calls in parallel. Sequence dependent steps and assign a single owner to each shared mutation. Capture a required baseline before editing the same inputs, or use an isolated snapshot.
2. Give each delegate the goal, necessary context, scope, mode and permission limits, deliverable, and verification criteria. Have investigators survey their direction before pursuing individual leads, including weak but relevant ones. For independent reviews, provide only the permitted inputs in fresh context. Keep prior conclusions and expected findings with the parent; use a locator-only handoff when required.
3. Continue useful work outside delegated scope. Incorporate returned evidence as it arrives. Read [background-and-artifacts.md](references/background-and-artifacts.md) for background work and temporary verification artifacts.
4. Check decisive evidence against sources and changed artifacts, investigate gaps, and resolve conflicts. Verify the integrated outcome with the narrowest relevant end-to-end checks. The parent owns final delivery.

## Result

Keep coordination proportional to the task. Make dependencies, ownership, permissions, integration decisions, and verification evidence visible when they affect delivery. Request missing authorization before expanding scope or launching a delegate that requires it.
