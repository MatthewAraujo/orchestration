# Deepen Scope Plan Module

Status: ready

## Summary

Concentrate feature-scope and legacy task-plan parsing, task selection, and status transitions into one deep module so the guarded runner and the black-box harness stop carrying separate markdown rules.

## Why This Scope Exists

- The guarded runner currently owns multiple AWK fragments for runnable-plan discovery and feature-scope gating.
- The black-box harness reimplements the same rule set inside the Docker stub.
- The `features/*.md` workflow is becoming the public interface of the repository, so its implementation needs one source of truth.

## Files In Play

- `run-task-loop-guarded.sh`
- `tests/run-task-loop-guarded.bash`
- `docs/PRD.md`
- `docs/TASKS.md`

## Validation

- `bash -n run-task-loop-guarded.sh`
- `bash tests/run-task-loop-guarded.bash`

## T1 — Freeze the scope-plan contract with coverage

Status: ready

Document the exact feature-scope and legacy-plan behaviors that must survive the refactor, then extend the black-box coverage around runnable-task selection, multiline statuses, feature top-level status transitions, and legacy fallback.

## T2 — Extract one scope-plan module for reads

Status: planned

Move status normalization, feature-scope parsing, runnable-task discovery, and branch-slug derivation behind one module so the guarded runner reads scope state through one seam instead of multiple inline AWK fragments.

## T3 — Route writes through the same seam

Status: planned

Move task completion updates and top-level feature status transitions behind the same module so the black-box harness and the guarded flow stop mutating `features/*.md` through separate implementations.

## T4 — Delete shallow rule copies and refresh operator docs

Status: planned

Remove dead parsing fragments from the runner and the test harness, then refresh repository docs so the feature-file contract points at the new module as the implementation source of truth.
