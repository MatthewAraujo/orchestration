# T4 Context

## Task

Document how to invoke the guarded runner, how review and merge work after import, and which safety guarantees and limitations apply to the implemented flow.

## Related PRD Acceptance Criteria

- `AC-1`: the guarded entry point exists under `orchestration/` and the old runner remains unchanged.
- `AC-5`: one invocation stops after one imported task and prints explicit review, merge, and `treehouse return` commands.
- `AC-6`: the guarded flow has a default Codex-compatible image and agent command with environment overrides.

## Relevant Prior Summaries

- `T2`: the host runner now requires exported patches, `selected-task-id.txt`, and `last-commit-message.txt`, then imports into an `agent/<task-id>-<timestamp>` branch and prints follow-up commands.
- `T3`: the container helper and Docker image are implemented, the image build passed, and exported patch history must always include `last-commit-message.txt`.

## Files Likely Affected

- `PROJECT.md`
- `docs/PRD.md`
- `docs/adr/0001-guarded-task-loop-container.md`
- `run-task-loop-guarded.sh`
- `tests/run-task-loop-guarded.bash`

## Test-First Plan

- Add a black-box test for `run-task-loop-guarded.sh --help` so the usage contract is executable.
- Implement concise help output that reflects the current guarded workflow and key overrides.
- Update the docs to match the implemented help text and current runtime behavior.

## Constraints

- Stay within `T4`; do not change orchestration behavior beyond a narrow operator-facing help surface if needed.
- Keep documentation concise and aligned with the current script and container helper behavior.
- Stop after this one task and write the summary and commit-subject artifact.

## Risks

- Documentation drift if the docs describe the intended design instead of the implemented flags and artifacts.
- Over-documenting speculative future behavior instead of the current contract.

## Definition of Done

- Operator-facing documentation explains invocation, review/import flow, safety boundaries, overrides, and current limitations.
- Any added help text matches the docs and is covered by a test.
- `docs/TASKS.md` and `docs/task-runs/T4-summary.md` reflect the actual outcome of this run.
