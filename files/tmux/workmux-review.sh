# Check out a GitHub PR in a workmux worktree to review it, then switch to it.
# Usage: tmux-workmux-review  (run in a popup from the prefix X menu)
#
#   1. PR:   fzf list of the open PRs assigned to me or waiting for my review
#            (gh search), minus the ones assigned to someone else and the
#            Renovate ones not assigned to me, and the ones of the ignored
#            repos (see ignored_repos, list_prs).
#            Typing/pasting a PR URL in the query uses it instead.
#            The list is cached $PR_LIST_TTL seconds (gh search is slow);
#            ctrl-r in fzf refreshes it.
#            (--list-prs, internal: refresh the cache and print the list,
#            for that ctrl-r binding.)
#            ctrl-o opens the selected PR (or the pasted URL) in the browser
#            and stays in fzf: no clone lookup, fetch nor worktree.
#            (--open <query> <url>, internal: for that binding.)
#   2. repo: the local clone of the PR's repo, among known_repos
#            (workmux-repos.sh; matched on the origin remote, no cloning).
#   3. sync: fetch the PR head (pull/N/head on origin, fork PRs included) and
#      bring a leftover local PR branch (or its worktree) up to date with it:
#      workmux reuses an existing local branch as is, so a branch kept from
#      a previous review (typically Renovate's) would show stale code.
#      Behind: fast-forward. Diverged (force-pushed / rebased): reset after
#      confirmation (default yes; the old tip is printed and stays in the
#      reflog). Local commits on top of the PR head, or uncommitted changes
#      in the worktree: left as is, with a warning.
#   4. workmux add --pr with the $PROFILE Pi profile and a review prompt,
#      or, if the PR already has a worktree, reopen it (no new prompt). New
#      worktree: asks whether to start the review now (default yes); no =
#      Pi starts idle with the prompt pre-filled in its input, unsent (see
#      prefill_pi). Then switch to its session.
#   5. tuicr: add a `tuicr-pr` window (after the workmux ones: emacs, term,
#      pi, tuicr = local changes) with the PR diff in tuicr, and focus it.
#      Reopening reuses the window if still there.
#
# Esc cancels. Errors keep the popup open.
# gh is not pinned: the one on PATH carries the user's auth (keyring).

PROFILE="opus"
PR_LIST_TTL=300
# owner/repo (case-insensitive) whose PRs are left out of the PR list (too
# many review requests via CODEOWNERS teams). A pasted PR URL still works.
# Public ones here; private ones (not committed) in $ignored_repos_file.
IGNORED_REPOS=()
ignored_repos_file="${XDG_CONFIG_HOME:-$HOME/.config}/workmux/review-ignored-repos"
pr_cache_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/tmux-workmux-review"
pr_cache="$pr_cache_dir/prs.tsv"

red=$'\033[31m' green=$'\033[32m' yellow=$'\033[33m' bold=$'\033[1m' reset=$'\033[0m'

fail() {
  printf '\n%s✗ %s%s\n\n%s' "$red" "$*" "$reset" 'Press Enter to close'
  read -r _ || true
  exit 1
}
ok() { printf '%s✓ %s%s\n' "$green" "$*" "$reset"; }
# Warnings pause the popup before switching away (see the end).
warned=""
warn() {
  printf '%s! %s%s\n' "$yellow" "$*" "$reset"
  warned=1
}
# confirm <question> <default y|n>
confirm() {
  local hint="[y/N]" answer=""
  [ "$2" = y ] && hint="[Y/n]"
  read -rp "$1 $hint " answer || true
  [[ "${answer:-$2}" == [yY]* ]]
}

list_only="" open_only=""
case "$#:${1:-}" in
  0:) ;;
  1:--list-prs) list_only=1 ;;
  3:--open) open_only=1 ;;
  *) fail "Usage: tmux-workmux-review" ;;
esac

# prefill_pi <session> <text>: type <text> into Pi's input (pi window of the
# session) without submitting it. workmux types `pi` into a shell there:
# wait until pi runs with bracketed paste on (its TUI is up and the shell no
# longer reads the pane, so nothing gets executed), then bracket-paste (-p,
# -r: newlines kept as is) so newlines stay newlines instead of Enter.
# Pi shows texts over 10 lines / 1000 chars as a [paste #1 …] marker
# (expanded when sent).
prefill_pi() {
  local pane="" i buf="workmux-review-$$"
  printf 'Waiting for Pi…\n'
  for ((i = 0; i < 60; i++)); do
    pane="$(tmux list-panes -s -t "=$1" \
      -F '#{pane_id}'$'\t''#{window_name}'$'\t''#{pane_current_command}'$'\t''#{bracket_paste_flag}' |
      awk -F'\t' '!found && $2 == "pi" && $3 == "pi" && $4 == 1 { print $1; found = 1 }')"
    [ -n "$pane" ] && break
    sleep 0.5
  done
  if [ -z "$pane" ]; then
    warn "Pi not ready after 30s: review prompt not pre-filled"
    return
  fi
  if ! printf '%s' "$2" | tmux load-buffer -b "$buf" - ||
    ! tmux paste-buffer -p -r -d -b "$buf" -t "$pane"; then
    warn "Cannot paste the review prompt into Pi"
    return
  fi
  ok "Review prompt pre-filled in Pi (not sent)"
}

# path<TAB>owner/repo (lowercase), one line per git repo with a GitHub origin
list_repos() {
  local repo url
  while IFS=$'\t' read -r _ repo; do
    url="$(git -C "$repo" remote get-url origin 2>/dev/null)" || continue
    # git@github.com:o/r.git, https://github.com/o/r, ssh://git@github.com/o/r
    [[ "$url" == *github.com[/:]* ]] || continue
    url="${url#*github.com[/:]}"
    url="${url%/}"
    url="${url%.git}"
    printf '%s\t%s\n' "$repo" "${url,,}"
  done < <(known_repos)
}

# ignored_repos: one owner/repo per line, $IGNORED_REPOS then the lines of
# $ignored_repos_file (private, not managed here; optional): one owner/repo
# per line, blank lines and # comments skipped.
ignored_repos() {
  local line
  for line in ${IGNORED_REPOS[@]+"${IGNORED_REPOS[@]}"}; do
    printf '%s\n' "$line"
  done
  [ -r "$ignored_repos_file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [ -z "$line" ] || printf '%s\n' "$line"
  done <"$ignored_repos_file"
}

# One TSV line per open PR waiting on me: repo, #number, title, author, url
# review-requested:@me also matches requests to my teams (CODEOWNERS), e.g.
# every Renovate PR, which Renovate then assigns to one team member:
# - Renovate PRs (author login contains "renovate"): only the ones assigned
#   to me; unassigned ones are skipped too.
# - other PRs: skip the ones assigned to someone other than me or their
#   author (self-assigned human PRs stay). Unassigned ones stay.
# PRs of the ignored_repos are skipped.
list_prs() {
  local q me ignored
  me="$(gh api user --jq .login)" || return 1
  ignored="$(ignored_repos)" || return 1
  # exit: leaves the loop's pipeline subshell, failing the pipeline (pipefail)
  # instead of caching a half list.
  for q in --assignee --review-requested; do
    gh search prs --state open "$q" @me --limit 100 \
      --json number,title,url,repository,author,assignees,isDraft || exit 1
  done | jq -rs --arg me "$me" --arg ignored "$ignored" '
    ($ignored | ascii_downcase | split("\n") | map(select(. != ""))) as $ignored
    | add | unique_by(.url) | sort_by(.repository.nameWithOwner, .number)
    | .[]
    | select(.repository.nameWithOwner | ascii_downcase | IN($ignored[]) | not)
    | .author.login as $author
    | select(if $author | test("renovate"; "i")
        then any(.assignees[]; .login == $me)
        else (.assignees | length == 0
          or any(.[]; .login == $me or .login == $author))
        end)
    | [ .repository.name,
        "#\(.number)",
        ((if .isDraft then "[draft] " else "" end) + .title),
        "(\(.author.login | sub("\\[bot\\]$"; "")))",
        .url ]
    | @tsv'
}

# refresh_prs: list_prs into $pr_cache, atomically; untouched on failure.
refresh_prs() {
  local tmp="$pr_cache.$$"
  mkdir -p "$pr_cache_dir" || return 1
  if list_prs >"$tmp" && mv -f "$tmp" "$pr_cache"; then
    return 0
  fi
  rm -f "$tmp"
  return 1
}

# Age of $pr_cache in seconds, nothing if there is none.
pr_cache_age() {
  local mtime
  mtime="$(stat -c %Y "$pr_cache" 2>/dev/null)" || return 0
  echo $(($(date +%s) - mtime))
}

pr_url_re='^https://github\.com/([^/]+/[^/]+)/pull/([0-9]+)'

# awk filters below read their whole input (no `exit`): an early exit would
# SIGPIPE the producer, and pipefail + errexit would then kill the script.

# --- 1. PR -------------------------------------------------------------------
# fzf's ctrl-o: --open <query> <selected PR URL>. The query wins when it is a
# PR URL (like Enter). Opened from the tmux server (run-shell -b), like
# workmux-finish's "open": a browser started from the popup could be killed
# with it. Feedback via tmux messages (fzf's screen stays clean).
if [ -n "$open_only" ]; then
  url="$3"
  [[ "$2" =~ $pr_url_re ]] && url="$2"
  if [[ "$url" =~ $pr_url_re ]]; then
    url="https://github.com/${BASH_REMATCH[1]}/pull/${BASH_REMATCH[2]}"
    tmux run-shell -b "$(printf 'gh pr view --web %q >/dev/null 2>&1 || tmux display-message -d 4000 %q' \
      "$url" "Cannot open $url")"
    tmux display-message -d 2000 "Opening $url"
  else
    tmux display-message -d 4000 "No PR selected, nor PR URL in the query"
  fi
  exit 0
fi

# fzf's ctrl-r: on failure, keep showing the last list rather than nothing
# (stderr would garble fzf's screen).
if [ -n "$list_only" ]; then
  refresh_prs 2>/dev/null || true
  cat "$pr_cache" 2>/dev/null || true
  exit 0
fi

header='Enter: review the selected PR, or the PR URL pasted in the query · ctrl-o: open it in the browser · ctrl-r: refresh'
age="$(pr_cache_age)"
if [ -n "$age" ] && [ "$age" -ge 0 ] && [ "$age" -lt "$PR_LIST_TTL" ]; then
  list_header="$header"$'\n'"PR list from $((age / 60)) min ago"
else
  printf 'Fetching PRs waiting for me…\n'
  refresh_prs || fail "gh search prs failed (gh auth status?)"
  list_header="$header"
fi
prs="$(cat "$pr_cache")" || fail "Cannot read $pr_cache"

# --print-query: line 1 = query, line 2 = selection (absent when nothing matches)
# ctrl-r: this script again ("$0": its absolute path, as run from tmux or
# PATH) with --list-prs. reload:/change-header: take the rest of the string.
# ctrl-o: {q} in the template makes fzf run it even when nothing matches
# (pasted URL of a PR not in the list); {5} (URL) is then ''.
set +e
out="$(printf '%s' "$prs" | fzf --reverse --print-query \
  --delimiter=$'\t' --with-nth=1..4 \
  --header "$list_header" \
  --bind "ctrl-o:execute-silent($0 --open {q} {5})" \
  --bind "ctrl-r:reload($0 --list-prs)+change-header:$header" \
  --prompt 'PR> ')"
rc=$?
set -e
[ "$rc" -eq 130 ] && exit 0 # Esc
[ "$rc" -le 1 ] || fail "fzf failed"
query="$(sed -n 1p <<<"$out")"
selected="$(sed -n 2p <<<"$out")"

# A pasted URL wins over whatever it happens to fuzzy-match.
if [[ "$query" =~ $pr_url_re ]]; then
  url="$query"
elif [ -n "$selected" ]; then
  url="${selected##*$'\t'}"
elif [ -n "$query" ]; then
  fail "Not a GitHub PR URL: $query"
else
  exit 0
fi
[[ "$url" =~ $pr_url_re ]] || fail "Not a GitHub PR URL: $url"
name="${BASH_REMATCH[1]}" number="${BASH_REMATCH[2]}"
slug="${name,,}" # list_repos is lowercase
url="https://github.com/$name/pull/$number"

# --- 2. repo -----------------------------------------------------------------
repo="$(list_repos | awk -F'\t' -v s="$slug" '!found && $2 == s { print $1; found = 1 }')"
[ -n "$repo" ] || fail "No local clone of $slug in the known repos: clone it first"
cd "$repo" || fail "Cannot cd to $repo"

pr="$(gh pr view "$url" --json title,headRefName,isCrossRepository,headRepositoryOwner,state \
  --jq '"\(.state)\t\(.headRefName)\t\(.isCrossRepository)\t\(.headRepositoryOwner.login)\t\(.title)"')" ||
  fail "Cannot read $url (gh auth status?)"
IFS=$'\t' read -r state head_ref is_fork fork_owner title <<<"$pr"
[ "$state" = OPEN ] || fail "PR #$number is $state"

printf '\n%s%s #%s%s  %s\n\n' "$bold" "$name" "$number" "$reset" "$title"

# Local branch name workmux gives a PR checkout (fork PRs: owner-prefixed).
branch="$head_ref"
[ "$is_fork" = true ] && branch="$fork_owner-$head_ref"

# Worktree of a branch, from `git worktree list --porcelain`
worktree_of() {
  git worktree list --porcelain | awk -v b="refs/heads/$1" '
    /^worktree / { wt = substr($0, 10) }
    !found && $0 == "branch " b { print wt; found = 1 }'
}

# --- 3. sync with the PR head -------------------------------------------------
printf 'Fetching PR #%s…\n' "$number"
git fetch -q origin "+refs/pull/$number/head" || fail "Cannot fetch PR #$number from origin"
pr_head="$(git rev-parse --verify -q 'FETCH_HEAD^{commit}')" || fail "No PR head in FETCH_HEAD"

# relation <commit>: same / behind / ahead / diverged, relative to the PR head
relation() {
  if [ "$1" = "$pr_head" ]; then
    echo same
  elif git merge-base --is-ancestor "$1" "$pr_head"; then
    echo behind
  elif git merge-base --is-ancestor "$pr_head" "$1"; then
    echo ahead
  else
    echo diverged
  fi
}
local_only() { git rev-list --count "$pr_head..$1"; }
short() { git rev-parse --short=12 "$1"; }

# Local branch without a worktree: move the ref (keeps the branch reflog).
sync_branch() {
  local cur
  cur="$(git rev-parse "refs/heads/$branch")"
  case "$(relation "$cur")" in
    same) ;;
    behind)
      git update-ref -m "tmux-workmux-review: PR #$number head" "refs/heads/$branch" "$pr_head" "$cur"
      ok "Local branch $branch fast-forwarded to the PR head ($(short "$pr_head"))"
      ;;
    ahead) warn "Local branch $branch has $(local_only "$cur") commit(s) on top of the PR head: kept" ;;
    diverged)
      warn "Local branch $branch ($(short "$cur")) has diverged from the PR head ($(short "$pr_head")): force-pushed / rebased?"
      if confirm "Reset $branch to the PR head?" y; then
        git update-ref -m "tmux-workmux-review: reset to PR #$number head" "refs/heads/$branch" "$pr_head" "$cur"
        ok "Local branch $branch reset to the PR head (was $(short "$cur"))"
      else
        warn "Reviewing the local branch $branch as is"
      fi
      ;;
  esac
}

# Branch checked out in a worktree: only touch it when clean (untracked files
# are fine: they survive a fast-forward / reset).
sync_worktree() {
  local cur rel
  cur="$(git -C "$path" rev-parse HEAD)"
  rel="$(relation "$cur")"
  [ "$rel" = same ] && return
  if [ "$rel" = ahead ]; then
    warn "Worktree has $(local_only "$cur") commit(s) on top of the PR head: kept"
    return
  fi
  if [ -n "$(git -C "$path" status --porcelain --untracked-files=no)" ]; then
    warn "Worktree has uncommitted changes and is not on the PR head ($(short "$pr_head")): left as is"
    return
  fi
  if [ "$rel" = behind ]; then
    if git -C "$path" merge -q --ff-only "$pr_head"; then
      ok "Worktree fast-forwarded to the PR head ($(short "$pr_head"))"
    else
      warn "Cannot fast-forward the worktree to the PR head: left as is"
    fi
    return
  fi
  warn "Worktree ($(short "$cur")) has diverged from the PR head ($(short "$pr_head")): force-pushed / rebased?"
  if confirm "Reset the worktree to the PR head?" y; then
    git -C "$path" reset -q --hard "$pr_head" || fail "git reset failed in $path"
    ok "Worktree reset to the PR head (was $(short "$cur"))"
  else
    warn "Reviewing the worktree as is"
  fi
}

path="$(worktree_of "$branch")"
main_wt="$(git worktree list --porcelain | awk '/^worktree / { print substr($0, 10); exit }')"
[ "$path" != "$main_wt" ] || [ -z "$path" ] ||
  fail "$branch is checked out in the main checkout $main_wt: switch it to another branch first"
if [ -n "$path" ]; then
  sync_worktree
elif git show-ref -q --verify "refs/heads/$branch"; then
  sync_branch
fi

# --- 4. create (or reopen) + switch -----------------------------------------
prefill=""
if [ -n "$path" ]; then
  # Already being reviewed: reopen it, without sending the prompt again.
  echo "Worktree already exists: $path"
  workmux open "$(basename "$path")" || fail "workmux open failed"
else
  prompt="You are in a git worktree checked out on PR #$number ($url): \"$title\".
Review it locally:
1. Read the PR description and the diff against its base branch (gh pr view, gh pr diff).
2. If it is a dependency bump (Renovate): check the changelog / release notes between the old and new versions for breaking changes, and find where this repo uses the affected APIs, config or images.
3. Otherwise: code review — correctness, edge cases, tests, consistency with the rest of the repo.
4. Run the repo's build, lint and tests if you can work out how (devenv, Makefile, package scripts, CI workflows...).
5. Report a verdict (looks good / needs changes / blocked) with findings ranked by severity.
Do NOT push, comment, approve or merge on GitHub: report back here only."
  # Asked now that the PR is known. No: same Pi profile, but idle, with the
  # prompt waiting in its input (pasted once the session exists, below).
  prompt_args=(-p "$prompt")
  if ! confirm $'\nStart the review agent now? (no: prompt pre-filled in Pi, not sent)' y; then
    prompt_args=()
    prefill="$prompt"
  fi
  # -b: switch ourselves (popup client), whatever workmux's own logic does.
  workmux add -b -a "$PROFILE" "${prompt_args[@]}" --pr "$url" || fail "workmux add failed"
  path="$(worktree_of "$branch")"
  [ -n "$path" ] || fail "Worktree created, but not found for branch $branch"
fi

session="$(tmux list-sessions -F '#{session_path}'$'\t''#{session_name}' \
  | awk -F'\t' -v p="$path" '!found && $1 == p { print $2; found = 1 }')"
[ -n "$session" ] || fail "No tmux session found for $path"

[ -z "$prefill" ] || prefill_pi "$session" "$prefill"

# --- 5. tuicr-pr window ------------------------------------------------------
# Typed into a shell (like workmux pane commands): quitting tuicr leaves a
# normal shell in the worktree instead of closing the window.
tuicr_win="$(tmux list-windows -t "=$session" -F '#{window_id}'$'\t''#{window_name}' \
  | awk -F'\t' '!found && $2 == "tuicr-pr" { print $1; found = 1 }')"
if [ -z "$tuicr_win" ]; then
  # Trailing colon: next free index in the session, i.e. after tuicr.
  tuicr_win="$(tmux new-window -d -P -F '#{window_id}' -t "=$session:" -n tuicr-pr -c "$path")" ||
    fail "Cannot create the tuicr-pr window"
  tmux send-keys -t "$tuicr_win" "tuicr pr --no-update-check $url" Enter
fi
tmux select-window -t "$tuicr_win"

if [ -n "$warned" ]; then
  read -rp $'\nPress Enter to continue ' _ || true
fi

# Exact match (=name): workmux session names start with an icon + space.
tmux switch-client -t "=$session"
