# Guarded Task Loop

Glossary for the orchestration subproject that isolates agent execution from the user's live checkout while preserving reviewable git history.

## Language

**Principal Checkout**:
The user-controlled repository checkout from which the guarded runner is launched. It stays untouched by guarded task imports until the user manually merges or cherry-picks them.
_Avoid_: Main worktree, real repo

**Leased Worktree**:
A `treehouse`-managed checkout reserved for one guarded run and used as the host-side import target for agent-produced patches.
_Avoid_: Runner repo, temp clone

**Snapshot Repository**:
A disposable standalone git clone created from the leased worktree and mounted into the container for execution. It is the only repository the agent can modify directly.
_Avoid_: Sandbox mount, container repo copy

**Guarded Runner**:
The host orchestration flow implemented by `run-task-loop-guarded.sh` that leases a worktree, launches the hardened container, imports patches, and stops for review.
_Avoid_: Task loop, automation

**Artifact Directory**:
The narrow host path shared with the container for prompts, selected task metadata, exported patches, and optional logs.
_Avoid_: Shared volume, output folder

**Integration Branch**:
The named branch created in the leased worktree, using the `agent/<task-id>-<timestamp>` pattern, that receives imported patch history for review and later merge.
_Avoid_: Result branch, merged branch

## Implementation Discoveries

- The default `GUARD_NETWORK_MODE=none` is safe, but it prevents hosted Codex from reaching remote APIs. For the current OpenAI-backed Codex path, real runs require an explicit network override such as `GUARD_NETWORK_MODE=bridge`.
- A guarded task running inside the container cannot validate host-only prerequisites like `treehouse` or the host Docker CLI because those tools are intentionally outside the container boundary. End-to-end orchestration validation must therefore be initiated and judged from the host runner, not from an in-container follow-up task.
- Multi-task guarded execution must not reuse a leased worktree across tasks. Each successful task needs its imported branch merged into the principal checkout, then the next task must begin from a fresh lease so task-plan changes are selected from clean updated state.
