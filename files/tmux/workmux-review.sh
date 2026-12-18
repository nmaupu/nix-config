# Check out a GitHub PR in a workmux worktree to review it, then switch to it.
# Usage: tmux-workmux-review (run in a popup from the prefix X menu)
#
#   1. PR:   fzf list of the open PRs assigned to me or waiting for my review
#            (gh search). Typing/pasting a PR URL in the query uses it instead.
#   2. repo: the local clone of the PR's repo, in ~/work/perso/* or
#            ~/work/pro/bereal/* (matched on the origin remote, no cloning).
#   3. workmux add --pr with the $PROFILE Pi profile and a review prompt,
#      or, if the PR already has a worktree, reopen it (no new prompt).
#      Then switch to its session.
#   4. tuicr: add a `tuicr` window (after emacs, term, pi) with the PR diff
#      in tuicr, and focus it. Reopening reuses the window if still there.
#
# Esc cancels. Errors keep the popup open.
# gh is not pinned: the one on PATH carries the user's auth (keyring).

PROFILE="opus"

red=$'\033[31m' bold=$'\033[1m' reset=$'\033[0m'

fail() {
  printf '\n%s✗ %s%s\n\n%s' "$red" "$*" "$reset" 'Press Enter to close'
  read -r _ || true
  exit 1
}

# path<TAB>owner/repo (lowercase), one line per git repo with a GitHub origin
list_repos() {
  local dir repo url
  for dir in "$HOME/work/perso" "$HOME/work/pro/bereal"; do
    for repo in "$dir"/*/; do
      repo="${repo%/}"
      [[ "$repo" == *__worktrees ]] && continue
      [ -e "$repo/.git" ] || continue
      url="$(git -C "$repo" remote get-url origin 2>/dev/null)" || continue
      # git@github.com:o/r.git, https://github.com/o/r, ssh://git@github.com/o/r
      [[ "$url" == *github.com[/:]* ]] || continue
      url="${url#*github.com[/:]}"
      url="${url%/}"
      url="${url%.git}"
      printf '%s\t%s\n' "$repo" "${url,,}"
    done
  done
}

# One TSV line per open PR waiting on me: repo, #number, title, author, url
list_prs() {
  local q
  for q in --assignee --review-requested; do
    gh search prs --state open "$q" @me --limit 100 \
      --json number,title,url,repository,author,isDraft
  done | jq -rs '
    add | unique_by(.url) | sort_by(.repository.nameWithOwner, .number)
    | .[]
    | [ .repository.name,
        "#\(.number)",
        ((if .isDraft then "[draft] " else "" end) + .title),
        "(\(.author.login | sub("\\[bot\\]$"; "")))",
        .url ]
    | @tsv'
}

pr_url_re='^https://github\.com/([^/]+/[^/]+)/pull/([0-9]+)'

# awk filters below read their whole input (no `exit`): an early exit would
# SIGPIPE the producer, and pipefail + errexit would then kill the script.

# --- 1. PR -------------------------------------------------------------------
printf 'Fetching PRs waiting for me…\n'
prs="$(list_prs)" || fail "gh search prs failed (gh auth status?)"

# --print-query: line 1 = query, line 2 = selection (absent when nothing matches)
set +e
out="$(printf '%s' "$prs" | fzf --reverse --print-query \
  --delimiter=$'\t' --with-nth=1..4 \
  --header 'Enter: review the selected PR, or the PR URL pasted in the query' \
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
[ -n "$repo" ] || fail "No local clone of $slug in ~/work/perso or ~/work/pro/bereal: clone it first"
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

# --- 3. create (or reopen) + switch -----------------------------------------
path="$(worktree_of "$branch")"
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
  # -b: switch ourselves (popup client), whatever workmux's own logic does.
  workmux add -b -a "$PROFILE" -p "$prompt" --pr "$url" || fail "workmux add failed"
  path="$(worktree_of "$branch")"
  [ -n "$path" ] || fail "Worktree created, but not found for branch $branch"
fi

session="$(tmux list-sessions -F '#{session_path}'$'\t''#{session_name}' \
  | awk -F'\t' -v p="$path" '!found && $1 == p { print $2; found = 1 }')"
[ -n "$session" ] || fail "No tmux session found for $path"

# --- 4. tuicr window ---------------------------------------------------------
# Typed into a shell (like workmux pane commands): quitting tuicr leaves a
# normal shell in the worktree instead of closing the window.
tuicr_win="$(tmux list-windows -t "=$session" -F '#{window_id}'$'\t''#{window_name}' \
  | awk -F'\t' '!found && $2 == "tuicr" { print $1; found = 1 }')"
if [ -z "$tuicr_win" ]; then
  # Trailing colon: next free index in the session, i.e. after pi.
  tuicr_win="$(tmux new-window -d -P -F '#{window_id}' -t "=$session:" -n tuicr -c "$path")" ||
    fail "Cannot create the tuicr window"
  tmux send-keys -t "$tuicr_win" "tuicr pr --no-update-check $url" Enter
fi
tmux select-window -t "$tuicr_win"

# Exact match (=name): workmux session names start with an icon + space.
tmux switch-client -t "=$session"
