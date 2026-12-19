---
name: skill-writing-guide
description: >
  Guides the creation, improvement, and evaluation of agent skills, including SKILL.md,
  trigger descriptions, supporting scripts, references, and test cases. Applies when
  creating, modifying, reviewing, or evaluating skills, not when merely executing an existing skill's workflow,
  developing ordinary application code, or configuring an agent platform.
tags: skill,meta,creation,best-practices
---

# skill-writing-guide

## Workflow

1. Identify the task: review and report without editing; evaluate with authorized tests and without unrequested fixes; or apply and validate agreed changes. Editing a skill does not authorize running its workflow. Run only authorized validation cases and isolate side effects.
2. Read the existing skill and applicable conventions. Use real tasks to establish scope, inputs, outputs, and activation boundaries. Ask about missing facts that affect scope.
3. Determine platform requirements and placement before writing or reviewing instructions. Apply the rules below and read only the references relevant to the task.
4. Report findings for a review or evaluation, or changed paths and key changes for an edit. Distinguish static results, independent review findings, and executed tests. State any limits on coverage.

## Platform support and placement

- Identify the minimum capabilities needed to deliver the promised result. Check tool access, permissions, context isolation, external programs and services. Separate optional conveniences from requirements. Assess the actual workflow, including scripts and implicit assumptions.
- Use a shared skills directory only when the core workflow can run across agent platforms. A portable external prerequisite such as Git, Worktrunk or an accessible MCP service may be required. Document it where needed.
- If only one agent platform can perform the core operation, use its verified platform-specific skill directory. Never install or link that skill into a shared directory. If the destination is unknown, resolve it before writing. Report misplaced existing skills; obtain authorization before moving them.
- Describe shared workflows in terms of capabilities and equivalent outcomes. Keep optional integrations separate; see [authoring structure](references/authoring-structure.md). Keep each skill usable without loading sibling skills. Preserve explicit user requirements; ask before changing the execution method when it affects isolation, permissions or delivery.

## Core rules

- Start `SKILL.md` with YAML frontmatter containing `name` and `description`. Use a name matching `^[a-z0-9]+(-[a-z0-9]+)*$`: lowercase ASCII letters and digits, with single hyphens separating segments. Match the name to the directory and title. When renaming a skill, update invocation references and evaluation metadata together. Describe when to use the skill and exclude easily confused tasks. Follow the target platform's metadata and description requirements.
- Write in English within the agreed scope. Preserve identifiers, paths, quotations, and test inputs when their original form matters. Use imperative phrasing for executable instructions.
- Give each skill one goal. Keep the entry point, essential constraints, decisions, and expected results in the body. Link to details and say when to read them. Reuse relevant guidance already available without creating mandatory skill chains.
- Match each conclusion to what the check establishes. A deterministic check can settle a narrow question such as JSON syntax. When correctness also depends on meaning, completeness, or context, require the agent to independently review the full in-scope content, including unflagged material, before concluding. Require [screening scripts](references/script-design.md#report-the-limits-of-a-checker) to prompt that review even on a clean scan.

## Read only what the task needs

| Need | Reference |
|---|---|
| Structure a skill, consolidate existing instructions, or decide what belongs in a reference | [authoring-structure.md](references/authoring-structure.md) |
| Diagnose false or missed activations, or systematically optimize a description | [description-optimization.md](references/description-optimization.md) |
| Run behavioral blind tests, compare versions, or investigate recurring regressions | [eval-framework.md](references/eval-framework.md) |
| Create, modify, or review supporting executable scripts | [script-design.md](references/script-design.md) |

## Choose validation by scope

- Check placement and platform assumptions on every change. For capability-dependent workflows, [test capability differences](references/eval-framework.md#platform-coverage) and report which environments were actually tested.

- For edits that leave behavior unchanged, check frontmatter, links, rule consistency, and wording. Validate the name against the naming pattern, confirm that the directory and title match, and verify that invocation references and evaluation metadata use the current name.
- For new or changed triggers, routing, permission boundaries, or execution order, add or update reusable cases and run the affected [behavioral blind tests](references/eval-framework.md#behavioral-blind-tests). Keep the cases and report why any tests could not run.
- Use formal evaluation for broad or high-impact changes when targeted tests are insufficient.
