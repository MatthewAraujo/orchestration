# T2 Context

## Task

Implement the host-side guarded runner behavior in `run-task-loop-guarded.sh` and close the remaining black-box coverage gaps for the single-task guarded orchestration contract.

## Related PRD Acceptance Criteria

- `AC-1`: keep the guarded entry point separate from the existing unsafe path.
- `AC-2`: require a leased `treehouse` worktree and avoid a writable mount of host repo state.
- `AC-3`: invoke Docker with hardened defaults.
- `AC-4`: import exported patches into a named `agent/<task-id>-<timestamp>` branch.
- `AC-5`: stop after one import and print explicit follow-up commands.
- `AC-7`: cover host-side orchestration behavior with black-box shell tests.

## Relevant Prior Summaries

- `T1`: the fake-`PATH` black-box seam already exists in `tests/run-task-loop-guarded.bash`, and it already covers lease invocation plus the manual-stop behavior.

## Files Likely Affected

- `run-task-loop-guarded.sh`
- `tests/run-task-loop-guarded.bash`
- `docs/TASKS.md`
- `docs/task-runs/T2-summary.md`

## Test-First Plan

1. Extend the black-box harness with the missing metadata failure case.
2. Run the test to confirm the current host script does not yet enforce that contract.
3. Update the host script minimally to enforce the artifact contract and keep the current success path green.
4. Re-run the targeted test suite and syntax checks.

## Constraints

- Stay within `T2` scope only; do not start container-asset work from `T3`.
- Keep verification black-box and CLI-oriented.
- Load no additional project docs unless the implementation blocks on them.

## Risks

- The repository already contains a mostly implemented guarded runner, so this run must focus on closing the documented T2 gap rather than drifting into T3.
- Tightening artifact validation could break the current success stub unless the test harness models the expected metadata correctly.

## Definition of Done

- The guarded host runner passes black-box tests for success, dirty checkout rejection, missing patches, and missing task commit metadata.
- `run-task-loop-guarded.sh` passes `bash -n`.
- `docs/TASKS.md` and the task summary record the completed T2 run.
