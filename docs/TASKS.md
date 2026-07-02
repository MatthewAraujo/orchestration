# Guarded Task Loop Plan

## Source Context

- `PROJECT.md`
- `WORKFLOW.md`
- `AGENTS.md`
- `docs/PRD.md`
- `docs/adr/0001-guarded-task-loop-container.md`
- `scripts/run-task-loop.sh`

Relevant repository areas:

- `scripts/` for the existing host-native task runner and new guarded entry point
- repository root for the guarded host runner and local support directories
- `docs/` for workflow and design records
- `tests/` for black-box shell verification

## Implementation Goal

Add a guarded task runner in this subproject that executes one task by default, or up to a caller-selected number of planned or ready tasks, inside hardened ephemeral Docker containers seeded from leased `treehouse` worktrees. Each task run must import its patch series into a named branch in the leased worktree, merge that branch back into the principal checkout, return the lease, and start the next task from a fresh clean worktree.

## Non-Goals

- Changing the behavior of `scripts/run-task-loop.sh`
- Reusing the same leased worktree across multiple guarded tasks in one invocation
- Reconfiguring the host Docker daemon or installing Podman
- Persisting dependency caches back from the container

## Acceptance Criteria Mapping

| Acceptance Criterion | Task(s) | Test(s) | Status |
| --- | --- | --- | --- |
| AC-1 | T2, T4 | shell black-box success path | planned |
| AC-2 | T2, T3 | shell black-box assertions on treehouse lease and no writable repo mount contract | planned |
| AC-3 | T2, T3 | shell black-box assertions on docker flags; optional image build | planned |
| AC-4 | T2, T3 | shell black-box import/export contract test | planned |
| AC-5 | T5, T6 | shell black-box max-task flag and limit-stop assertions | done |
| AC-6 | T5, T6 | shell black-box fresh-worktree and merge-back assertions | done |
| AC-7 | T3 | shell syntax check; optional image build | done |
| AC-8 | T1, T5, T6 | black-box test suite and script syntax checks | done |

## Task Readiness

Task-level `Status:` markers below drive task-runner selection.

- `ready`: safe to start now with the current plan state
- `planned`: valid next-phase work that should stay queued until earlier execution-order tasks are complete
- `blocked`: not runnable because an explicit blocker exists beyond normal sequencing

## Task Breakdown

## T1 — Establish guarded runner test seam

Status: done

Objective:

Create a repository-local black-box test harness for guarded shell orchestration with stubbed `treehouse` and `docker` commands.

Affected files / areas:

- `tests/`
- any lightweight helper fixtures needed for stub execution

Test-first plan:

- Add a shell test that invokes the guarded script through fake `PATH` tooling.
- Make the initial test fail because the guarded script does not exist yet.

Implementation notes:

- Prefer plain Bash tests over adding an external test framework.
- Assert observable outputs and generated files instead of internal function calls.

Dependencies:

- None

Completion signal:

- A failing black-box test exists and clearly expresses the guarded runner contract.

## T2 — Implement host-side guarded orchestration

Status: done
Ready when: T1 is done and the black-box seam is in place.

Objective:

Add `run-task-loop-guarded.sh` to validate prerequisites, lease a `treehouse` worktree, create a disposable repository snapshot, run one guarded container task, create an integration branch, import patches, and print next commands.

Affected files / areas:

- `run-task-loop-guarded.sh`

Test-first plan:

- Extend black-box tests to expect lease acquisition, artifact directory creation, `git am` import into a named branch, and stop-after-one behavior.
- Add failure tests for missing exported patches and missing commit metadata.

Implementation notes:

- Keep the script defensive with `set -euo pipefail`.
- Avoid loops beyond the single task safety boundary.
- Keep the principal checkout untouched.

Dependencies:

- T1

Completion signal:

- The guarded host script passes black-box orchestration tests and syntax checks.

## T3 — Implement container assets and export contract

Status: done
Ready when: T2 is done and the host-side guarded flow is passing its orchestration tests.

Objective:

Add a hardened Docker image and container helper that run the agent in the snapshot repo, enforce metadata output, optionally auto-commit working-tree changes, and export a `format-patch` series.

Affected files / areas:

- `guarded-container/Dockerfile`
- `guarded-container/entrypoint.sh`

Test-first plan:

- Add tests that assert the host script passes the expected docker flags and mounted artifact paths.
- If practical, run a build of the guarded image after shell tests are green.

Implementation notes:

- Default to Docker because it is already installed on the current host.
- Support default Codex execution with override hooks for image and agent command.
- Keep Codex auth/config handling minimal and read-only from the host.

Dependencies:

- T2

Completion signal:

- The container helper contract is implemented and referenced by the host script; optional image build succeeds.

## T4 — Document guarded usage and operational caveats

Status: done
Ready when: T2 and T3 are done so documentation can match actual guarded behavior.

Objective:

Document how to invoke the guarded runner, how review/merge works, and which safety guarantees and limitations exist.

Affected files / areas:

- `PROJECT.md`
- `docs/PRD.md`
- `docs/adr/0001-guarded-task-loop-container.md`
- any inline script usage output or comments

Test-first plan:

- No executable-first test required beyond validating script help or usage text if added.

Implementation notes:

- Keep operational guidance concise and aligned with actual script behavior.
- Call out that one invocation processes one task only.

Dependencies:

- T2, T3

Completion signal:

- Documentation matches the implemented workflow and printed commands.

## T5 — Extend guarded host runner for bounded multi-task execution

Status: done

Objective:

Change `run-task-loop-guarded.sh` so the host runner accepts a CLI max-task flag, loops across guarded single-task container runs, merges each imported branch into the principal checkout, returns the lease, and reacquires a fresh leased worktree for the next task.

Affected files / areas:

- `run-task-loop-guarded.sh`

Test-first plan:

- Extend black-box tests to cover `--max-tasks <n>`, repeated treehouse lease acquisition, per-task merge-back into the principal checkout, and stop-at-limit behavior.
- Add coverage that verifies the next task starts from a fresh lease rather than reusing the previous worktree.

Implementation notes:

- Keep the container contract single-task.
- Default to one task when the flag is omitted.
- Fail fast on invalid flag values or failed merge/import steps.

Dependencies:

- T1, T2, T3, T4

Completion signal:

- The guarded host script loops safely across tasks and leaves the principal checkout updated after each successful iteration.

## T6 — Refresh guarded docs for the bounded loop contract

Status: done
Ready when: T5 is done and the runtime behavior is verified.

Objective:

Update the operator-facing docs and help text so they describe the `--max-tasks` contract, per-task merge-back, and fresh-worktree restart behavior accurately.

Affected files / areas:

- `PROJECT.md`
- `CONTEXT.md`
- `WORKFLOW.md`
- `docs/PRD.md`
- `docs/adr/0001-guarded-task-loop-container.md`

Test-first plan:

- Validate `--help` output as part of the guarded black-box tests.

Implementation notes:

- Preserve the default one-task safer path in the docs even though the runner can now process multiple tasks.
- Be explicit that each task is still isolated in its own leased worktree and container snapshot.

Dependencies:

- T5

Completion signal:

- Documentation matches the implemented bounded-loop behavior and no longer claims the guarded runner always stops after one task.

## Test Strategy

- Black-box Bash tests for guarded orchestration using stubbed `treehouse` and `docker` executables.
- Assertions should cover:
  - leased worktree acquisition;
  - snapshot repository preparation;
  - hardened docker flag construction;
  - required artifact outputs;
  - integration branch naming and patch import;
  - merge-back into the principal checkout after each successful task;
  - fresh lease acquisition for each new task;
  - stop when `--max-tasks` is reached;
  - failure on missing task metadata or missing patches;
  - no mutation of the principal checkout.
- `bash -n` for new shell scripts.
- If feasible, `docker build` for the guarded image.

Expected commands:

- `bash tests/run-task-loop-guarded.bash`
- `bash -n run-task-loop-guarded.sh`
- `bash -n <container-helper-script>`
- optional `docker build ...`

## Risk Plan

- Git state risk: each task must merge successfully into the principal checkout before the next task begins, otherwise the loop must stop immediately.
- Credential exposure risk: prefer API-key passthrough; otherwise mount only minimal Codex seed material read-only and disable network by default.
- Broken export/import risk: require explicit patch and metadata artifacts and fail fast if they are missing.
- Snapshot correctness risk: build the container repo from a clone plus working-tree overlay so the container has self-contained git metadata.
- Workflow drift risk: reacquire a fresh lease after each successful merge so the next task is selected from clean updated repository state.

## Execution Order

1. T1: add the black-box seam.
2. T2: implement the host script until black-box tests go green.
3. T3: add the container image/helper and verify docker invocation plus optional build.
4. T4: finish the original single-task docs and usage polish.
5. T5: extend the host runner and tests for bounded multi-task execution.
6. T6: refresh docs for the new bounded-loop contract.

## Open Questions

No blocking open questions.

## Handoff to tdd

Ready for tdd. Start with T5 because it is the current `ready` follow-up task for bounded multi-task guarded execution.
