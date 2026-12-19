# Shared by the prefix X menu scripts (prepended to them in tmux.nix).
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
