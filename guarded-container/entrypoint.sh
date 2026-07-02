#!/usr/bin/env bash
set -euo pipefail

WORKTREE_DIR="${WORKTREE_DIR:-/workspace/repo}"
ARTIFACTS_DIR="${ARTIFACTS_DIR:-/artifacts}"
CODEX_SEED_DIR="${CODEX_SEED_DIR:-/seed/codex}"
CODEX_HOME="${CODEX_HOME:-${HOME:-/home/node}/.codex}"
BASELINE_SHA=""

worktree_has_changes() {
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

copy_codex_seed() {
  if [ ! -d "$CODEX_SEED_DIR" ]; then
    return 0
  fi

  mkdir -p "$CODEX_HOME"

  if [ -n "$(find "$CODEX_SEED_DIR" -mindepth 1 -print -quit 2>/dev/null)" ]; then
    cp -R "$CODEX_SEED_DIR"/. "$CODEX_HOME"/
  fi
}

read_commit_message() {
  if [ ! -s "$ARTIFACTS_DIR/last-commit-message.txt" ]; then
    echo "Commit message file was not created." >&2
    exit 1
  fi

  local commit_message
  commit_message="$(head -n 1 "$ARTIFACTS_DIR/last-commit-message.txt" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  if [ -z "$commit_message" ]; then
    echo "Commit message is empty." >&2
    exit 1
  fi

  printf '%s\n' "$commit_message"
}

commit_if_needed() {
  local commit_message

  if ! worktree_has_changes; then
    return 0
  fi

  commit_message="$(read_commit_message)"
  git add -A
  git commit -m "$commit_message" >/dev/null
}

export_patch_series() {
  mkdir -p "$ARTIFACTS_DIR/patches"
  git format-patch --output-directory "$ARTIFACTS_DIR/patches" "$BASELINE_SHA"..HEAD >/dev/null
}

if [ ! -d "$WORKTREE_DIR/.git" ] && [ ! -f "$WORKTREE_DIR/.git" ]; then
  echo "Container worktree is missing git metadata: $WORKTREE_DIR" >&2
  exit 1
fi

if [ ! -f "$ARTIFACTS_DIR/prompt.md" ]; then
  echo "Prompt file is missing: $ARTIFACTS_DIR/prompt.md" >&2
  exit 1
fi

if [ -z "${AGENT_CMD:-}" ]; then
  echo "AGENT_CMD is required inside the guarded container." >&2
  exit 1
fi

copy_codex_seed

cd "$WORKTREE_DIR"
git config user.name "${GIT_AUTHOR_NAME:-Guarded Task Loop}"
git config user.email "${GIT_AUTHOR_EMAIL:-guarded-task-loop@example.invalid}"
BASELINE_SHA="$(git rev-parse HEAD)"

set +e
bash -lc "$AGENT_CMD < \"$ARTIFACTS_DIR/prompt.md\""
agent_exit=$?
set -e

if [ "$agent_exit" -ne 0 ]; then
  exit "$agent_exit"
fi

commit_if_needed

if [ "$(git rev-parse HEAD)" = "$BASELINE_SHA" ]; then
  exit 0
fi

read_commit_message >/dev/null
export_patch_series
