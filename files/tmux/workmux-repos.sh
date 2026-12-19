# Shared by the prefix X menu scripts and workmux-todo (prepended to them in
# tmux.nix).
#
# known_repos: label<TAB>path, one line per known git repo (main checkouts):
#   ~/work/perso/*        -> <repo>
#   ~/work/pro/bereal/*   -> bereal-<repo>
#   ~/.config/doom        -> doom
# *__worktrees directories are skipped.
known_repos() {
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
  if [ -e "$HOME/.config/doom/.git" ]; then
    printf '%s\t%s\n' doom "$HOME/.config/doom"
  fi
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
