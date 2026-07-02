# T2 Summary

## Status

done

## What Changed

- Added a black-box failure case for missing `last-commit-message.txt` export metadata.
- Updated the guarded host runner to require that commit-subject artifact whenever patches are exported.
- Corrected the default guarded container context path to match the actual repository layout.
- Marked `T2` done and promoted `T3` to `ready`.

## Files Changed

- `tests/run-task-loop-guarded.bash`
- `run-task-loop-guarded.sh`
- `docs/TASKS.md`
- `docs/task-runs/T2-context.md`
- `docs/task-runs/T2-summary.md`

## Tests Added or Updated

- Added black-box coverage for the case where the guarded container exports patches but omits `last-commit-message.txt`.
- Updated the success-path stub to emit the commit-subject artifact expected by the host contract.

## Commands Run

```bash
bash tests/run-task-loop-guarded.bash
bash tests/run-task-loop-guarded.bash
bash -n run-task-loop-guarded.sh
bash -n tests/run-task-loop-guarded.bash
```

## Validation Result

- `bash tests/run-task-loop-guarded.bash`: failed first on the new missing-metadata case, then passed after the host runner check was added.
- `bash -n run-task-loop-guarded.sh`: passed.
- `bash -n tests/run-task-loop-guarded.bash`: passed.

## Decisions Made

- Enforced commit-subject metadata at the host import boundary so guarded runs must leave both reviewable patch history and the task-loop commit subject artifact.
- Kept this run in `T2` scope only; no container-entrypoint behavior or image-build work from `T3` was changed.

## Follow-up Needed

- `T3` is now the next runnable task.
- `T3` should verify the remaining container-asset contract and optional image-build path using the now-stricter host runner behavior.

## Context for Next Task

- The host runner already rejects missing patch exports and missing commit-subject metadata before import.
- The black-box harness can now simulate container success, missing patches, missing metadata, and dirty-checkout rejection without new fixtures.
