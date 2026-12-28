# Finish (or ship) the workmux worktree of the current pane.
# Usage: tmux-workmux-finish <pr|merge|approve|approve-merge|local|remove|close|url|open>
# Run in the pane's directory from the prefix X menu: in a popup for the
# interactive actions, with run-shell for url/open (feedback via tmux
# display-message).
#
#   pr      push the branch and create the PR on GitHub, no prompt: title =
#           first commit subject, body = subjects of the following commits;
#           then open it in the browser and close the popup
#   merge   merge the PR on GitHub, fast-forward the base branch of the main
#           worktree, then remove worktree + branch + session
#           (refused by GitHub if approvals/checks are missing: nothing removed)
#   approve approve the PR on GitHub (review worktrees, see prefix X R),
#           keep the worktree
#   approve-merge
#           approve, then merge + remove like `merge`.
#           Both ask before going on when the PR head is not the commit
#           checked out here (PR updated since the review, local commits).
#           merge / approve-merge / local: when the worktree was started from
#           a ~/org/TODO.org task (SPC n O, workmux-todo), ask whether to mark
#           that task DONE once merged (y/N, through the Emacs daemon).
#           merge / approve-merge of someone else's PR (a review, see prefix
#           X R): once merged, add "Review PR o/r#N: title (url)" to
#           ~/org/TODO.org as DONE, stamped today (no question).
#   url     copy the PR URL (tmux buffer + X clipboard)
#   open    open the PR in the browser
#   local   workmux merge: local merge into main, then cleanup
#   remove  workmux remove: no merge (workmux asks for confirmation)
#   close   workmux close: close the session, keep the worktree
#
# gh is not pinned: the one on PATH carries the user's auth (keyring).

MERGE_METHOD="--squash" # --squash | --merge | --rebase

red=$'\033[31m' green=$'\033[32m' yellow=$'\033[33m' bold=$'\033[1m' reset=$'\033[0m'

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
warn() { printf '%s! %s%s\n' "$yellow" "$*" "$reset"; }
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

# PR of the current branch: sets number, state, head, base, url, author,
# title.
load_pr() {
  local pr
  pr="$(gh pr view --json number,state,headRefOid,baseRefName,url,author,title \
    --jq '"\(.number)\t\(.state)\t\(.headRefOid)\t\(.baseRefName)\t\(.url)\t\(.author.login)\t\(.title)"' 2>/dev/null)" ||
    fail "No PR for $branch: create it first (p)"
  IFS=$'\t' read -r number state head base url author title <<<"$pr"
  echo "PR #$number ($state) $url"
}

# Approving says "what I tested is good": warn when GitHub's PR head is not
# the commit checked out here.
check_tested_head() {
  local local_head
  local_head="$(git rev-parse HEAD)"
  [ "$local_head" = "$head" ] && return 0
  warn "PR head is ${head:0:12} but this worktree is at ${local_head:0:12}"
  warn "(PR updated since the checkout, or local commits): you did not test what GitHub has"
  confirm "Continue anyway?" || fail "Aborted"
}

# Merged PR of someone else (a review): DONE entry in TODO.org. Never fails.
log_review() {
  local me
  if ! me="$(gh api user --jq .login 2>/dev/null)"; then
    warn "Cannot get your GitHub login: PR #$number not added to TODO.org"
    return 0
  fi
  [ "$author" != "$me" ] || return 0
  [[ "$url" =~ ^https://github\.com/([^/]+/[^/]+)/pull/ ]] || return 0
  todo_log_review "${BASH_REMATCH[1]}" "$number" "$title" "$url"
}

case "$action" in
  pr)
    base="$(gh repo view --json defaultBranchRef --jq .defaultBranchRef.name)" ||
      fail "Cannot get the default branch from GitHub"
    git fetch -q origin "$base" || fail "Cannot fetch origin/$base"
    mapfile -t commits < <(git log --reverse --no-merges --format=%s "origin/$base..HEAD")
    [ "${#commits[@]}" -gt 0 ] || fail "No commits on $branch ahead of origin/$base"
    title="${commits[0]}"
    body=""
    for c in "${commits[@]:1}"; do body+="- $c"$'\n'; done
    # Pushing first + --head: gh does not ask where to push.
    # --title + --body (even empty): gh does not ask for them.
    git push -q -u origin HEAD || fail "git push failed"
    url="$(gh pr create --base "$base" --head "$branch" --title "$title" --body "$body")" ||
      fail "gh pr create failed"
    # Open it from the tmux server (this script's "open" action): a browser
    # started here could be killed with the popup, which closes on exit.
    tmux run-shell -b -c "$top" "$(printf '%q open' "$0")"
    notify "PR created: $url"
    ;;

  approve)
    load_pr
    [ "$state" = OPEN ] || fail "PR #$number is $state"
    check_tested_head
    confirm "Approve PR #$number?" || fail "Aborted"
    gh pr review "$number" --approve || fail "Approval refused"
    notify "PR #$number approved: $url"
    ;;

  merge | approve-merge)
    [ -z "$(git status --porcelain)" ] || fail "Uncommitted changes in $wt: commit or stash first"
    load_pr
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
        if [ "$action" = approve-merge ]; then
          check_tested_head
          confirm "Approve + merge PR #$number ($MERGE_METHOD) and remove $wt?" || fail "Aborted"
          gh pr review "$number" --approve || fail "Approval refused: nothing merged nor removed"
          ok "PR #$number approved"
        else
          confirm "Merge PR #$number ($MERGE_METHOD) and remove $wt?" || fail "Aborted"
        fi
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

    # Asked now: the removal below kills this session and the popup.
    todo_offer_done "$top"
    log_review

    # PR is merged: deleting its branch on GitHub is just cleanup (the PR and
    # its commits stay). May already be gone (auto-delete of head branches).
    git push origin --delete "$branch" >/dev/null 2>&1 && ok "Remote branch deleted"
    # Bring the merge into the main worktree's local base branch. Done before
    # the removal, which kills this session (and the popup). Fast-forward
    # only; a failure is just a warning: the PR is merged, cleanup goes on.
    main="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
    if [ "$(git -C "$main" branch --show-current 2>/dev/null)" = "$base" ]; then
      # Checked out: update the working tree too (keeps non-conflicting
      # local changes, refuses otherwise).
      update=(pull -q --ff-only origin "$base")
    else
      # Not checked out there: move the ref only (refused if not a fast-forward).
      update=(fetch -q origin "$base:$base")
    fi
    if git -C "$main" "${update[@]}"; then
      ok "$base updated in $main"
    else
      warn "Could not fast-forward $base in $main: update it by hand"
      pause "Press Enter to remove $wt"
    fi
    # Clean tree and HEAD == merged PR head were checked above
    workmux remove --force "$wt" || fail "workmux remove failed"
    ;;

  local)
    if todo_link_read "$top"; then
      # Keep the session alive to ask about the task, then clean up.
      workmux merge --keep "$wt" || fail "workmux merge failed"
      todo_offer_done "$top"
      workmux remove --force "$wt" || fail "workmux remove failed"
    else
      workmux merge "$wt" || fail "workmux merge failed"
    fi
    ;;
  remove) workmux remove "$wt" || fail "workmux remove failed" ;;
  close) workmux close "$wt" || fail "workmux close failed" ;;
  *) fail "Unknown action '$action' (pr|merge|approve|approve-merge|local|remove|close|url|open)" ;;
esac
