# Create a workmux worktree in a repo picked with fzf, then switch to it.
# Usage: tmux-workmux-new (run in a popup from the prefix X menu)
#
#   1. repo:    git repos in ~/work/perso/* and ~/work/pro/bereal/*
#               (bereal ones shown as bereal-<repo>, *__worktrees skipped)
#   2. profile: Pi profile (agents of the workmux config, like `wma`)
#   3. name:    worktree/branch name (empty = cancel)
#   4. workmux add, based on the repo's default branch (origin/HEAD, else
#      main/master); local branch, no fetch. Then switch to its session.
#
# Esc at any step cancels. Errors keep the popup open.

red=$'\033[31m' bold=$'\033[1m' reset=$'\033[0m'

fail() {
  printf '\n%s✗ %s%s\n\n%s' "$red" "$*" "$reset" 'Press Enter to close'
  read -r _ || true
  exit 1
}

# label<TAB>path, one line per git repo
list_repos() {
  local spec dir prefix repo
  for spec in "$HOME/work/perso:" "$HOME/work/pro/bereal:bereal-"; do
    dir="${spec%%:*}" prefix="${spec#*:}"
    for repo in "$dir"/*/; do
      repo="${repo%/}"
      [[ "$repo" == *__worktrees ]] && continue
      [ -e "$repo/.git" ] || continue
      printf '%s%s\t%s\n' "$prefix" "${repo##*/}" "$repo"
    done
  done
}

# Default branch of a repo: origin/HEAD, else main or master.
default_branch() {
  local ref b
  if ref="$(git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
    printf '%s\n' "${ref#origin/}"
    return
  fi
  for b in main master; do
    if git -C "$1" show-ref --verify --quiet "refs/heads/$b" \
      || git -C "$1" show-ref --verify --quiet "refs/remotes/origin/$b"; then
      printf '%s\n' "$b"
      return
    fi
  done
  return 1
}

# --- 1. repo ---------------------------------------------------------------
choice="$(list_repos | fzf --reverse --delimiter=$'\t' --with-nth=1 --prompt 'repo> ')" || exit 0
label="${choice%%$'\t'*}"
repo="${choice#*$'\t'}"

# --- 2. Pi profile -----------------------------------------------------------
config="$(workmux config path)" || fail "workmux config path failed"
profile="$(yq -r '.agents | keys | .[]' "$config" \
  | fzf --reverse --header "$label" --prompt 'Pi profile> ')" || exit 0

# --- 3. name -----------------------------------------------------------------
cd "$repo" || fail "Cannot cd to $repo"
base="$(default_branch "$repo")" || fail "No default branch found in $repo (origin/HEAD, main, master)"
# Branch from the local branch when present, else from the remote one.
git show-ref --verify --quiet "refs/heads/$base" || base="origin/$base"

printf '%s%s%s  (%s, from %s)\n\n' "$bold" "$label" "$reset" "$profile" "$base"
read -rep 'worktree> ' name || exit 0
[ -n "$name" ] || exit 0

# --- 4. create + switch ------------------------------------------------------
# -b: switch ourselves (popup client), whatever workmux's own logic does.
workmux add -b -a "$profile" --base "$base" "$name" || fail "workmux add failed"

path="$(workmux path "$name")" || fail "workmux path $name failed"
session="$(tmux list-sessions -F '#{session_path}'$'\t''#{session_name}' \
  | awk -F'\t' -v p="$path" '$1 == p { print $2; exit }')"
[ -n "$session" ] || fail "Worktree created, but no tmux session found for $path"
# Exact match (=name): workmux session names start with an icon + space.
tmux switch-client -t "=$session"
