# Pick any workmux worktree of the known repos and open it.
# Usage: tmux-workmux-open (run in a popup from the prefix X menu)
#
#   1. worktree: every workmux worktree of known_repos (workmux-repos.sh):
#                from `git worktree list`, kept only when under
#                <repo>__worktrees/ (where workmux creates them; skips main
#                checkouts and hand-made worktrees like backend-go-nix).
#                Works even when no tmux session is open yet.
#                ● = a tmux session is already open for it (legend in the
#                popup title, tmux.conf).
#   2. workmux open -s -c from its repo: switches to the existing session, or
#      opens one, with pi resuming its latest conversation.
#      -s: worktrees opened in window mode once keep mode=window in their
#      git metadata, which the config's `windows:` (session-only) rejects;
#      -s opens them as a session and stores that mode.
#
# Esc cancels. Errors keep the popup open.

red=$'\033[31m' reset=$'\033[0m'

fail() {
  printf '\n%s✗ %s%s\n\n%s' "$red" "$*" "$reset" 'Press Enter to close'
  read -r _ || true
  exit 1
}

# path<TAB>branch for each worktree of a repo under <repo>__worktrees/
# (prunable entries, i.e. deleted directories, are skipped).
workmux_worktrees() {
  local out
  out="$(git -C "$1" worktree list --porcelain 2>/dev/null)" || return 0
  awk -v dir="$1__worktrees/" '
    function flush() {
      if (wt != "" && index(wt, dir) == 1 && !skip) print wt "\t" br
      wt = ""
    }
    /^worktree / { flush(); wt = substr($0, 10); br = "(detached)"; skip = 0 }
    /^branch /   { br = substr($0, 8); sub(/^refs\/heads\//, "", br) }
    /^(bare|prunable)/ { skip = 1 }
    END { flush() }' <<<"$out"
}

# display<TAB>repo path<TAB>worktree name, one line per worktree
list_worktrees() {
  local sessions label repo wt branch name mark
  sessions="$(tmux list-sessions -F '#{session_path}' 2>/dev/null || true)"
  while IFS=$'\t' read -r label repo; do
    while IFS=$'\t' read -r wt branch; do
      name="${wt##*/}"
      mark=' '
      grep -qxF -- "$wt" <<<"$sessions" && mark='●'
      printf '%s %-20s %-36s %s\t%s\t%s\n' "$mark" "$label" "$name" "$branch" "$repo" "$name"
    done < <(workmux_worktrees "$repo")
  done < <(known_repos)
}

# --- 1. worktree -------------------------------------------------------------
worktrees="$(list_worktrees)"
[ -n "$worktrees" ] || fail "No worktree found in the known repos"

choice="$(printf '%s\n' "$worktrees" | fzf --reverse \
  --delimiter=$'\t' --with-nth=1 \
  --prompt 'worktree> ')" || exit 0
IFS=$'\t' read -r _ repo name <<<"$choice"

# --- 2. open -----------------------------------------------------------------
cd "$repo" || fail "Cannot cd to $repo"
workmux open -s -c "$name" || fail "workmux open -s -c $name failed"
