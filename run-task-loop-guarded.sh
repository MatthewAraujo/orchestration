#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(pwd)"
TASKS_FILE=""
MAX_TASKS=1

TREEHOUSE_CMD="${TREEHOUSE_CMD:-treehouse}"
DOCKER_CMD="${DOCKER_CMD:-docker}"
RUN_ROOT="${RUN_ROOT:-${TMPDIR:-/tmp}/guarded-task-loop}"
SESSION_ID="$(date +%Y%m%d%H%M%S)-$$"
RUN_ID=""
RUN_DIR=""
ARTIFACTS_DIR=""
LATEST_LINK="$RUN_ROOT/latest"
SNAPSHOT_REPO=""
SEED_DIR=""

GUARD_IMAGE_TAG="${GUARD_IMAGE_TAG:-skills-guarded-task-loop:latest}"
GUARD_IMAGE_CONTEXT="${GUARD_IMAGE_CONTEXT:-$SCRIPT_DIR/guarded-container}"
GUARD_DOCKERFILE="${GUARD_DOCKERFILE:-$GUARD_IMAGE_CONTEXT/Dockerfile}"
GUARD_NETWORK_MODE="${GUARD_NETWORK_MODE:-none}"
GUARD_MEMORY_LIMIT="${GUARD_MEMORY_LIMIT:-4g}"
GUARD_CPUS="${GUARD_CPUS:-4}"
GUARD_PIDS_LIMIT="${GUARD_PIDS_LIMIT:-512}"
TREEHOUSE_LEASE_HOLDER="${TREEHOUSE_LEASE_HOLDER:-guarded-task-loop}"
CONTAINER_AGENT_CMD="${CONTAINER_AGENT_CMD:-codex exec --dangerously-bypass-approvals-and-sandbox --skip-git-repo-check -C /workspace/repo}"

LEASED_WORKTREE_PATH=""
RELEASE_LEASE_ON_EXIT=1
IMPORTED_BRANCH_NAME=""

print_help() {
  cat <<EOF
Usage: $(basename "$0") [--help] [--max-tasks <count>]

Processes one ready or planned task by default, or up to the caller-selected limit.

Flow:
  1. Verify the principal checkout is clean and the repository task plan has runnable work.
  2. Lease an isolated treehouse worktree and clone it into a disposable snapshot repo.
  3. Run the guarded container with a writable snapshot mount and a narrow /artifacts mount.
  4. Import exported patches into agent/<task-id>-<timestamp> in the leased worktree.
  5. Merge the imported branch back into the principal checkout, return the lease, and repeat from a fresh worktree until the task limit is reached or no runnable tasks remain.

Important environment overrides:
  TREEHOUSE_CMD         treehouse executable to use
  DOCKER_CMD            docker executable to use
  GUARD_IMAGE_TAG       guarded container image tag
  GUARD_IMAGE_CONTEXT   build context for the guarded image
  GUARD_DOCKERFILE      Dockerfile for the guarded image
  GUARD_NETWORK_MODE    docker network mode; defaults to none
  CONTAINER_AGENT_CMD   command executed inside the container
  OPENAI_API_KEY        optional API key passed through to the container

Artifacts written under RUN_ROOT include:
  prompt.md
  selected-task-id.txt
  last-commit-message.txt
  patches/*.patch

The default behavior is still one task per invocation. Use --max-tasks to raise the limit explicitly.
EOF
}

cleanup() {
  local exit_code=$?

  if [ "$exit_code" -ne 0 ] && [ -n "$LEASED_WORKTREE_PATH" ] && [ "$RELEASE_LEASE_ON_EXIT" -eq 1 ]; then
    git -C "$LEASED_WORKTREE_PATH" am --abort >/dev/null 2>&1 || true
    "$TREEHOUSE_CMD" return "$LEASED_WORKTREE_PATH" >/dev/null 2>&1 || true
  fi
}

require_file() {
  local path="$1"
  local message="$2"

  if [ ! -f "$path" ]; then
    echo "$message"
    exit 1
  fi
}

has_uncommitted_changes() {
  if ! git diff --quiet; then
    return 0
  fi

  if ! git diff --cached --quiet; then
    return 0
  fi

  if [ -n "$(git ls-files --others --exclude-standard)" ]; then
    return 0
  fi

  return 1
}

find_task_plan_file() {
  local candidate
  local task_candidates=("$WORKDIR/docs/TASKS.md")

  shopt -s nullglob
  task_candidates+=("$WORKDIR"/docs/tasks/*.md)
  shopt -u nullglob

  for candidate in "${task_candidates[@]}"; do
    if [ -f "$candidate" ]; then
      TASKS_FILE="$candidate"
      return 0
    fi
  done

  return 1
}

task_plan_has_runnable_status() {
  local path="$1"

  awk '
    function normalized_status(value, normalized) {
      normalized = tolower(value)
      gsub(/[`[:space:]]/, "", normalized)
      return normalized
    }

    {
      line = $0
      gsub(/\r/, "", line)

      if (awaiting_status) {
        status = normalized_status(line)
        if (status == "ready" || status == "planned") {
          found = 1
          exit 0
        }

        if (status != "") {
          awaiting_status = 0
        }
      }

      if (line ~ /^Status:[[:space:]]*$/) {
        awaiting_status = 1
        next
      }

      if (line ~ /^Status:/) {
        status = line
        sub(/^Status:[[:space:]]*/, "", status)
        status = normalized_status(status)
        if (status == "ready" || status == "planned") {
          found = 1
          exit 0
        }
        awaiting_status = 0
      }
    }

    END {
      exit(found ? 0 : 1)
    }
  ' "$path"
}

find_runnable_task_plan_file() {
  local candidate
  local task_candidates=("$WORKDIR/docs/TASKS.md")

  shopt -s nullglob
  task_candidates+=("$WORKDIR"/docs/tasks/*.md)
  shopt -u nullglob

  for candidate in "${task_candidates[@]}"; do
    if [ -f "$candidate" ] && task_plan_has_runnable_status "$candidate"; then
      TASKS_FILE="$candidate"
      return 0
    fi
  done

  return 1
}

sanitize_branch_component() {
  local raw="$1"
  local sanitized

  sanitized="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9._-]\+/-/g;s/^-*//;s/-*$//')"

  if [ -z "$sanitized" ]; then
    sanitized="task"
  fi

  printf '%s\n' "$sanitized"
}

parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
    -h | --help)
      print_help
      exit 0
      ;;
    --max-tasks)
      if [ "$#" -lt 2 ]; then
        echo "--max-tasks requires a positive integer value."
        exit 1
      fi
      MAX_TASKS="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1"
      exit 1
      ;;
    esac
  done

  if ! [[ "$MAX_TASKS" =~ ^[1-9][0-9]*$ ]]; then
    echo "--max-tasks must be a positive integer."
    exit 1
  fi
}

set_iteration_paths() {
  local iteration="$1"

  RUN_ID="${SESSION_ID}-task${iteration}"
  RUN_DIR="$RUN_ROOT/$RUN_ID"
  ARTIFACTS_DIR="$RUN_DIR/artifacts"
  SNAPSHOT_REPO="$RUN_DIR/snapshot/repo"
  SEED_DIR="$RUN_DIR/codex-seed"
}

copy_codex_seed() {
  local source_home="$HOME/.codex"
  local rel_path

  mkdir -p "$SEED_DIR"

  for rel_path in auth.json config.toml AGENTS.md WORKFLOW.md; do
    if [ -f "$source_home/$rel_path" ]; then
      mkdir -p "$SEED_DIR/$(dirname "$rel_path")"
      cp "$source_home/$rel_path" "$SEED_DIR/$rel_path"
    fi
  done
}

write_prompt_file() {
  cat >"$ARTIFACTS_DIR/prompt.md" <<'PROMPT'
You are continuing this project from repository files only.

Do not rely on previous chat history.

Follow the repository workflow in `AGENTS.md` and `WORKFLOW.md`.

Goal:
Execute exactly one next runnable task from the repository task plan.

Required behavior:
1. Load only the minimal necessary context:
   - `PROJECT.md`, if present
   - `CONTEXT.md`, if present
   - `docs/PRD.md`
   - `docs/TASKS.md`, if present
   - `docs/tasks/*.md`, if present
   - relevant ADRs or glossary entries only if needed
2. Select exactly one task with `Status: ready` or `Status: planned`.
3. Write the selected task id to `/artifacts/selected-task-id.txt`.
4. Use test-driven development for that single task only.
5. Add or update tests when feasible.
6. Run relevant validation commands when possible.
7. Update the task plan file you selected with the task status.
8. If repository changes should persist, write a short specific commit subject to `/artifacts/last-commit-message.txt`.
9. Stop after one task.
10. Do not start the next task.
PROMPT
}

ensure_image() {
  if ! "$DOCKER_CMD" image inspect "$GUARD_IMAGE_TAG" >/dev/null 2>&1; then
    "$DOCKER_CMD" build \
      -t "$GUARD_IMAGE_TAG" \
      -f "$GUARD_DOCKERFILE" \
      "$GUARD_IMAGE_CONTEXT" \
      >/dev/null
  fi
}

prepare_snapshot_repo() {
  local leased_head

  leased_head="$(git -C "$LEASED_WORKTREE_PATH" rev-parse HEAD)"
  mkdir -p "$(dirname "$SNAPSHOT_REPO")"
  git clone --no-local "$LEASED_WORKTREE_PATH" "$SNAPSHOT_REPO" >/dev/null 2>&1
  git -C "$SNAPSHOT_REPO" checkout --detach "$leased_head" >/dev/null 2>&1

  # Overlay the working tree onto the standalone clone so untracked caches and
  # local generated files are available inside the container without exposing a
  # writable host mount of the leased worktree.
  rsync -a --delete --exclude .git "$LEASED_WORKTREE_PATH"/ "$SNAPSHOT_REPO"/
}

run_guarded_container() {
  local docker_args=()

  docker_args+=(
    run
    --rm
    --init
    --network "$GUARD_NETWORK_MODE"
    --cap-drop=ALL
    --security-opt no-new-privileges
    --pids-limit "$GUARD_PIDS_LIMIT"
    --memory "$GUARD_MEMORY_LIMIT"
    --cpus "$GUARD_CPUS"
    --workdir /workspace/repo
    --mount "type=bind,src=$SNAPSHOT_REPO,dst=/workspace/repo"
    --mount "type=bind,src=$ARTIFACTS_DIR,dst=/artifacts"
    --mount "type=bind,src=$SEED_DIR,dst=/seed/codex,ro"
    -e "AGENT_CMD=$CONTAINER_AGENT_CMD"
    -e "GIT_AUTHOR_NAME=${GIT_AUTHOR_NAME:-Guarded Task Loop}"
    -e "GIT_AUTHOR_EMAIL=${GIT_AUTHOR_EMAIL:-guarded-task-loop@example.invalid}"
  )

  if [ -n "${OPENAI_API_KEY:-}" ]; then
    docker_args+=(-e "OPENAI_API_KEY=$OPENAI_API_KEY")
  fi

  docker_args+=("$GUARD_IMAGE_TAG")

  "$DOCKER_CMD" "${docker_args[@]}"
}

import_patches_into_branch() {
  local task_id_raw
  local task_id_safe
  local branch_name
  local patch_files=()

  require_file "$ARTIFACTS_DIR/selected-task-id.txt" "selected-task-id.txt was not created."

  if [ ! -d "$ARTIFACTS_DIR/patches" ]; then
    echo "No exported patches were produced."
    exit 1
  fi

  mapfile -t patch_files < <(find "$ARTIFACTS_DIR/patches" -maxdepth 1 -type f -name '*.patch' | sort)
  if [ "${#patch_files[@]}" -eq 0 ]; then
    echo "No exported patches were produced."
    exit 1
  fi

  require_file "$ARTIFACTS_DIR/last-commit-message.txt" "last-commit-message.txt was not created."

  task_id_raw="$(head -n 1 "$ARTIFACTS_DIR/selected-task-id.txt" | tr -d '\r')"
  task_id_safe="$(sanitize_branch_component "$task_id_raw")"
  IMPORTED_BRANCH_NAME="agent/${task_id_safe}-${RUN_ID}"

  git -C "$LEASED_WORKTREE_PATH" switch -c "$IMPORTED_BRANCH_NAME" >/dev/null 2>&1
  git -C "$LEASED_WORKTREE_PATH" am "${patch_files[@]}" >/dev/null 2>&1
}

merge_branch_into_principal() {
  local branch_name="$1"

  git -C "$WORKDIR" merge --ff-only "$branch_name" >/dev/null 2>&1
}

release_lease() {
  if [ -n "$LEASED_WORKTREE_PATH" ]; then
    "$TREEHOUSE_CMD" return "$LEASED_WORKTREE_PATH" >/dev/null 2>&1 || true
    LEASED_WORKTREE_PATH=""
  fi
}

lease_clean_worktree() {
  LEASED_WORKTREE_PATH="$("$TREEHOUSE_CMD" get --lease --lease-holder "$TREEHOUSE_LEASE_HOLDER:$RUN_ID")"
  if [ -z "$LEASED_WORKTREE_PATH" ] || [ ! -d "$LEASED_WORKTREE_PATH" ]; then
    echo "treehouse did not return a valid leased worktree path."
    exit 1
  fi

  if [ "$LEASED_WORKTREE_PATH" = "$WORKDIR" ]; then
    echo "Leased worktree unexpectedly matches the principal checkout."
    exit 1
  fi

  if ! git -C "$LEASED_WORKTREE_PATH" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Leased path is not a git worktree: $LEASED_WORKTREE_PATH"
    exit 1
  fi

  if [ -n "$(git -C "$LEASED_WORKTREE_PATH" status --short)" ]; then
    echo "Leased worktree is not clean: $LEASED_WORKTREE_PATH"
    exit 1
  fi
}

trap cleanup EXIT

parse_args "$@"

if ! find_task_plan_file; then
  echo "No task plan found in docs/TASKS.md or docs/tasks/*.md. Run task-planner first."
  exit 1
fi

if has_uncommitted_changes; then
  echo "Current checkout has uncommitted changes. Commit or stash them before running the guarded task loop."
  exit 1
fi

ensure_image

for ((iteration = 1; iteration <= MAX_TASKS; iteration++)); do
  if ! find_runnable_task_plan_file; then
    echo "No ready/planned tasks found. Finished."
    exit 0
  fi

  echo ""
  echo "==> Guarded task iteration $iteration/$MAX_TASKS"

  set_iteration_paths "$iteration"
  mkdir -p "$ARTIFACTS_DIR"
  ln -sfn "$ARTIFACTS_DIR" "$LATEST_LINK"
  copy_codex_seed
  write_prompt_file
  lease_clean_worktree

  prepare_snapshot_repo
  run_guarded_container

  import_patches_into_branch
  merge_branch_into_principal "$IMPORTED_BRANCH_NAME"
  echo "Merged $IMPORTED_BRANCH_NAME into $(git -C "$WORKDIR" branch --show-current)"

  RELEASE_LEASE_ON_EXIT=0
  release_lease
  RELEASE_LEASE_ON_EXIT=1
done

echo "Reached max task limit (--max-tasks $MAX_TASKS). Stopping."
