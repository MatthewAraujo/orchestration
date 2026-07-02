# Orchestration Subproject

This subproject contains guarded task-loop orchestration assets used to run AI-assisted implementation work inside a safer container boundary.

## Structure

- `AGENTS.md`: repository-level operating rules for Codex.
- `WORKFLOW.md`: required workflow sequence and guardrails.
- `run-task-loop-guarded.sh`: guarded host runner entry point.
- `guarded-container/`: container image and entrypoint used by the guarded runner.
- `docs/`: PRD, task plan, and ADRs for this orchestration subproject.

## Current Automation Assets

- `../scripts/run-task-loop.sh`: existing host-native task loop that runs an agent directly in the current checkout.
- `./run-task-loop-guarded.sh`: guarded task runner that leases a disposable `treehouse` worktree, runs the agent inside a hardened container, and imports results back as patch-based git history.

## Development Conventions

- Repository documentation is in English.
- Workflow changes for this subproject must follow `grill-with-docs -> to-prd -> task-planner -> tdd`.
- New durable workflow decisions should be recorded in `docs/adr/`.
- Prefer small shell automation with explicit failure checks over broad orchestration frameworks.

## Validation

There is no global build system for this repository today.

Guarded task-loop changes are expected to be validated with:

- repository-local shell tests under `tests/`;
- direct script execution against stubbed `treehouse` and `docker` commands;
- targeted `bash -n` syntax checks for shell scripts;
- optional `docker build` verification for the guarded runner image.

## Related Docs

- [Parent Workflow](../WORKFLOW.md)
- [Context](./CONTEXT.md)
- [PRD](./docs/PRD.md)
- [Task Plan](./docs/TASKS.md)
- [ADRs](./docs/adr/)
