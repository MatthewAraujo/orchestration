# Guarded Task Loop Plan

## Source Context

- `orchestration/PROJECT.md`
- `WORKFLOW.md`
- `AGENTS.md`
- `orchestration/docs/PRD.md`
- `orchestration/docs/adr/0001-guarded-task-loop-container.md`
- `scripts/run-task-loop.sh`

Relevant repository areas:

- `scripts/` for the existing host-native task runner and new guarded entry point
- `orchestration/` for the new guarded host runner, container assets, and helper scripts
- `orchestration/docs/` for workflow and design records
- `orchestration/tests/` for black-box shell verification

## Implementation Goal

Add a guarded task runner under `orchestration/` that executes exactly one planned or ready task inside a hardened ephemeral Docker container seeded from a leased `treehouse` worktree, then imports the resulting patch series into a named branch in the leased worktree and stops for manual review.

## Non-Goals

- Changing the behavior of `scripts/run-task-loop.sh`
- Auto-merging into the principal checkout
- Running multiple guarded tasks in one invocation
- Reconfiguring the host Docker daemon or installing Podman
- Persisting dependency caches back from the container

## Acceptance Criteria Mapping

| Acceptance Criterion | Task(s) | Test(s) | Status |
| --- | --- | --- | --- |
| AC-1 | T2, T4 | shell black-box success path | planned |
| AC-2 | T2, T3 | shell black-box assertions on treehouse lease and no writable repo mount contract | planned |
| AC-3 | T2, T3 | shell black-box assertions on docker flags; optional image build | planned |
| AC-4 | T2, T3 | shell black-box import/export contract test | planned |
| AC-5 | T2, T4 | shell black-box success path and follow-up output assertions | planned |
| AC-6 | T3 | shell syntax check; optional image build | planned |
| AC-7 | T1, T2, T3 | black-box test suite and script syntax checks | planned |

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

- `orchestration/tests/`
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

Add `scripts/run-task-loop-guarded.sh` to validate prerequisites, lease a `treehouse` worktree, create a disposable repository snapshot, run one guarded container task, create an integration branch, import patches, and print next commands.

Affected files / areas:

- `orchestration/run-task-loop-guarded.sh`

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

Status: ready
Ready when: T2 is done and the host-side guarded flow is passing its orchestration tests.

Objective:

Add a hardened Docker image and container helper that run the agent in the snapshot repo, enforce metadata output, optionally auto-commit working-tree changes, and export a `format-patch` series.

Affected files / areas:

- `orchestration/` guarded Dockerfile location
- `orchestration/` guarded container helper script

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

Status: planned
Ready when: T2 and T3 are done so documentation can match actual guarded behavior.

Objective:

Document how to invoke the guarded runner, how review/merge works, and which safety guarantees and limitations exist.

Affected files / areas:

- `orchestration/PROJECT.md`
- `orchestration/docs/PRD.md`
- `orchestration/docs/adr/0001-guarded-task-loop-container.md`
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

## Test Strategy

- Black-box Bash tests for guarded orchestration using stubbed `treehouse` and `docker` executables.
- Assertions should cover:
  - leased worktree acquisition;
  - snapshot repository preparation;
  - hardened docker flag construction;
  - required artifact outputs;
  - integration branch naming and patch import;
  - failure on missing task metadata or missing patches;
  - no mutation of the principal checkout.
- `bash -n` for new shell scripts.
- If feasible, `docker build` for the guarded image.

Expected commands:

- `bash orchestration/tests/run-task-loop-guarded.bash`
- `bash -n scripts/run-task-loop-guarded.sh`
- `bash -n <container-helper-script>`
- optional `docker build ...`

## Risk Plan

- Git state risk: keep the principal checkout untouched and import only into a named branch in the leased worktree.
- Credential exposure risk: prefer API-key passthrough; otherwise mount only minimal Codex seed material read-only and disable network by default.
- Broken export/import risk: require explicit patch and metadata artifacts and fail fast if they are missing.
- Snapshot correctness risk: build the container repo from a clone plus working-tree overlay so the container has self-contained git metadata.
- Workflow drift risk: stop after one task so unmerged `docs/TASKS.md` changes do not mislead later task selection.

## Execution Order

1. T1: add the black-box seam.
2. T2: implement the host script until black-box tests go green.
3. T3: add the container image/helper and verify docker invocation plus optional build.
4. T4: finish operational docs and usage polish.

## Open Questions

No blocking open questions.

## Handoff to tdd

Ready for tdd. Start with T1 because it is the current `ready` task, then promote T2 to `ready` once T1 is done.
