# Deepen Black-Box Harness

Status: ready

## Summary

Turn the guarded-runner test harness into a deeper module so repo fixtures, fake adapters, and status transitions compose cleanly without reimplementing production rules in each scenario.

## Why This Scope Exists

- The test file carries multiple repo builders for legacy plans and feature scopes.
- The Docker stub owns a second copy of runnable-task selection and feature-status mutation logic.
- New scenarios currently grow by copying setup and fake behavior rather than composing a reusable harness.

## Files In Play

- `tests/run-task-loop-guarded.bash`
- `run-task-loop-guarded.sh`

## Validation

- `bash tests/run-task-loop-guarded.bash`

## T1 — Freeze the harness seams that matter

Status: ready

Identify the fixture builders, fake adapters, and assertions that are truly part of the black-box interface, then lock them down with existing scenario coverage so the refactor preserves behavior.

## T2 — Extract reusable fixture builders

Status: planned

Collapse the repository setup helpers into a smaller set of builders that can express legacy-plan and feature-scope cases without copying whole repo definitions.

## T3 — Remove duplicated workflow rules from the Docker fake

Status: planned

Replace local task-selection and status-update logic in the fake adapter with the shared scope-plan seam or a single reusable helper so production and test rules stop drifting apart.

## T4 — Add new scenarios by composition

Status: planned

Reshape the remaining tests so new cases assemble builders and fake modes instead of copying long scenario setup blocks.
