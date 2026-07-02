# T3 Context

## Task

Implement and verify the guarded container asset contract for the next-task runner. `T3` covers the hardened image and container helper behavior, not broader documentation polish.

## Related PRD Acceptance Criteria

- `AC-3`: guarded flow uses Docker hardening defaults and a non-root runtime.
- `AC-4`: guarded flow exports `git format-patch` output plus task metadata.
- `AC-6`: guarded flow provides a default Codex-compatible image and agent command with override hooks.
- `AC-7`: repository includes automated black-box verification for the guarded script contract.

## Relevant Prior Summaries

- `docs/task-runs/T2-summary.md`: host runner already rejects missing exported patches and missing `last-commit-message.txt`, and the black-box harness can simulate guarded container outcomes.

## Files Likely Affected

- `tests/run-task-loop-guarded.bash`
- `guarded-container/entrypoint.sh`
- `guarded-container/Dockerfile`
- `docs/TASKS.md`
- `docs/task-runs/T3-summary.md`

## Test-First Plan

1. Add one failing behavior test around the missing container-side export/metadata contract.
2. Implement the minimum entrypoint or runner change needed to satisfy that behavior.
3. Run the guarded shell tests and syntax checks for the updated shell assets.
4. Attempt a guarded image build if Docker is available and the local environment allows it.

## Constraints

- Stay within `T3`; do not start `T4` documentation cleanup.
- Keep the existing host-native task runner unchanged.
- Preserve the principal checkout safety boundary and one-task-per-run behavior.
- Use repository files only; no prior chat history.

## Risks

- Container and host can drift if the entrypoint does not enforce the same artifact contract the host imports require.
- Test coverage that only stubs Docker can miss entrypoint-specific regressions unless the entrypoint itself is exercised.
- Docker build validation may be unavailable on the current machine and should not block a correct shell-level implementation.

## Definition of Done

- Container assets are covered by tests for the relevant export/metadata contract.
- Any missing contract enforcement is implemented with minimal shell changes.
- Relevant shell tests and syntax checks pass.
- `docs/TASKS.md` and the `T3` summary reflect the actual outcome of this run.
