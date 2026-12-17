---
name: document-writing
description: >
  Write, revise, or independently review standalone documents such as READMEs, requirements,
  technical proposals, runbooks, meeting minutes, decision records, and changelogs.
  Use when turning discussion or revision notes into a deliverable readers can use
  without the chat, even if the request does not say "document". Excludes ordinary
  answers, conversation-only summaries, and code-only changes.
---

# document-writing

## Activation

- Manual example: "Use document-writing to revise this runbook into its complete agreed state."
- Automatic activation: The user asks for a standalone README, proposal, runbook, or other document; supplies revision notes for a deliverable; or requests an independent document or technical-proposal review.

## Determine the document's purpose

- Identify the intended readers, scope, and what the document must help them understand or do.
- Distinguish documents that describe the current state from records of discussions, decisions, changes, or other history. Present the complete agreed state within scope in the former; preserve the chronology, decisions, and rationale needed for the purpose of the latter.

## Write or revise the document

- State conditions, constraints, behavior, and outcomes directly. Include background or rationale that helps readers understand or use the document. Keep the sequence of discussion and corrections out of current-state documents unless the user asks for it.
- When revising, integrate changes into the relevant sections. Preserve valid content, replace superseded statements, and remove resolved questions. Update affected examples, diagrams, code snippets, and references to match.
- Use accurate, consistent terms. Verify claims against available sources and provide supporting evidence where readers need it. If verification is not possible, state why and what information or conditions are missing.
- In technical proposals, follow the project's terminology and architecture. Match the detail to the change: keep simple changes concise; for complex designs, explain responsibilities and boundaries, inputs and outputs, execution order, key branches, state changes, and dependencies. Explain the rules and flow directly rather than substituting lists of classes, interfaces, or layers.

## Independent document review

1. Resolve the document, version, review scope, applicable requirements, and necessary reference materials from the request and available evidence.
2. Start a fresh reviewer session when delegation is authorized and available. Supply only the target, applicable requirements, scope, and necessary reference materials. Keep the main session's discussion, prior conclusions, and expected findings in the main session.
3. Have the reviewer independently inspect the target and references, report evidence by document section or line, and separate confirmed findings, open questions, and coverage gaps. Keep review-only targets unchanged.
4. Verify returned findings against the reviewed version and sources, then summarize actionable results. If an independent reviewer is unavailable, report the cause and coverage gap; obtain explicit user authorization for a main-session substitute review.
5. When acting as the delegated reviewer, perform the scoped review directly and return evidence to the parent. Review completeness of the agreed target state, preservation of valid content, consistency of related examples and references, and factual support. Assess implementation choices and plan completeness only when those dimensions belong to the review scope.

## Check before delivery

- Check that the document covers the agreed scope, that related sections and examples agree, and that readers can use it without the chat. Remove outdated conclusions, contradictions, repetition, and correction notes that should have been integrated into the text.
- When reviewing without permission to edit, report the document locations, the issue, and what needs to change; leave the document unchanged.
- Deliver the complete agreed document state after resolving prerequisites that affect it. Distinguish static inspection from executed verification and identify the evidence and execution conditions for claims.
