# Deepen Guarded Run Iteration

Status: ready

## Summary

Collapse one guarded task iteration into a deep module that owns artifact setup, leased worktree handling, snapshot preparation, guarded container execution, patch import, merge, and lease release.

## Why This Scope Exists

- `run-task-loop-guarded.sh` currently carries one wide module with globals spanning scope selection, branch checks, artifact directories, docker arguments, patch import, and merge flow.
- Failure handling is spread across the main loop, cleanup trap, and individual helper functions.
- The repo already has real adapters at the infrastructure seam: git, treehouse, and docker.

## Files In Play

- `run-task-loop-guarded.sh`
- `guarded-container/entrypoint.sh`
- `tests/run-task-loop-guarded.bash`

## Validation

- `bash -n run-task-loop-guarded.sh`
- `bash -n guarded-container/entrypoint.sh`
- `bash tests/run-task-loop-guarded.bash`

## T1 — Freeze one iteration as the public contract

Status: ready

Capture the observable contract for one guarded iteration, including artifact-directory expectations, merge-back behavior, patch import failures, and lease-release guarantees.

## T2 — Extract iteration state into one deep module

Status: planned

Group iteration-specific state and logic so one module owns the full step sequence from artifact preparation through merge-back, rather than leaking globals across unrelated helpers.

## T3 — Push infrastructure calls behind explicit adapters

Status: planned

Concentrate git, treehouse, and docker command construction behind narrow adapters so the guarded iteration module can focus on orchestration rules instead of shell argument assembly.

## T4 — Simplify loop and cleanup flow

Status: planned

Reduce the top-level runner to scope selection plus iteration scheduling, keeping cleanup and failure rules local to the deepened iteration module.
