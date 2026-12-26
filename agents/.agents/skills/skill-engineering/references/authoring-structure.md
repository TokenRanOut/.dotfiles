# Authoring Structure

## When to read this reference

Read this reference when structuring a skill, consolidating existing instructions, or deciding which instructions to move out of `SKILL.md`.

## Keep the workflow easy to follow

- Build on real examples and project materials. Include domain conventions, project knowledge, and non-obvious failure modes; omit basic tutorials and repeated global rules.
- Choose sections that serve the task rather than imposing a fixed template. Give a default approach and state when to use alternatives. Be precise about steps whose order matters, and leave room for judgment where multiple approaches work.
- State reusable constraints learned from failures or corrections. Explain when they apply and why when the reason is necessary to use them correctly.
- Use declarative sentences for explanations. Do not turn headings, facts, or examples into commands.

## Platform-specific details

- Keep capability selection, required outcomes, authorization and stopping conditions in the shared entry point. A missing optional integration must leave the portable workflow understandable.
- Put substantial platform-specific procedures in a local `references/<platform>.md` file. Link it where the platform is selected, state when to read it, and keep exact commands, tool names and limits there. A short optional example can stay inline.
- Add integrations only for concrete needs. Avoid cross-skill file paths, cyclic loading and speculative adapters. Moving a mandatory platform call into a reference does not make the skill portable.

## Preserve meaning across edits

- Integrate a change where the existing instruction governs the decision. Replace superseded wording there and update affected references instead of appending a second version.
- Merge passages only where they express the same rule. For each shortened or removed passage, locate every still-valid condition, exception, timing constraint, and outcome in the revision. Check that moving a rule into a reference still makes it available when needed.
- Apply the same comparison when designing skills that revise user material. For example, merging two descriptions of one trigger must preserve a distinct second trigger, even when the requested edit concerns only a duration.

## Give each file a clear purpose

- Keep rules together if separating them makes the workflow hard to understand. Judge length by what a typical task must read before it can proceed, not by a line limit.
- Move specialized examples and procedures to references. Avoid duplicating workflows, and resolve relative links from the file that contains them.
- Declare which skill owns a shared responsibility. Reuse applicable skills already loaded rather than repeating their instructions.
- Add scripts or templates only when they improve reliability or provide concrete reuse.
