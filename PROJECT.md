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
- `./guarded-container/`: default Codex-compatible image and entrypoint used by the guarded runner.

## Guarded Runner Usage

Run the guarded path from this subproject with:

```bash
bash run-task-loop-guarded.sh
```

Preconditions:

- the current checkout must be clean;
- `docs/TASKS.md` or `docs/tasks/*.md` must contain at least one runnable `Status` marker;
- `treehouse` and `docker` must be available.

The runner processes one task by default, or up to a caller-selected task limit with `--max-tasks <n>`. For each successful task it:

- leases an isolated worktree through `treehouse`;
- clones that worktree into a disposable snapshot repository for the container;
- builds `skills-guarded-task-loop:latest` on demand from `guarded-container/`;
- imports exported patches into `agent/<task-id>-<timestamp>` in the leased worktree;
- merges that imported branch back into the principal checkout;
- returns the lease and starts the next task from a fresh clean leased worktree when runnable work remains and the task limit has not been reached;
- stops when no runnable tasks remain, the task limit is reached, or a guarded run fails.

Useful overrides:

- `GUARD_IMAGE_TAG`, `GUARD_IMAGE_CONTEXT`, `GUARD_DOCKERFILE`
- `GUARD_NETWORK_MODE`
- `CONTAINER_AGENT_CMD`
- `TREEHOUSE_CMD`, `DOCKER_CMD`
- `RUN_ROOT`

By default, the runner resolves `guarded-container/` relative to its own script location, so you can invoke it from another repository without manually setting `GUARD_IMAGE_CONTEXT` or `GUARD_DOCKERFILE`.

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

The guarded runner also exposes:

```bash
bash run-task-loop-guarded.sh --help
```

for a concise operator-facing summary of the runtime contract and supported overrides.

Use `--max-tasks <n>` to process more than one task in a single invocation while keeping a hard stop after `n` tasks.

## Operational Caveats

- Only git history crosses back from the container boundary; untracked build artifacts and caches do not persist unless they are committed and exported as patches.
- The container runs with `--network none` by default, `--cap-drop=ALL`, `--security-opt no-new-privileges`, a non-root user, and resource limits.
- Hosted Codex runs need an explicit network override such as `GUARD_NETWORK_MODE=bridge`; the default `none` mode blocks remote model access by design.
- Successful runs require both exported patches and task metadata artifacts, including `selected-task-id.txt` and `last-commit-message.txt`.
- Each successful task is merged back into the principal checkout before the next task starts, then the next iteration begins from a fresh leased worktree.
- The runner leaves artifacts under `${TMPDIR:-/tmp}/guarded-task-loop/` and refreshes a `latest` symlink for inspection.
- Live orchestration validation must be driven from the host runner. A task executing inside the guarded container cannot itself verify host-only prerequisites such as `treehouse` or the host Docker CLI.

## Related Docs

- [Workflow](./WORKFLOW.md)
- [Parent Workflow](../WORKFLOW.md)
- [Context](./CONTEXT.md)
- [PRD](./docs/PRD.md)
- [Task Plan](./docs/TASKS.md)
- [ADRs](./docs/adr/)
