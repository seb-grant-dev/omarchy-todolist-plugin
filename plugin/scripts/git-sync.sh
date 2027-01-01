#!/usr/bin/env bash
# One step of a dataDir sync, run by GitSync.qml:
#
#   fetch      network only; touches no files in dataDir
#   integrate  commits local changes, then rebases onto what was fetched
#   push       network only
#
# Only `integrate` changes files, so the plugin only has to hold edits while
# that step runs. Exit codes: 0 ok, 2 no `origin` remote, 3 not a git repo,
# anything else is a failure to retry next cycle.
set -u
step=$1
cd "$2" || exit 1

# There's no terminal to answer a credentials prompt.
export GIT_TERMINAL_PROMPT=0

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 3
has_origin() { git remote get-url origin >/dev/null 2>&1; }

case $step in
  fetch)
    has_origin || exit 2
    git fetch --quiet origin
    ;;
  integrate)
    # Timeouts stop a stuck hook or signing prompt from holding edits for long.
    git add -A || exit 1
    git diff --cached --quiet \
      || timeout 20 git commit --quiet -m "Auto-sync: $(date -Iseconds)" || exit 1
    has_origin || exit 0
    branch=$(git symbolic-ref --quiet --short HEAD) || exit 1
    # Nothing to rebase onto until the first push to an empty remote.
    git rev-parse --verify --quiet "refs/remotes/origin/$branch" >/dev/null || exit 0
    if ! timeout 20 git rebase --quiet "origin/$branch"; then
      git rebase --abort >/dev/null 2>&1
      exit 1
    fi
    ;;
  push)
    branch=$(git symbolic-ref --quiet --short HEAD) || exit 1
    git push --quiet origin "$branch"
    ;;
  *)
    echo "usage: git-sync.sh fetch|integrate|push <dir>" >&2
    exit 64
    ;;
esac
