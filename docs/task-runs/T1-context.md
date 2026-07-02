# T1 Context

## Task

Establish the repository-local black-box test seam for the guarded runner using stubbed `treehouse` and `docker` commands.

## Related PRD Acceptance Criteria

- `AC-7`: provide automated black-box verification for the guarded script contract.
- Supporting coverage for `AC-2` and `AC-3` is acceptable only where it helps prove the seam shape, but this task must not expand into full guarded-runner implementation work.

## Relevant Prior Summaries

None.

## Files Likely Affected

- `tests/run-task-loop-guarded.bash`
- `docs/TASKS.md`
- `docs/task-runs/T1-summary.md`

## Test-First Plan

1. Run the existing black-box test to confirm the current seam baseline.
2. Add one small seam-focused assertion around the stubbed CLI interaction.
3. Re-run the black-box test suite.

## Constraints

- Stay within `T1` scope only; do not advance `T2` host-runner behavior or container asset work.
- Keep the test black-box and CLI-oriented.
- Do not rely on prior chat history.

## Risks

- The repository already contains implementation beyond the original T1 stopping point, so this run must avoid drifting into later tasks.
- Tightening the harness too aggressively could accidentally lock in behavior meant for later task decisions.

## Definition of Done

- The guarded runner has a repository-local black-box test seam driven by fake `PATH` tooling.
- The seam is validated by a passing test run.
- `docs/TASKS.md` and the task summary reflect that T1 is complete.
