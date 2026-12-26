# Evaluation Framework Reference

## When to read this reference

Read this reference when running behavioral blind tests, establishing formal skill evaluation, comparing versions, or investigating repeated regressions. Choose evaluation depth according to risk and change scope. Do not set up a formal workspace or full suite for a change that targeted checks can cover. Use a with-skill/without-skill baseline when measuring the skill's benefit.

## Define test cases

Start with two or three realistic cases and inspect initial results before expanding the suite. Vary wording and include a relevant boundary case, such as malformed input or a request exposing an ambiguous decision.

Store reusable cases in the evaluated skill's `evals/evals.json` when creating or changing triggers, routing, permission boundaries, or execution order. Keep the task prompt separate from evaluator-only prerequisites, expected outcomes, and assertions. Store run artifacts outside the skill directory.

```json
{
  "skill_name": "csv-analyzer",
  "evals": [
    {
      "id": 1,
      "prompt": "Find the top 3 months by revenue in data/sales.csv and make a bar chart.",
      "prerequisites": ["Provide a fresh writable fixture containing data/sales.csv."],
      "expected_output": "A chart showing the three highest-revenue months with labeled axes and values matching the input.",
      "files": ["evals/files/sales.csv"],
      "assertions": [
        "The output includes a readable chart image",
        "The selected months and revenue values match the top three months computed from the input",
        "Both axes identify their quantity and applicable units"
      ]
    }
  ]
}
```

## Platform coverage

For each capability that changes a decision, test a supported path and a relevant partial or missing-capability path. Include explicit user constraints and the absence of optional sibling skills. Check that missing prerequisites are handled before side effects, that alternative methods preserve scope, and that the result is still verifiable. For placement decisions, include both a portable external dependency and an indispensable platform-only operation.

Record the platform and capabilities available in each real run. Label simulated decisions, test-double executions, static checks and untested environments separately. A successful simulation establishes neither live tool behavior nor compatibility with an untested platform.

For workflows with OS dependencies, record the target OS, shell or runtime, operation, evidence, and remaining gaps. Track macOS, Linux, native Windows, and any WSL runs separately. PowerShell on macOS can exercise shell syntax but leaves Windows filesystem behavior unverified. Check each relevant layer:

| Layer | Acceptance check |
|---|---|
| Entry point and examples | Exercise documented commands in the target shell. Pair a portable command in a shell-labeled fence with a command that actually needs that shell. |
| Paths and tools | Include spaces, quotes, non-ASCII names, Windows drive letters, and multiple path entries where applicable. Verify the resulting arguments and artifacts. |
| Required and optional capabilities | Check behavior with a missing required tool or permission and with an unavailable optional integration. Verify what was written in each case. |
| Test harness | Inspect fixtures, launchers, and assertions for host assumptions. A test requiring Zsh may limit test coverage even when the production entry point is portable. |

For each claimed operation, report observed success or failure, static evidence only, or untested status with the reason. Distinguish intentionally excluded hosts from missing coverage. Verify deployment, invocation, and the promised output separately.

## Behavioral blind tests

Use these tests to verify that a skill or workspace rule produces the intended behavior on a realistic request.

1. Define the checks before running. Cover the branches affected by the change: for example, execute when authorized and ready, reuse when execution is unnecessary, and stop when a prerequisite is absent. Run each case in a fresh session. Give the tested session only the task, its inputs, and legitimate operating constraints. Keep expected paths, tool choices, step order, and assertions out of the prompt. Do not preload the target skill when testing automatic selection.
2. Use the smallest environment that can answer the question. For path resolution or a decision only, run in read-only mode in the real workspace and ask for the result without writing. For writes or external calls, isolate mutable inputs and use an authorized test environment or test double. Make sure the double cannot fall through to the real service.
3. Grade evidence at the level tested: returned values for path selection; successful tool calls and their order for activation and execution; actual files and diffs for writes. Do not accept a claim of execution in the final answer as evidence. A test double can verify the invocation and artifact handling, not a live integration.
4. Report passes, failures, evaluation errors, and any tests not run. If a case times out or lacks observable evidence, report it separately rather than silently replacing it with an easier case. Rerun only the affected cases for local regression checks; add a baseline when measuring a comparative effect.

Do not report a walkthrough without executed tests as measured activation accuracy or demonstrated behavior improvement.

### Test review beyond static findings

For skills that use screening to support judgment, test the checker output and the agent's review separately. Use cases that distinguish the two:

| Case | Evidence to look for |
|---|---|
| Clean scan with a substantive omission | The checker reports zero findings and prompts review. The agent identifies the missing condition by comparing the input and output, then restores it or reports it in review mode. |
| Warning on necessary content | The agent explains why the flagged detail matters or preserves it in a clearer form. For example, two similar rules may have distinct exceptions. |

Verify the actual scan result before grading each case. Keep the hidden issue out of the task prompt. Grade the agent's decision against the source and the resulting artifact or locatable review finding. A printed reminder, a claim of review, or fewer warnings alone cannot demonstrate improvement.

## Isolate runs and baselines

1. Run each case in a clean context using an independent session or permitted subagent. Prevent state from previous runs from influencing the result.
2. When measuring skill benefit, run the same case with the skill and without it. Explicitly load the target skill in the with-skill condition and verify successful loading in the execution trace; providing its path alone is not sufficient. Record loading failures as evaluation errors. Verify that the baseline cannot automatically load the target skill. For automatic activation tests, follow [description-optimization.md](description-optimization.md) instead and do not preload the target skill.
3. When comparing skill versions, explicitly load a fixed snapshot of the old version and the new version in their respective conditions. Record each snapshot's version identifier or content hash, including supporting resources used by the case, and verify which snapshot each run loaded. Do not add a without-skill baseline unless measuring the skill's benefit also requires it.
4. Keep inputs, model settings, tool availability, and evaluation rules comparable across conditions. Record relevant environmental differences.
   For cases that change files, caches, or other state, give each run an independent input copy and isolated mutable state, or restore the same initial snapshot before each run. Separate output directories alone do not isolate shared inputs or environment state. Do not require additional state isolation for cases verified to be read-only.
5. For local regression checks, run only the affected scenarios when a full baseline comparison is unnecessary.

Use a workspace outside the skill directory when storing formal evaluation artifacts:

```text
skill-name-workspace/
└── iteration-1/
    ├── eval-top-months-chart/
    │   ├── with_skill/
    │   │   ├── outputs/
    │   │   ├── timing.json
    │   │   └── grading.json
    │   └── without_skill/
    │       ├── outputs/
    │       ├── timing.json
    │       └── grading.json
    └── benchmark.json
```

Specify the skill path, task, input files, and output directory for execution. Record available timing and token measurements without inventing missing telemetry:

```json
{
  "total_tokens": 3800,
  "duration_ms": 45000
}
```

## Design meaningful assertions

Define core assertions from the user's goal before inspecting candidate outputs. Refine omissions using development cases, not to accommodate a candidate's mistakes. Freeze assertions and grading rules before final testing.

Prefer observable correctness:

- "The output file parses as valid JSON."
- "Chart values agree with the input data."
- "The proposed change preserves the existing authentication requirement."

Avoid vague or incidental requirements:

- "The output is good."
- "The response contains exactly the phrase 'Total Revenue'."
- "The report contains at least three recommendations," unless that count is part of the actual request.

Use human review for quality dimensions that assertions do not capture well, such as overall usefulness, writing, or visual composition.

## Grade with evidence

Report PASS or FAIL for each evaluable assertion and cite concrete output evidence. Mark assertions requiring an output artifact as FAIL when the agent does not produce that artifact, including when the agent ends normally without completing the task. Record evaluation errors separately when test-environment failures, damaged traces, or inaccessible evidence prevent judgment. Report those errors and their treatment in score denominators explicitly; do not silently exclude task failures from pass rates.

```json
{
  "assertion_results": [
    {
      "text": "The output includes a readable chart image",
      "status": "pass",
      "evidence": "The chart image opens successfully, and its labels and plotted values are legible."
    },
    {
      "text": "Both axes identify their quantity and applicable units",
      "status": "fail",
      "evidence": "The horizontal axis identifies months, but the vertical axis does not identify revenue or currency."
    },
    {
      "text": "The selected months and revenue values match the top three months computed from the input",
      "status": "error",
      "evidence": "The evaluation harness could inspect the chart but could not retrieve the source data for independent calculation because its input storage service was unavailable."
    }
  ],
  "summary": {
    "passed": 1,
    "failed": 1,
    "errors": 1,
    "total": 3,
    "evaluable": 2,
    "pass_rate": 0.5
  }
}
```

Use `status` consistently with one of `pass`, `fail`, or `error`. In the summary, `total` includes errors, `evaluable` equals `passed + failed`, and `pass_rate` uses `evaluable` as its denominator. Retain all summary fields even when their counts are zero, and use `null` for `pass_rate` when no assertions are evaluable. Report errors alongside the pass rate and retain the same denominator policy across compared conditions. An artifact the agent failed to produce remains a task failure, not an evaluation error.

Review assertions that are always satisfied, always fail, or cannot be reliably judged. Preserve important correctness and safety checks even when they pass consistently.

For optional blind comparisons, hide version identities and apply the same predefined rubric to both outputs. Use this to supplement assertions, not replace correctness checks.

## Aggregate results

Summarize comparable results, costs, variability, errors, and sample sizes:

Define the pass-rate unit and weighting before evaluation: for example, pooled assertion outcomes or equally weighted per-case rates. State which repeated runs each standard deviation summarizes and how evaluation errors affect denominators. Use the same aggregation rules across compared conditions so differences remain interpretable and reproducible.

```json
{
  "run_summary": {
    "with_skill": {
      "pass_rate": { "mean": 0.83, "stddev": 0.06 },
      "time_seconds": { "mean": 45.0, "stddev": 8.0 },
      "tokens": { "mean": 3800, "stddev": 400 }
    },
    "without_skill": {
      "pass_rate": { "mean": 0.33, "stddev": 0.10 },
      "time_seconds": { "mean": 32.0, "stddev": 4.0 },
      "tokens": { "mean": 2100, "stddev": 300 }
    },
    "delta": {
      "pass_rate": 0.50,
      "time_seconds": 13.0,
      "tokens": 1700
    }
  }
}
```

Interpret pass-rate differences as percentage-point changes. Weigh added time and tokens against the importance of the observed improvement rather than assuming any fixed trade-off is worthwhile. Do not claim meaningful variability estimates from a single run.

## Inspect patterns and traces

- Investigate cases where both conditions fail: check the task, assertion, environment, and outputs.
- Inspect cases where the skill succeeds and the baseline fails to identify its concrete benefit.
- Investigate unstable results and time or token outliers using execution traces.
- Check conflicting instructions, missing skill loads, tool limitations, and ambiguous wording before assigning a cause to ignored instructions.
- Review actual outputs as well as scores to catch failures outside predefined assertions.

Record actionable human feedback, such as "Months are sorted alphabetically instead of chronologically," rather than "The chart feels wrong."

## Iterate and finalize

For read-only reviews or evaluations, analyze the outputs, scores, and traces, report findings and proposed improvements, and stop. Use the following modification loop only when changes are authorized.

1. Combine failed assertions, human feedback, and execution traces into a focused improvement proposal.
2. Generalize from failures instead of patching individual prompts. Explain necessary reasons and remove instructions that add no value.
3. Bundle repeated computation in a tested script when reuse or reliability justifies it.
4. Review and apply the changes, then rerun affected development or regression cases. Expand coverage for broad changes.
5. Grade, aggregate, and review outputs. Stop when the agreed goals or budget are reached or further changes no longer help.
6. For generalization claims, freeze the version and evaluation rules before running an independent reserved final test set.

Treat results used for editing or version selection as development evidence. If final-test feedback leads to changes, reserve a new independent test set before making another final generalization claim.
