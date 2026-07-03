# orchestration

Guarded task-loop orchestration assets for running AI-assisted implementation work inside an isolated container while preserving reviewable git history.

## What is here

- `run-task-loop-guarded.sh`: host-side guarded runner entry point.
- `guarded-container/`: container image and entrypoint used by the runner.
- `docs/`: PRD, task plan, and ADRs for this subproject.

## Usage

```bash
bash run-task-loop-guarded.sh
```

See [PROJECT.md](./PROJECT.md) for the fuller project handbook and operational notes.
