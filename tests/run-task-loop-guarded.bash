#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TARGET_SCRIPT="$REPO_ROOT/run-task-loop-guarded.sh"
TARGET_ENTRYPOINT="$REPO_ROOT/guarded-container/entrypoint.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1"
  local needle="$2"

  [[ "$haystack" == *"$needle"* ]] || fail "expected output to contain: $needle"
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"

  [[ "$haystack" != *"$needle"* ]] || fail "expected output to omit: $needle"
}

assert_file_exists() {
  local path="$1"

  [ -f "$path" ] || fail "expected file to exist: $path"
}

create_repo() {
  local repo_dir="$1"

  mkdir -p "$repo_dir/docs"
  git -C "$repo_dir" init -b main >/dev/null
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Guard Test"

  cat >"$repo_dir/docs/TASKS.md" <<'EOF'
## T1 — Guarded task

Status: ready
EOF

  git -C "$repo_dir" add docs/TASKS.md
  git -C "$repo_dir" commit -m "Initial task plan" >/dev/null
}

create_repo_with_three_tasks() {
  local repo_dir="$1"

  mkdir -p "$repo_dir/docs"
  git -C "$repo_dir" init -b main >/dev/null
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Guard Test"

  cat >"$repo_dir/docs/TASKS.md" <<'EOF'
## T1 — Guarded task one

Status: ready

## T2 — Guarded task two

Status: ready

## T3 — Guarded task three

Status: ready
EOF

  git -C "$repo_dir" add docs/TASKS.md
  git -C "$repo_dir" commit -m "Initial multi-task plan" >/dev/null
}

create_repo_with_multiline_status() {
  local repo_dir="$1"

  mkdir -p "$repo_dir/docs"
  git -C "$repo_dir" init -b main >/dev/null
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Guard Test"

  cat >"$repo_dir/docs/TASKS.md" <<'EOF'
## T1 — Guarded task

Status:

`ready`
EOF

  git -C "$repo_dir" add docs/TASKS.md
  git -C "$repo_dir" commit -m "Initial multiline task plan" >/dev/null
}

create_repo_with_split_task_plan() {
  local repo_dir="$1"

  mkdir -p "$repo_dir/docs/tasks"
  git -C "$repo_dir" init -b main >/dev/null
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Guard Test"

  cat >"$repo_dir/docs/tasks/guarded-task.md" <<'EOF'
## T1 — Guarded task

Status:

`ready`
EOF

  git -C "$repo_dir" add docs/tasks/guarded-task.md
  git -C "$repo_dir" commit -m "Initial split task plan" >/dev/null
}

create_leased_worktree() {
  local repo_dir="$1"
  local leased_dir="$2"

  git -C "$repo_dir" worktree add --detach "$leased_dir" HEAD >/dev/null 2>&1
}

write_treehouse_stub() {
  local bin_dir="$1"

  cat >"$bin_dir/treehouse" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >>"$STUB_LOG_DIR/treehouse.log"

case "${1:-}" in
  get)
    if [ -n "${TREEHOUSE_SOURCE_REPO:-}" ] && [ -n "${TREEHOUSE_DYNAMIC_ROOT:-}" ]; then
      counter_file="$STUB_LOG_DIR/treehouse-counter"
      if [ -f "$counter_file" ]; then
        counter="$(cat "$counter_file")"
      else
        counter=0
      fi
      counter="$((counter + 1))"
      printf '%s' "$counter" >"$counter_file"
      leased_worktree="$TREEHOUSE_DYNAMIC_ROOT/lease-$counter"
      git -C "$TREEHOUSE_SOURCE_REPO" worktree add --detach "$leased_worktree" HEAD >/dev/null 2>&1
      printf '%s\n' "$leased_worktree"
    elif [ -n "${LEASED_WORKTREE_SEQUENCE_FILE:-}" ]; then
      counter_file="$STUB_LOG_DIR/treehouse-counter"
      if [ -f "$counter_file" ]; then
        counter="$(cat "$counter_file")"
      else
        counter=0
      fi
      counter="$((counter + 1))"
      printf '%s' "$counter" >"$counter_file"
      leased_worktree="$(sed -n "${counter}p" "$LEASED_WORKTREE_SEQUENCE_FILE")"
      [ -n "$leased_worktree" ] || {
        echo "missing leased worktree for request $counter" >&2
        exit 1
      }
      printf '%s\n' "$leased_worktree"
    else
      printf '%s\n' "$LEASED_WORKTREE"
    fi
    ;;
  return)
    if [ -n "${TREEHOUSE_SOURCE_REPO:-}" ] && [ -d "${2:-}" ]; then
      git -C "$TREEHOUSE_SOURCE_REPO" worktree remove --force "${2:-}" >/dev/null 2>&1 || true
    fi
    ;;
  *)
    echo "unsupported treehouse invocation: $*" >&2
    exit 1
    ;;
esac
EOF

  chmod +x "$bin_dir/treehouse"
}

write_docker_stub() {
  local bin_dir="$1"

  cat >"$bin_dir/docker" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

subcommand="${1:-}"
shift || true

extract_mount_src() {
  local spec="$1"
  local dst="$2"
  IFS=',' read -r -a parts <<<"$spec"
  local src_value=""
  local dst_value=""
  local item
  for item in "${parts[@]}"; do
    case "$item" in
      src=*)
        src_value="${item#src=}"
        ;;
      dst=*)
        dst_value="${item#dst=}"
        ;;
    esac
  done

  if [ "$dst_value" = "$dst" ]; then
    printf '%s\n' "$src_value"
  fi
}

find_runnable_task_id() {
  local task_plan_file="$1"

  awk '
    function normalized_status(value, normalized) {
      normalized = tolower(value)
      gsub(/[`[:space:]]/, "", normalized)
      return normalized
    }

    /^## / {
      task_id = $2
      awaiting_status = 0
      next
    }

    /^Status:[[:space:]]*$/ {
      awaiting_status = 1
      next
    }

    /^Status:/ {
      status = $0
      sub(/^Status:[[:space:]]*/, "", status)
      status = normalized_status(status)
      if (task_id != "" && (status == "ready" || status == "planned")) {
        print task_id
        exit 0
      }
      awaiting_status = 0
      next
    }

    awaiting_status {
      status = normalized_status($0)
      if (status == "ready" || status == "planned") {
        print task_id
        exit 0
      }
      if (status != "") {
        awaiting_status = 0
      }
    }
  ' "$task_plan_file"
}

mark_task_done() {
  local task_plan_file="$1"
  local selected_task_id="$2"
  local updated_file="$task_plan_file.updated"

  awk -v selected_task_id="$selected_task_id" '
    function normalized_status(value, normalized) {
      normalized = tolower(value)
      gsub(/[`[:space:]]/, "", normalized)
      return normalized
    }

    /^## / {
      current_task_id = $2
      awaiting_status = 0
      print
      next
    }

    /^Status:[[:space:]]*$/ {
      if (current_task_id == selected_task_id) {
        print "Status: done"
        awaiting_status = 1
      } else {
        print
        awaiting_status = 1
      }
      next
    }

    /^Status:/ {
      if (current_task_id == selected_task_id) {
        print "Status: done"
      } else {
        print
      }
      awaiting_status = 0
      next
    }

    awaiting_status && current_task_id == selected_task_id {
      status = normalized_status($0)
      if (status != "") {
        awaiting_status = 0
        next
      }
    }

    {
      print
    }
  ' "$task_plan_file" >"$updated_file"

  mv "$updated_file" "$task_plan_file"
}

case "$subcommand" in
  image)
    if [ "${1:-}" = "inspect" ]; then
      exit 1
    fi
    ;;
  build)
    printf 'build %s\n' "$*" >>"$STUB_LOG_DIR/docker.log"
    exit 0
    ;;
  run)
    printf 'run %s\n' "$*" >>"$STUB_LOG_DIR/docker.log"
    artifacts_dir=""
    snapshot_dir=""

    while [ "$#" -gt 0 ]; do
      case "$1" in
        --mount)
          mount_spec="$2"
          maybe_artifacts="$(extract_mount_src "$mount_spec" /artifacts || true)"
          maybe_snapshot="$(extract_mount_src "$mount_spec" /workspace/repo || true)"
          if [ -n "$maybe_artifacts" ]; then
            artifacts_dir="$maybe_artifacts"
          fi
          if [ -n "$maybe_snapshot" ]; then
            snapshot_dir="$maybe_snapshot"
          fi
          shift 2
          ;;
        *)
          shift
          ;;
      esac
    done

    [ -n "$artifacts_dir" ] || {
      echo "artifacts mount missing" >&2
      exit 1
    }

    [ -n "$snapshot_dir" ] || {
      echo "snapshot mount missing" >&2
      exit 1
    }

    task_plan_file="$(find "$snapshot_dir/docs" -maxdepth 2 -type f \( -path "$snapshot_dir/docs/TASKS.md" -o -path "$snapshot_dir/docs/tasks/*.md" \) | sort | head -n 1)"

    [ -n "$task_plan_file" ] || {
      echo "task plan file missing" >&2
      exit 1
    }

    selected_task_id="$(find_runnable_task_id "$task_plan_file")"
    [ -n "$selected_task_id" ] || {
      echo "no runnable task id found in stub task plan" >&2
      exit 1
    }

    case "${DOCKER_STUB_MODE:-success}" in
      success)
        git -C "$snapshot_dir" config user.email "stub@example.com"
        git -C "$snapshot_dir" config user.name "Docker Stub"
        mkdir -p "$snapshot_dir/docs/task-runs"
        printf 'Task completed inside stub container.\n' >"$snapshot_dir/docs/task-runs/${selected_task_id}-summary.md"
        mark_task_done "$task_plan_file" "$selected_task_id"
        printf '\nProgress recorded by guarded runner.\n' >>"$task_plan_file"
        git -C "$snapshot_dir" add "$task_plan_file" "docs/task-runs/${selected_task_id}-summary.md"
        git -C "$snapshot_dir" commit -m "Stub guarded change" >/dev/null
        mkdir -p "$artifacts_dir/patches"
        git -C "$snapshot_dir" format-patch --output-directory "$artifacts_dir/patches" HEAD^..HEAD >/dev/null
        printf '%s\n' "$selected_task_id" >"$artifacts_dir/selected-task-id.txt"
        printf 'Stub guarded change\n' >"$artifacts_dir/last-commit-message.txt"
        ;;
      missing-commit-message)
        git -C "$snapshot_dir" config user.email "stub@example.com"
        git -C "$snapshot_dir" config user.name "Docker Stub"
        mkdir -p "$snapshot_dir/docs/task-runs"
        printf 'Task completed inside stub container.\n' >"$snapshot_dir/docs/task-runs/${selected_task_id}-summary.md"
        mark_task_done "$task_plan_file" "$selected_task_id"
        printf '\nProgress recorded by guarded runner.\n' >>"$task_plan_file"
        git -C "$snapshot_dir" add "$task_plan_file" "docs/task-runs/${selected_task_id}-summary.md"
        git -C "$snapshot_dir" commit -m "Stub guarded change" >/dev/null
        mkdir -p "$artifacts_dir/patches"
        git -C "$snapshot_dir" format-patch --output-directory "$artifacts_dir/patches" HEAD^..HEAD >/dev/null
        printf '%s\n' "$selected_task_id" >"$artifacts_dir/selected-task-id.txt"
        ;;
      missing-patch)
        printf '%s\n' "$selected_task_id" >"$artifacts_dir/selected-task-id.txt"
        ;;
      *)
        echo "unsupported DOCKER_STUB_MODE=${DOCKER_STUB_MODE:-}" >&2
        exit 1
        ;;
    esac
    exit 0
    ;;
  *)
    echo "unsupported docker invocation: $subcommand $*" >&2
    exit 1
    ;;
esac
EOF

  chmod +x "$bin_dir/docker"
}

run_guarded_script() {
  local repo_dir="$1"
  local leased_dir="$2"
  local stub_mode="$3"
  local run_root="$4"
  local stub_dir="$5"
  local log_dir="$6"
  shift 6

  (
    cd "$repo_dir"
    PATH="$stub_dir:$PATH" \
    STUB_LOG_DIR="$log_dir" \
    LEASED_WORKTREE="$leased_dir" \
    DOCKER_STUB_MODE="$stub_mode" \
    RUN_ROOT="$run_root" \
    bash "$TARGET_SCRIPT" "$@"
  )
}

create_container_repo() {
  local repo_dir="$1"

  mkdir -p "$repo_dir"
  git -C "$repo_dir" init -b main >/dev/null
  git -C "$repo_dir" config user.email "container-test@example.com"
  git -C "$repo_dir" config user.name "Container Test"
  printf 'base\n' >"$repo_dir/base.txt"
  git -C "$repo_dir" add base.txt
  git -C "$repo_dir" commit -m "Base commit" >/dev/null
}

run_container_entrypoint() {
  local repo_dir="$1"
  local artifacts_dir="$2"
  local seed_dir="$3"
  local agent_cmd="$4"

  mkdir -p "$artifacts_dir" "$seed_dir"
  printf 'Run exactly one task.\n' >"$artifacts_dir/prompt.md"

  (
    cd "$repo_dir"
    AGENT_CMD="$agent_cmd" \
    HOME="$artifacts_dir/home" \
    GIT_AUTHOR_NAME="Container Runner" \
    GIT_AUTHOR_EMAIL="container-runner@example.com" \
    WORKTREE_DIR="$repo_dir" \
    ARTIFACTS_DIR="$artifacts_dir" \
    CODEX_SEED_DIR="$seed_dir" \
    /usr/bin/env bash "$TARGET_ENTRYPOINT"
  )
}

test_help_prints_usage_and_overrides() {
  local output
  output="$(bash "$TARGET_SCRIPT" --help)"

  assert_contains "$output" "Usage: run-task-loop-guarded.sh"
  assert_contains "$output" "--max-tasks <count>"
  assert_contains "$output" "Processes one ready or planned task by default"
  assert_contains "$output" "GUARD_IMAGE_TAG"
  assert_contains "$output" "CONTAINER_AGENT_CMD"
  assert_contains "$output" "The default behavior is still one task per invocation."
}

test_success_imports_patch_and_prints_commands() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output
  output="$(run_guarded_script "$repo_dir" "$leased_dir" success "$run_root" "$stub_dir" "$log_dir")"

  assert_contains "$output" "==> Guarded task iteration 1/1"
  assert_contains "$output" "Merged agent/t1-"

  local treehouse_log
  treehouse_log="$(cat "$log_dir/treehouse.log")"
  assert_contains "$treehouse_log" "get --lease --lease-holder guarded-task-loop:"
  assert_contains "$treehouse_log" "return $leased_dir"

  local branch_name
  branch_name="$(git -C "$repo_dir" for-each-ref --format='%(refname:short)' 'refs/heads/agent/*')"
  [ -n "$branch_name" ] || fail "expected imported agent branch to exist"
  assert_contains "$output" "$branch_name"

  local summary_text
  summary_text="$(git -C "$repo_dir" show "HEAD:docs/task-runs/T1-summary.md")"
  assert_contains "$summary_text" "Task completed inside stub container."

  local docker_log
  docker_log="$(cat "$log_dir/docker.log")"
  assert_contains "$docker_log" "--network none"
  assert_contains "$docker_log" "--cap-drop=ALL"
  assert_contains "$docker_log" "--security-opt no-new-privileges"
  assert_contains "$docker_log" "dst=/workspace/repo"
  assert_not_contains "$docker_log" "src=$leased_dir,dst=/workspace/repo"

  assert_file_exists "$run_root/latest/selected-task-id.txt"

  local principal_status
  principal_status="$(git -C "$repo_dir" status --short)"
  [ -z "$principal_status" ] || fail "expected principal checkout to remain clean"
}

test_success_imports_patch_with_multiline_status_marker() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo_with_multiline_status "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output
  output="$(run_guarded_script "$repo_dir" "$leased_dir" success "$run_root" "$stub_dir" "$log_dir")"

  assert_contains "$output" "Merged agent/t1-"
}

test_success_imports_patch_when_task_plan_is_in_docs_tasks_directory() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo_with_split_task_plan "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output
  output="$(run_guarded_script "$repo_dir" "$leased_dir" success "$run_root" "$stub_dir" "$log_dir")"

  assert_contains "$output" "Merged agent/t1-"

  local branch_name
  branch_name="$(git -C "$repo_dir" for-each-ref --format='%(refname:short)' 'refs/heads/agent/*')"
  [ -n "$branch_name" ] || fail "expected imported agent branch to exist"

  local task_plan_text
  task_plan_text="$(git -C "$repo_dir" show "$branch_name:docs/tasks/guarded-task.md")"
  assert_contains "$task_plan_text" "Progress recorded by guarded runner."
}

test_uses_runner_container_assets_when_called_from_another_repo() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output
  output="$(run_guarded_script "$repo_dir" "$leased_dir" success "$run_root" "$stub_dir" "$log_dir")"
  assert_contains "$output" "Merged agent/t1-"

  local docker_log
  docker_log="$(cat "$log_dir/docker.log")"
  assert_contains "$docker_log" "build -t skills-guarded-task-loop:latest -f $REPO_ROOT/guarded-container/Dockerfile $REPO_ROOT/guarded-container"
  assert_not_contains "$docker_log" "$repo_dir/guarded-container"
}

test_fails_when_container_exports_no_patch() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output=""
  local status=0
  set +e
  output="$(run_guarded_script "$repo_dir" "$leased_dir" missing-patch "$run_root" "$stub_dir" "$log_dir" 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "expected guarded script to fail when no patches are exported"
  assert_contains "$output" "No exported patches were produced"
}

test_fails_when_container_omits_commit_message_artifact() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output=""
  local status=0
  set +e
  output="$(run_guarded_script "$repo_dir" "$leased_dir" missing-commit-message "$run_root" "$stub_dir" "$log_dir" 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "expected guarded script to fail when commit metadata is missing"
  assert_contains "$output" "last-commit-message.txt was not created."
}

test_fails_when_principal_checkout_is_dirty() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local leased_dir="$tmp_dir/leased"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root"
  create_repo "$repo_dir"
  create_leased_worktree "$repo_dir" "$leased_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"
  printf 'local dirt\n' >"$repo_dir/local.txt"

  local output=""
  local status=0
  set +e
  output="$(run_guarded_script "$repo_dir" "$leased_dir" success "$run_root" "$stub_dir" "$log_dir" 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "expected guarded script to reject a dirty principal checkout"
  assert_contains "$output" "Current checkout has uncommitted changes"
}

test_processes_multiple_tasks_with_fresh_leases() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local lease_root="$tmp_dir/leases"
  local stub_dir="$tmp_dir/stubs"
  local log_dir="$tmp_dir/logs"
  local run_root="$tmp_dir/run-root"

  mkdir -p "$repo_dir" "$stub_dir" "$log_dir" "$run_root" "$lease_root"
  create_repo_with_three_tasks "$repo_dir"
  write_treehouse_stub "$stub_dir"
  write_docker_stub "$stub_dir"

  local output
  output="$(
    cd "$repo_dir" && \
      PATH="$stub_dir:$PATH" \
      STUB_LOG_DIR="$log_dir" \
      TREEHOUSE_SOURCE_REPO="$repo_dir" \
      TREEHOUSE_DYNAMIC_ROOT="$lease_root" \
      DOCKER_STUB_MODE=success \
      RUN_ROOT="$run_root" \
      bash "$TARGET_SCRIPT" --max-tasks 2
  )"

  assert_contains "$output" "==> Guarded task iteration 1/2"
  assert_contains "$output" "==> Guarded task iteration 2/2"
  assert_contains "$output" "Merged agent/t1-"
  assert_contains "$output" "Merged agent/t2-"
  assert_contains "$output" "Reached max task limit (--max-tasks 2). Stopping."

  local treehouse_log
  treehouse_log="$(cat "$log_dir/treehouse.log")"
  assert_contains "$treehouse_log" "return $lease_root/lease-1"
  assert_contains "$treehouse_log" "return $lease_root/lease-2"

  local get_count
  get_count="$(grep -c '^get ' "$log_dir/treehouse.log")"
  [ "$get_count" -eq 2 ] || fail "expected two treehouse lease acquisitions, got $get_count"

  local status_text
  status_text="$(git -C "$repo_dir" show HEAD:docs/TASKS.md)"
  assert_contains "$status_text" "## T1"
  assert_contains "$status_text" "## T2"
  assert_contains "$status_text" "## T3"
  assert_contains "$status_text" "Status: done"
  assert_contains "$status_text" "Status: ready"

  local summary_t1
  summary_t1="$(git -C "$repo_dir" show HEAD:docs/task-runs/T1-summary.md)"
  assert_contains "$summary_t1" "Task completed inside stub container."

  local summary_t2
  summary_t2="$(git -C "$repo_dir" show HEAD:docs/task-runs/T2-summary.md)"
  assert_contains "$summary_t2" "Task completed inside stub container."
}

test_rejects_invalid_max_tasks_flag() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"

  mkdir -p "$repo_dir"
  create_repo "$repo_dir"

  local output=""
  local status=0
  set +e
  output="$(cd "$repo_dir" && bash "$TARGET_SCRIPT" --max-tasks 0 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "expected guarded script to reject invalid --max-tasks"
  assert_contains "$output" "--max-tasks must be a positive integer."
}

test_entrypoint_fails_when_agent_commits_without_commit_message_artifact() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local repo_dir="$tmp_dir/repo"
  local artifacts_dir="$tmp_dir/artifacts"
  local seed_dir="$tmp_dir/seed"
  local agent_script="$tmp_dir/agent.sh"

  create_container_repo "$repo_dir"

cat >"$agent_script" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'agent change\n' > agent.txt
git add agent.txt
git commit -m "Agent-owned commit" >/dev/null
EOF
  chmod +x "$agent_script"

  local output=""
  local status=0
  set +e
  output="$(run_container_entrypoint "$repo_dir" "$artifacts_dir" "$seed_dir" "bash \"$agent_script\"" 2>&1)"
  status=$?
  set -e

  [ "$status" -ne 0 ] || fail "expected entrypoint to fail when agent-created commits omit commit metadata"
  assert_contains "$output" "Commit message file was not created."
}

main() {
  [ -f "$TARGET_SCRIPT" ] || fail "missing target script: $TARGET_SCRIPT"
  [ -f "$TARGET_ENTRYPOINT" ] || fail "missing target entrypoint: $TARGET_ENTRYPOINT"
  test_help_prints_usage_and_overrides
  test_success_imports_patch_and_prints_commands
  test_success_imports_patch_with_multiline_status_marker
  test_success_imports_patch_when_task_plan_is_in_docs_tasks_directory
  test_uses_runner_container_assets_when_called_from_another_repo
  test_processes_multiple_tasks_with_fresh_leases
  test_rejects_invalid_max_tasks_flag
  test_fails_when_container_exports_no_patch
  test_fails_when_container_omits_commit_message_artifact
  test_fails_when_principal_checkout_is_dirty
  test_entrypoint_fails_when_agent_commits_without_commit_message_artifact
  echo "PASS: guarded task loop"
}

main "$@"
