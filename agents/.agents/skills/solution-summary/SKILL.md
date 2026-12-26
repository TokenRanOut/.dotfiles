---
name: solution-summary
description: >
  Consolidate decisions from multiple rounds of discussion into a complete, self-contained
  solution for further discussion, technical writing, or implementation. Use when asked
  to summarize the agreed approach, reconcile revisions, or produce or revise an
  actionable implementation plan. In Plan mode, also use for direct implementation
  requests that require planning a concrete change. Skip routine mechanical edits,
  meeting recaps, status updates, conceptual questions, and standalone document polishing.
---

# solution-summary

## Reconcile the discussion

1. Review the available conversation and referenced materials for the requested scope. Collect goals, constraints, accepted decisions, reasons, implementation details, verification expectations, and open questions. Identify any missing context that affects the result.
2. Apply later explicit corrections only to the points they replace. Preserve unaffected constraints and exceptions from earlier turns. Distinguish accepted choices from suggestions, examples, and questions. A later suggestion alone does not override an agreement.
3. Merge duplicates and omit rejected alternatives from the proposed solution. Retain the rationale needed to understand the current choice. If evidence cannot resolve a conflict, state the decision needed and its impact. Ask only when it blocks the requested output.

## Present the current solution

Lead with the agreed outcome. Organize by responsibility, business flow, or dependency rather than conversation order. Connect each requirement to its behavior, rationale, affected scope, and verification where relevant. Separate unresolved items and assumptions from confirmed decisions. Keep enough detail for a reader to continue without the chat.

When implementation details matter, verify current behavior against the target version, callers, and tests or complete supplied facts. Identify gaps between the existing code and the agreed target. Label inferred approaches as proposals.

For an implementation plan, give concrete locations, current and target behavior, dependencies, change order, and acceptance cases with inputs, actions, and expected results. Resolve ownership, state changes, key branches, failure behavior, and cleanup where applicable. Mark the plan ready only when local coding details remain. Respect active mode and write permissions; a summary alone authorizes no implementation.

In Plan mode, limit work to investigation and permitted plan artifacts. For direct implementation requests, present the plan and ask the user to switch to Build mode before making changes.

## Check completeness

Cross-check each effective requirement and correction against the result. Trace each claimed agreement back to evidence. Check for omissions, contradictions, superseded values, and unsupported commitments. Use repeatable checks for exact values, identifiers, and paths where possible.

After checks, obtain fresh independent review of the full source discussion and result against all applicable requirements, including passing items. Report missing coverage and pending review. Assess whether findings call for a repeatable check or a change to this workflow.
