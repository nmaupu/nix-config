# Finish (or ship) the workmux worktree of the current pane.
# Usage: tmux-workmux-finish <pr|merge|local|remove|close|url|open>
# Run in the pane's directory from the prefix X menu: in a popup for the
# interactive actions, with run-shell for url/open (feedback via tmux
# display-message).
#
#   pr      create the PR on GitHub (gh, interactive: push, title, body)
#   merge   merge the PR on GitHub, then remove worktree + branch + session
#           (refused by GitHub if approvals/checks are missing: nothing removed)
#   url     copy the PR URL (tmux buffer + X clipboard)
#   open    open the PR in the browser
#   local   workmux merge: local merge into main, then cleanup
#   remove  workmux remove: no merge (workmux asks for confirmation)
#   close   workmux close: close the session, keep the worktree
#
# gh is not pinned: the one on PATH carries the user's auth (keyring).

MERGE_METHOD="--squash" # --squash | --merge | --rebase

red=$'\033[31m' green=$'\033[32m' bold=$'\033[1m' reset=$'\033[0m'

pause() {
  printf '\n%s' "${1:-Press Enter to close}"
  read -r _ || true
}
fail() {
  printf '\n%s✗ %s%s\n' "$red" "$*" "$reset"
  pause
  exit 1
}
ok() { printf '%s✓ %s%s\n' "$green" "$*" "$reset"; }
confirm() {
  local answer
  printf '%s%s%s [y/N] ' "$bold" "$1" "$reset"
  read -r answer || return 1
  [[ "$answer" == [yY] ]]
}

action="${1:-}"

# --- non-interactive: url / open (any branch, run with run-shell) ---------
notify() { tmux display-message -d 4000 "$*"; }
case "$action" in
  url)
    url="$(gh pr view --json url --jq .url 2>/dev/null)" || {
      notify "No PR for the current branch"
      exit 0
    }
    tmux set-buffer -- "$url"
    # xclip stays in the background to own the selection: its stdout/stderr
    # must not be tmux's, or run-shell waits for it forever.
    printf '%s' "$url" | xclip -selection clipboard >/dev/null 2>&1 || true
    notify "Copied: $url"
    exit 0
    ;;
  open)
    gh pr view --web >/dev/null 2>&1 || notify "No PR for the current branch"
    exit 0
    ;;
esac

# --- interactive actions (popup) -------------------------------------------
top="$(git rev-parse --show-toplevel 2>/dev/null)" || fail "Not in a git repository"
cd "$top" || fail "Cannot cd to $top"
# A linked worktree has its own git dir; the main one shares the common dir.
if [ "$(git rev-parse --path-format=absolute --git-dir)" = \
  "$(git rev-parse --path-format=absolute --git-common-dir)" ]; then
  fail "$top is the main worktree, not a workmux one"
fi
wt="$(basename "$top")"
branch="$(git branch --show-current)"
[ -n "$branch" ] || fail "Detached HEAD in $wt"

printf '%sworktree%s %s   %sbranch%s %s\n\n' "$bold" "$reset" "$wt" "$bold" "$reset" "$branch"

case "$action" in
  pr)
    gh pr create || fail "gh pr create failed"
    ok "PR created"
    pause
    ;;

  merge)
    [ -z "$(git status --porcelain)" ] || fail "Uncommitted changes in $wt: commit or stash first"
    pr="$(gh pr view --json number,state,headRefOid,url \
      --jq '"\(.number)\t\(.state)\t\(.headRefOid)\t\(.url)"' 2>/dev/null)" ||
      fail "No PR for $branch: create it first (p)"
    IFS=$'\t' read -r number state head url <<<"$pr"
    echo "PR #$number ($state) $url"
    # Removing the worktree deletes the local branch: refuse to lose commits
    # that are not in the PR. Being behind is fine (review suggestions
    # committed on GitHub, "Update branch"...). refs/pull/N/head survives the
    # deletion of the branch on GitHub.
    git fetch -q origin "refs/pull/$number/head" 2>/dev/null ||
      fail "Cannot fetch the PR head from origin"
    git merge-base --is-ancestor HEAD FETCH_HEAD ||
      fail "Local commits are not in PR #$number: push them first"

    case "$state" in
      OPEN)
        confirm "Merge PR #$number ($MERGE_METHOD) and remove $wt?" || fail "Aborted"
        # Never --admin: GitHub then refuses the merge when approvals or
        # required checks are missing.
        # --match-head-commit: merge exactly the PR head checked above.
        # No --delete-branch: gh would check out the default branch here,
        # which fails in a worktree. The remote branch is deleted below.
        gh pr merge "$number" "$MERGE_METHOD" --match-head-commit "$head" ||
          fail "Merge refused: nothing removed"
        # gh may succeed without merging: merge queue, or auto-merge enabled
        # while checks are pending. Deleting the branch would then close the
        # PR: only clean up once GitHub reports it MERGED.
        state="$(gh pr view "$number" --json state --jq .state)" || state="?"
        [ "$state" = MERGED ] ||
          fail "PR #$number is $state, not merged yet (queued / auto-merge?): nothing removed. Run again once merged."
        ok "PR #$number merged"
        ;;
      MERGED)
        confirm "PR #$number already merged. Remove $wt?" || fail "Aborted"
        ;;
      *) fail "PR #$number is $state" ;;
    esac

    # PR is merged: deleting its branch on GitHub is just cleanup (the PR and
    # its commits stay). May already be gone (auto-delete of head branches).
    git push origin --delete "$branch" >/dev/null 2>&1 && ok "Remote branch deleted"
    # Clean tree and HEAD == merged PR head were checked above
    workmux remove --force "$wt" || fail "workmux remove failed"
    ;;

  local) workmux merge "$wt" || fail "workmux merge failed" ;;
  remove) workmux remove "$wt" || fail "workmux remove failed" ;;
  close) workmux close "$wt" || fail "workmux close failed" ;;
  *) fail "Unknown action '$action' (pr|merge|local|remove|close|url|open)" ;;
esac
