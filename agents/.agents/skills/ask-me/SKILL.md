---
name: ask-me
description: Clarify unresolved points that could change the outcome of a task. Use when the user asks to clarify a request or document, or to confirm open decisions before proceeding.
---

# ask-me

1. Identify the subject from the user's request. If the message is only `@ask-me`, use only topics the user raised in earlier conversation turns; ignore commands, scripts, tool output, and runtime notices shown by the environment. If several subjects are plausible, ask only which one the user means. If none is identifiable, ask what to clarify. Wait for the answer before proceeding. For a direct request, read [direct input](references/direct-input.md). For a document, read [document input](references/document-input.md).
2. Ask only if different answers would change the task's goal, scope, expected behavior, or acceptance result, and confirmed context, source material, and necessary read-only checks cannot resolve the point. Distinguish current behavior from intended behavior. Do not ask the user to make decisions they delegated to you.
3. If a question is needed, read [how to ask](references/how-to-ask.md). Otherwise, say there is nothing to confirm. After clarification, briefly list what was confirmed and what remains open. Do not start design or implementation.
