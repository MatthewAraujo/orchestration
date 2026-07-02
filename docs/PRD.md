## Problem Statement

`scripts/run-task-loop.sh` currently defaults to `codex exec --dangerously-bypass-approvals-and-sandbox` directly against the host checkout. That gives the agent broad access to the user's machine and live repository, which makes mistakes or destructive commands riskier than necessary. The user wants a safer execution path that keeps the current task-runner workflow but introduces a strong containment boundary.

## Solution

Add a new guarded workflow, `run-task-loop-guarded.sh`, that can run up to a caller-selected number of runnable tasks inside hardened ephemeral Docker containers. All guarded workflow assets for this subproject must live in this repository root and its local support directories. The guarded flow must lease an isolated git worktree through `treehouse`, create a disposable container-local copy of that worktree, run the agent there, export results as a `git format-patch` series, and import the patches into a named integration branch in the leased worktree. After each successful task import, the host runner must merge the imported branch back into the principal checkout, return the lease, and begin the next task from a fresh leased worktree. The script must stop when no runnable tasks remain, when the configured task limit is reached, or when a run fails.

## User Stories

1. As a repository owner, I want a guarded task-runner path, so that agent mistakes do not directly affect my main checkout.
2. As a repository owner, I want the existing `scripts/run-task-loop.sh` left intact, so that I can keep the fast unsafe path when I explicitly choose it.
3. As a repository owner, I want guarded runs to start from a leased `treehouse` worktree, so that agent sessions use isolated git state instead of my principal checkout.
4. As a repository owner, I want the container to work on a disposable copy of the leased worktree, so that the agent never gets a writable mount of my real repository state.
5. As a repository owner, I want the container destroyed after the run, so that temporary state and mistakes do not accumulate on the host.
6. As a repository owner, I want only explicit git history to cross the container boundary, so that persistence happens through inspectable versioned changes.
7. As a repository owner, I want the guarded flow to export patches with `git format-patch`, so that results are easy to inspect and import.
8. As a repository owner, I want imported results to land on a named branch like `agent/<task-id>-<timestamp>`, so that I can review, merge, or discard them safely.
9. As a repository owner, I want the guarded flow to support a caller-selected task limit, so that I can process several tasks automatically without removing the stop condition entirely.
10. As a repository owner, I want each guarded task to finish by merging its imported branch back into the principal checkout before the next task begins, so that task-plan updates affect the next selection safely.
11. As a repository owner, I want the container network disabled by default, so that the agent cannot reach external services unless I explicitly allow it.
12. As a repository owner, I want a narrow host artifact path, so that the container can only write exported patches, metadata, and logs back to the host.
13. As a repository owner, I want a default Codex-compatible container image, so that the guarded path is usable without inventing a separate runtime first.
14. As a repository owner, I want the guarded script to remain configurable, so that I can override the container image or agent command later.
15. As a repository owner, I want black-box tests for the orchestration contract, so that future shell changes do not silently break the safety workflow.

## Acceptance Criteria

- `AC-1`: The repository contains a guarded entry point at `run-task-loop-guarded.sh`, all guarded workflow software lives in this subproject, and the existing parent-repository `scripts/run-task-loop.sh` behavior is unchanged.
- `AC-2`: The guarded flow requires `treehouse` and `docker`, obtains a leased worktree, and never gives the agent a writable bind mount of the principal or leased worktree.
- `AC-3`: The guarded flow creates a disposable container-local repository copy and uses Docker hardening defaults: `--network none` by default, `--cap-drop=ALL`, `--security-opt no-new-privileges`, non-root runtime, and resource limits.
- `AC-4`: The guarded flow exports task results from the container as `git format-patch` output plus task metadata, and imports them into a branch named `agent/<task-id>-<timestamp>` in the leased worktree.
- `AC-5`: The guarded flow accepts a CLI flag for the maximum number of tasks to process in one invocation, defaults to one task, and stops when the limit is reached or no runnable tasks remain.
- `AC-6`: Each guarded task run uses a fresh leased worktree and container snapshot. After a successful import, the host runner merges the imported branch back into the principal checkout before selecting the next task.
- `AC-7`: The guarded flow provides a default Codex-compatible container image and agent command, while allowing environment overrides for future runtimes.
- `AC-8`: The repository includes automated black-box verification for the guarded script’s lease, per-task fresh-worktree loop, import/merge behavior, and failure-handling behavior.

## Implementation Decisions

- Keep the old host-native script as the compatibility path instead of refactoring it in place.
- Model the guarded runner as a host orchestration script plus a dedicated container image and helper entrypoint.
- Use a leased `treehouse` worktree only as the import target and cache source. The agent does not write into that worktree directly.
- Clone the leased worktree into a standalone snapshot repository for the container, then overlay current working-tree files from the leased worktree into that snapshot before the container starts.
- Use a narrow host artifact directory for prompt files, exported patches, task metadata, and container logs.
- Have the container helper create a commit from the agent’s working-tree changes when the agent leaves uncommitted modifications plus a valid commit subject artifact.
- Export from the container with `git format-patch <baseline>..HEAD` and import on the host with `git am`.
- Create the integration branch on the host immediately before import so that imported history is attached to a durable named branch.
- Expose the task budget as a CLI flag instead of an environment variable so the operator can see the limit in the invocation itself.
- Keep the container contract single-task, but let the host runner loop across guarded runs. Each successful task must be merged back into the principal checkout before the next task starts.
- Prefer API-key passthrough when available, but support a read-only Codex auth/config seed mount so the default Codex path remains usable on the current machine.

## Testing Decisions

- Good tests treat `scripts/run-task-loop-guarded.sh` as a public CLI contract, not as a collection of internal shell functions.
- Primary verification will use stubbed `treehouse` and `docker` commands so tests can assert observable orchestration behavior without starting real agent sessions.
- Tests will cover success import, missing artifacts, no-change behavior, and rejection of unsafe preconditions.
- Shell syntax checks will be run for all new shell scripts.
- If feasible, the default guarded image will also be built once to catch Dockerfile or package-install regressions.

## Out of Scope

- Replacing the existing `scripts/run-task-loop.sh`.
- Automatic merge or cherry-pick into the principal checkout.
- Reusing the same leased worktree across multiple guarded tasks in one invocation.
- Rootless Docker migration, Podman migration, or Docker daemon reconfiguration.
- Persisting dependency caches or untracked build artifacts back from the container.
- Cross-platform container-runtime support beyond the current Linux and Docker host.

## Further Notes

- The guard-container model intentionally trades some speed and convenience for isolation.
- Enabling network access later should remain an explicit override because it materially changes the risk profile, especially if Codex auth material is exposed read-only inside the container.
- In practice, the current hosted Codex path requires that explicit network override. The default `GUARD_NETWORK_MODE=none` blocks remote API access and therefore cannot complete a live Codex run on its own.
- The implemented runner now exposes `--help` as a concise operator summary for invocation, exported artifacts, and key environment overrides.
- The guarded loop uses a CLI task-limit flag so operators can run a bounded number of tasks, while still defaulting to a single-task safer path.
- Successful runs currently require three container-to-host artifacts: `selected-task-id.txt`, `last-commit-message.txt`, and at least one `patches/*.patch` file.
- The host stores each run under `${TMPDIR:-/tmp}/guarded-task-loop/<timestamp-pid>/` and refreshes a `latest` symlink to the newest artifact directory for inspection.
