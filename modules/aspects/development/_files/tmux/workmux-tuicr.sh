# Review the uncommitted changes of the current worktree in `tuicr -w`, kept
# open: the workmux `tuicr` window (files/workmux/config.yaml).
# Usage: workmux-tuicr
#
# tuicr follows later changes by itself (diff_watch_interval_ms in
# ~/.config/tuicr/config.toml), but `tuicr -w` refuses to start on a clean
# tree ("No changes to review"), which a fresh worktree is. So:
#   - clean tree: wait for a first change (git status polled every
#     $WORKMUX_TUICR_POLL s, default 2), then start tuicr;
#   - tuicr exits and the tree is clean (all committed / reverted): wait
#     again;
#   - tuicr exits otherwise (:q, error): Enter reopens it.
# Ctrl-C (while waiting) leaves the window's shell.

poll="${WORKMUX_TUICR_POLL:-2}"

fail() {
  printf 'workmux-tuicr: %s\n' "$*" >&2
  exit 1
}

[ "$#" -eq 0 ] || fail "usage: workmux-tuicr (no arguments)"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "not in a git work tree: $PWD"

# dirty: any staged, unstaged or untracked (not ignored) change, what
# `tuicr -w` shows. Fails (exit) when git does, e.g. worktree removed.
dirty() {
  local out
  out="$(git status --porcelain)" || fail "git status failed in $PWD"
  [ -n "$out" ]
}

waiting=""
while :; do
  if ! dirty; then
    if [ -z "$waiting" ]; then
      printf '\033[H\033[2J'
      printf 'No local changes in %s yet: tuicr -w starts on the first one.\n' "$PWD"
      printf '(Ctrl-C: shell)\n'
      waiting=1
    fi
    sleep "$poll"
    continue
  fi
  waiting=""
  rc=0
  tuicr -w || rc=$?
  dirty || continue
  printf '\ntuicr exited (%s). Enter: reopen it · Ctrl-C: shell ' "$rc"
  read -r _ || exit 0
done
