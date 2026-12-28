---
name: task-orchestration
description: Coordinate dependent or parallel assignments, delegate to subagents, verify integrated results, and arrange independent reviews. Use the session skill to open or resume a session for direct user interaction and cross-session communication. Direct lookups and routine parallel reads need no orchestration.
---

# task-orchestration

The main agent owns orchestration, decisions, and final acceptance. Subagents execute assigned work.

## Plan the work

1. Establish the outcome, scope, constraints, and acceptance evidence. Identify dependencies before detailed work starts. Keep tightly coupled work together and give each shared change one owner.
2. Honor the user's session choice, active mode, permissions, and scope throughout. Decide worktree isolation separately. Preserve required isolation and report unavailable capabilities.
3. For delegation, check authorization, nesting limits, isolation, and communication capabilities. Match each assignment to the judgment and capabilities it requires. Reserve reasoning escalation for a difficult deduction after a substantive attempt with clear requirements and sufficient evidence.

## Coordinate execution

For a continuation, verify the prior handoff, task, directory and ability to resume the same subagent session. Reuse its ID. If its worktree is missing, confirm restoration of the existing branch at the recorded path using the project's worktree procedure and verify the checkout before resuming. Resolve uncertain identity, paths or recovery with the user first.

1. Give each subagent the goal, necessary context, scope, permissions, completed setup, dependencies, expected result, and checks. Ask for verifiable evidence and provide a return address where supported. Have investigators survey their assigned area before pursuing individual leads, including weak but relevant ones.
2. Run independent assignments and tool calls in parallel where supported. Sequence dependent steps. Capture any required baseline before changing its inputs or use an isolated snapshot.
3. Treat a handoff as work started. Continue useful work outside the assigned scope. Queue messages behind active work unless immediate steering is requested. Report blockers and delivery failures, incorporate results as they arrive, and reassess dependencies.
4. Use background work only when outcomes are observable. Read [background-and-artifacts.md](references/background-and-artifacts.md) for background work and temporary verification artifacts.

## Verify and deliver

1. Check returned evidence against sources and artifacts. Resolve conflicts and verify the integrated result with the narrowest relevant checks. Record coverage, skipped inputs, and unresolved judgments.
2. After static checks, obtain independent AI review in a fresh context against all applicable requirements and all in-scope material, including passing and unflagged items. Follow the review input restrictions, including locator-only handoffs when required. Withhold prior conclusions and expected findings. Reviewers return findings to the requesting agent. If review is unavailable, explain why and leave it pending.
3. Assess each finding for repeatable checks and gaps in instructions or evaluation. Keep improvements within authorized scope. Report the decisions, evidence, and limitations that affect acceptance.
