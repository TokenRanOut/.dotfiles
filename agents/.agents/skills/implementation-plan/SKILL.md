---
name: implementation-plan
description: Produce or revise an executable implementation plan grounded in existing code, with concrete locations, current and target behavior, dependencies, implementation decisions, and verification. Use for requested implementation plans and implementation planning in Plan mode. General advice, conceptual architecture, status summaries, and direct mechanical edits use their own workflows.
---

# implementation-plan

## Activation

- Manual example: "Use implementation-plan to plan the retry-policy change before implementation."
- Automatic activation: The user requests a concrete implementation plan, or a Plan-mode task requires resolving how a specific code change will be implemented.

## Build an executable plan

1. Establish the goal, scope, reference version, actual modification target, and active mode. Investigate current behavior through code reading, caller searches, and read-only checks.
2. Identify concrete files, classes, methods, configuration, or data contracts for each core change. Record the current behavior, target behavior, and implementation approach at that location.
3. Resolve implementation-defining decisions: responsibility ownership, inputs and outputs, call order, data and state changes, key branches, applicable failure behavior, and cleanup. Reuse confirmed design decisions; resolve remaining choices from current requirements and implementation evidence.
4. For reuse, extraction, encapsulation, optimization, or authorized validation, identify the concrete target, processing rules, and integration points.
5. Order steps by their real dependencies. Distinguish evidence already established, proposed choices, user decisions, and prerequisites. Investigate questions answerable from available materials, and ask focused questions for decisions requiring the user.
6. Define verification for each changed behavior using inputs or preconditions, actions, and expected results. Name the relevant existing checks and any necessary new verification. State execution limits and missing conditions explicitly.
7. Check that an implementer can execute the plan with only local coding details left to decide. Scale detail to the change and keep simple plans concise.

## Result

Present the complete plan in dependency order, integrating resolved decisions in place. Include the scoped goal, verified locations, current and target behavior, implementation choices, verification cases, and remaining prerequisites from the steps above. Mark it ready when only local coding details remain.

In Plan mode, limit work to investigation and permitted plan artifacts. For implementation requests, present the plan and ask the user to switch to Build.
