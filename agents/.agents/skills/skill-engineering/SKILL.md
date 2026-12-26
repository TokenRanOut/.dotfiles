---
name: skill-engineering
description: >
  Design, create, modify, review, validate, and improve agent skills.
  Use for work on skills themselves or when task execution reveals a potential
  gap in skill instructions, workflows, static checks, review coverage, or
  behavioral evaluations. Routine use alone does not trigger this skill.
tags: skill,design,validation,improvement
---

# skill-engineering

## Workflow

When a finding arises during another task, compare the evidence with the skill's intended behavior. A correct diagnostic alone needs no skill change. For a possible gap, identify the cause, affected cases, smallest useful improvement, and how to test it. For each proposed static rule, give a valid example and a violation even in a read-only review. Report proposals outside the authorized scope and continue the original task. Apply this analysis directly when evaluating this skill itself.

1. Identify the task: review and report without editing; evaluate with authorized tests and without unrequested fixes; or apply and validate agreed changes. Editing a skill does not authorize running its workflow. Run only authorized validation cases and isolate side effects.
2. Read the existing skill and applicable conventions. Use real tasks to establish scope, inputs, outputs, and activation boundaries. Ask about missing facts that affect scope.
3. Determine agent capabilities, operating system requirements, and placement before writing or reviewing instructions. Apply the rules below and read only the references relevant to the task.
4. Report findings for a review or evaluation, or changed paths and key changes for an edit. Distinguish static results, independent review findings, and executed tests. State any limits on coverage.

## Agent platform support and placement

- Identify the minimum capabilities needed to deliver the promised result. Check tool access, permissions, context isolation, external programs and services. Separate optional conveniences from requirements. Assess the actual workflow, including scripts and implicit assumptions.
- Use a shared skills directory only when the core workflow can run across agent platforms. A portable external prerequisite such as Git, Worktrunk or an accessible MCP service may be required. Document it where needed.
- If only one agent platform can perform the core operation, use its verified platform-specific skill directory. Never install or link that skill into a shared directory. If the destination is unknown, resolve it before writing. Report misplaced existing skills; obtain authorization before moving them.
- Describe shared workflows in terms of capabilities and equivalent outcomes. Keep optional integrations separate; see [authoring structure](references/authoring-structure.md). Keep each skill usable without loading sibling skills. Preserve explicit user requirements; ask before changing the execution method when it affects isolation, permissions or delivery.

## Operating system compatibility

- Consider macOS, Linux, and native Windows by default. Honor a narrower target and state its limits. Assess the host that executes each step; record WSL separately from native Windows. Decide agent directory placement using the agent capabilities above.
- Trace the core workflow from instructions and examples through the actual entry point, dependencies, and output. Document required shells, tools, permissions, and OS restrictions where they affect use. Identify optional integrations separately, such as opening a generated file.
- Prefer one portable workflow. Where behavior differs, give instructions for each supported environment or state which operation is unavailable. Check [script portability](references/script-design.md#check-portability) for executable steps, including commands embedded in prose.
- During acceptance, distinguish a blocking dependency, an incompatible example, and a missing test. Report [coverage by environment](references/eval-framework.md#platform-coverage) for OS-dependent steps. For text-only workflows, record why the core operation is independent of the host.

## Core rules

- Start `SKILL.md` with YAML frontmatter containing `name` and `description`. Use a name matching `^[a-z0-9]+(-[a-z0-9]+)*$`: lowercase ASCII letters and digits, with single hyphens separating segments. Match the name to the directory and title. When renaming a skill, update invocation references and evaluation metadata together. Describe when to use the skill and exclude easily confused tasks. Follow the target platform's metadata and description requirements.
- Write in English within the agreed scope. Preserve identifiers, paths, quotations, and test inputs when their original form matters. Use imperative phrasing for executable instructions.
- Give each skill one goal. Keep the entry point, essential constraints, decisions, and expected results in the body. Link to details and say when to read them. Reuse relevant guidance already available without creating mandatory skill chains.

## Verification in every skill

- When designing, changing, or reviewing a skill, identify deterministic requirements and prefer repeatable static checks. Reuse existing validators or documented commands. Add a script only when justified. Record what each check proves, what it skips, and what requires judgment.
- Require independent AI review in a fresh context after static checks, even when all checks pass. Provide the complete in-scope inputs, outputs, and applicable requirements. Include passing and unflagged material as well as unresolved judgments. Report unavailable review as pending. Put this requirement in the workflow and reinforce it in [screening scripts](references/script-design.md#report-the-limits-of-a-checker).
- For every finding during use or evaluation, assess whether an existing check covers it, a new deterministic rule can catch it, or judgment is needed. Consider gaps in instructions, routing, review, and tests. Within scope, add eligible rules with positive and negative cases; for judgment calls, record the boundary and preserve representative regression cases. Report deferred changes and reasons.

## Read only what the task needs

| Need | Reference |
|---|---|
| Structure a skill, consolidate existing instructions, or decide what belongs in a reference | [authoring-structure.md](references/authoring-structure.md) |
| Diagnose false or missed activations, or systematically optimize a description | [description-optimization.md](references/description-optimization.md) |
| Run behavioral blind tests, compare versions, or investigate recurring regressions | [eval-framework.md](references/eval-framework.md) |
| Create, modify, or review supporting executable scripts | [script-design.md](references/script-design.md) |

## Choose validation by scope

- On every change, check placement, platform assumptions, frontmatter, links, rule consistency, and wording. Validate the name against the naming pattern, confirm that the directory and title match, and verify that invocation references and evaluation metadata use the current name. For capability-dependent workflows, [test capability differences](references/eval-framework.md#platform-coverage) and report which environments were actually tested.
- For installed skills, verify a rename at each in-scope installation: compare each installed file with its intended source and check that the old entry is absent. Check the directory entry itself so dangling links fail the check (POSIX shell: `test ! -e "$old" && test ! -L "$old"`).
- Apply the verification rules above to this work and check that the target workflow covers deterministic checks, their limits, full independent review, and assessment of each finding. Verify that clean results still lead to review and that improvement opportunities respect the original task's permissions.
- For new or changed triggers, routing, permission boundaries, or execution order, add or update reusable cases and run the affected [behavioral blind tests](references/eval-framework.md#behavioral-blind-tests). Keep the cases and report why any tests could not run.
- Use formal evaluation for broad or high-impact changes when targeted tests are insufficient.
