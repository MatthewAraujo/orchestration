# ADR 0001: Guarded Task Loop Uses Ephemeral Container and Patch Import

## Status

Accepted

## Context

The parent repository already provides `scripts/run-task-loop.sh`, which runs an agent directly against the current checkout with approvals and sandboxing bypassed. The desired replacement path must reduce host risk without changing the core workflow of selecting one task from `docs/TASKS.md`, implementing it, and producing reviewable git history.

Several boundary options were considered:

- keep the current host-native execution model and rely on prompt instructions;
- use a devcontainer with a writable bind mount of the real repository;
- use a reusable `treehouse` worktree as the execution directory;
- run the agent in an ephemeral container and allow only exported git history back to the host.

## Decision

The guarded workflow will:

1. lease an isolated worktree through `treehouse`;
2. create a disposable container-local repository copy from that worktree;
3. run the agent inside a hardened ephemeral Docker container with network disabled by default;
4. export results only as `git format-patch` output and task metadata;
5. import the patch series into a named integration branch in the leased worktree;
6. merge the imported branch back into the principal checkout when the guarded task succeeds;
7. return the used lease and, if the caller-selected task limit has not been reached, start the next task from a fresh leased worktree.

The existing host-native script remains available as the explicit unsafe path.

## Consequences

### Positive

- The agent no longer receives writable access to the user’s live checkout.
- Persistence across the boundary becomes explicit, inspectable git history.
- Task-plan updates affect the next task selection only after a successful merge back into the principal checkout.
- The runtime remains practical on the current machine because Docker and `treehouse` are already installed.

### Negative

- The guarded flow is slower and more complex than the host-native path.
- Container-created caches and untracked build artifacts do not survive unless later designed as an explicit feature.
- The host runner becomes more complex because it must merge after each task, reacquire a fresh lease, and stop cleanly at the configured task limit.
- Codex auth/config handling inside the container requires careful minimal exposure of host credentials.

## Operational Notes

- Operators launch the workflow through `bash run-task-loop-guarded.sh` from this subproject checkout.
- The host run fails fast when the principal checkout is dirty or when the container does not export the required task metadata and patch artifacts.
- A successful guarded task imports into an `agent/<task-id>-<timestamp>` branch in the leased worktree, merges that branch back into the principal checkout, and returns the lease before any later task starts.

## Rejected Alternatives

### Devcontainer with writable bind mount

Rejected because it would still let the agent write directly to host files, which weakens the main safety goal.

### Reusing the leased worktree as a writable container mount

Rejected because it keeps a direct write path from the container to host git state.

### Podman as a prerequisite for v1

Rejected for now because Docker is already installed and usable on the current Ubuntu 24.04 host. The first version should minimize moving parts; rootless Docker or Podman can be revisited later.
