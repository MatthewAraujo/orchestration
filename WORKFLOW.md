# Orchestration Workflow

This subproject follows the parent workflow locally so guarded runs can rely on repository files only.

## Required Sequence

For meaningful changes, use:

`PROJECT.md -> CONTEXT.md -> grill-with-docs -> to-prd -> task-planner -> tdd`

For narrowly scoped follow-up fixes where the requirement is already explicit and the relevant PRD and task plan already exist, the implementation may continue directly from:

`PROJECT.md -> CONTEXT.md -> docs/PRD.md -> docs/TASKS.md -> tdd`

## Planning Artifacts

- `PROJECT.md`: stable handbook for this orchestration subproject.
- `CONTEXT.md`: evolving project memory, terminology, and known risks.
- `docs/PRD.md`: accepted behavior and safety contract for the guarded runner.
- `docs/TASKS.md`: implementation plan and task-status record for the guarded runner.
- `docs/adr/`: durable architectural decisions for this subproject.

## Implementation Rules

- Read `docs/PRD.md` and `docs/TASKS.md` before changing code.
- Keep the existing host-native task runner outside this subproject unchanged.
- Prefer small shell changes with explicit failure checks.
- Keep the guarded container contract limited to one task per guarded run. If the host runner loops across multiple tasks, each iteration must start from a fresh leased worktree after merging the previous imported branch into the principal checkout.
- Treat the principal checkout as read-only from the guarded workflow's perspective.
- Validate shell changes with `bash -n` and the repository black-box tests when feasible.

## Documentation Rules

- Keep repository-local paths accurate. Do not describe this subproject as `orchestration/...` from inside the subproject itself.
- Record long-lived design decisions in `docs/adr/`.
- Update `PROJECT.md` for stable operational changes and `CONTEXT.md` for durable discoveries, risks, or rationale.

## Validation Expectations

Prefer this order:

1. `bash -n run-task-loop-guarded.sh`
2. `bash -n guarded-container/entrypoint.sh`
3. `bash tests/run-task-loop-guarded.bash`
4. targeted live validation with real `treehouse`, `docker`, and Codex when the checkout and task plan are in a safe state

For the full workflow definition that this local file mirrors, see `../WORKFLOW.md`.
