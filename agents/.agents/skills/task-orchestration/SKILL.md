---
name: task-orchestration
description: Decide how to divide, delegate, and verify work. Use for any root-session task involving file changes, new or independent session requests, independent tasks, fresh-context reviews, prescribed build-and-test workflows, cross-service analysis, multi-module changes, or bug diagnosis and repair. Direct lookups and routine parallel reads use the ordinary workflow unless delegation is requested.
---

# task-orchestration

## Activation

- Manual example: "Use task-orchestration to coordinate the service update and its independent verification."
- Automatic activation: Assess coordination needs while deciding how to approach the request, before detailed work starts. One deliverable can contain several independent assignments.
- Honor session-only requests and active mode, tool, permission, and scope limits throughout execution and delegation.
- Preserve the applicable review-input contract when coordinating an independent review.

## Choose the session before delegating

- Check delegation, depth, isolation and communication capabilities first. Use subagents for ordinary assignments where supported. Subagents may execute directly or delegate further within their permissions. Each delegating agent verifies its own assignments.
- Avoid modifying files directly in a parentless root session. Delegate all file changes by default, regardless of size, complexity, or effort. Include integration edits, fixes after review, and verification that writes files, even temporary artifacts. Keep coordination, full-context decisions and final acceptance with the root, which may perform read-only analysis and verification directly.
- Give explicit user requests for direct root-session changes priority within the active mode and permissions. Otherwise, if delegation is unavailable, explain the limitation and obtain user confirmation before the root makes any changes directly.
- Use background execution only for suitable work with observable outcomes. If a required independent review lacks fresh context, report the limitation and leave it pending.
- Honor current-session requests and verified continuations first. For new work, default to a parent-managed subagent session for “独立会话”, “新开一个会话”, independent tasks, fresh context and independent reviews. Choose the worktree separately. If required isolation or delivery is unavailable, explain the limitation before setup and ask before changing the execution method.
- Create a parentless root session only on explicit request for a root, top-level, non-subagent or separately user-managed session, or approval of a proposal identifying it as such. Keep setup and handoff in the origin. Include the root session, directory and reporting arrangement in any required setup confirmation.
- For reuse, match an explicit ID, prior handoff or available session metadata to the task and directory. Ask about ambiguous candidates or unresolved continuations; a partial lookup does not establish absence.
- If a verified subagent's worktree is missing, check that the same child can resume there. Confirm restoration of the existing task branch at its recorded path, follow the project's worktree procedure and verify the checkout before resuming that child. Stop and ask if the branch, path or ability to resume is uncertain.
- For root sessions, verify the requested context and delivery method before setup. Obtain agreement before changing them. The origin directly sends a focused follow-up or starts the authorized root session with initial instructions in the verified directory. Report the available identifier, directory and result location. On failure report the blocker and completed setup; stop without creating a replacement.
- Assign sole ownership of each change. Communicate scope, constraints, completed setup, dependencies and checks. Where supported, include a return address and request evidence. Queue authorized coordination, blockers and results behind active work unless immediate steering is requested. Surface delivery failures and results in the working session.
- Treat successful handoff as work started. Keep the originating session available to the user and verify returned evidence before declaring completion.

## Identify assignments

Preserve mandatory isolation and apply the session rules above to each assignment.

1. Establish the outcome, scope, constraints, and evidence needed for acceptance. Inspect only enough context to identify useful boundaries.
2. Look for questions that can be investigated separately, changes with distinct ownership, and checks that can be run independently. Delegate tightly coupled changes together to one owner. Keep decisions requiring full context with the parent and define a result it can verify from evidence.
3. Treat a prescribed build-and-test workflow as one execution assignment, even when it is the entire request. Delegate the sequence together once the entry point and scope are clear. The parent checks the reported outcomes and artifacts. Route even a single verification command by whether it writes files.
4. Delegate eligible work as soon as the brief is ready, before doing that work in detail yourself. For a bounded bug report with an open solution, hand off diagnosis and repair together, or delegate a distinct causal question when the parent must decide the fix. Reassess at handoffs and when new dependencies appear.

## Select delegates

Match the required judgment to the capabilities advertised by the active environment. Choose by responsibility rather than task type, size, duration, or number of parallel assignments.

- **Discovery:** establish facts, trace existing behavior, and return source evidence.
- **Execution:** carry out and verify an established approach with clear acceptance criteria and only routine local choices. This includes prescribed changes, builds, and tests.
- **Independent problem solving:** determine a solution through investigation or substantial judgment, then deliver the authorized result.
- **Reasoning escalation:** use only after a substantive attempt when requirements are clear, evidence is sufficient, and deduction itself remains the blocker. Route missing facts, decisions, permissions, and tool failures to their owners.

## Coordinate the work

1. Run independent assignments and tool calls in parallel where supported. Sequence dependent steps and assign a single owner to each shared mutation. Capture a required baseline before editing the same inputs, or use an isolated snapshot.
2. Give each delegate the goal, necessary context, scope, mode and permission limits, deliverable, and verification criteria. Have investigators survey their direction before pursuing individual leads, including weak but relevant ones. For independent reviews, provide only the permitted inputs in fresh context. Keep prior conclusions and expected findings with the parent; use a locator-only handoff when required.
3. Continue useful work outside delegated scope. Incorporate returned evidence as it arrives. Read [background-and-artifacts.md](references/background-and-artifacts.md) for background work and temporary verification artifacts.
4. Check decisive evidence against sources and changed artifacts, investigate gaps, and resolve conflicts. Verify the integrated outcome with the narrowest relevant end-to-end checks. The parent owns final delivery.
5. For deliverables under verification, run applicable static checks, then request fresh-context independent review of all in-scope material against all requirements, including passing and unflagged items. Report unavailable review as pending. A review assignment returns its findings directly to the parent.

## Result

Keep coordination proportional to the task. Make dependencies, ownership, permissions, integration decisions, and verification evidence visible when they affect delivery. Request missing authorization before expanding scope or launching a delegate that requires it.
