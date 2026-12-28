# Start a Pi agent on a ~/org/TODO.org task in a background workmux worktree.
# Called by `my/todo-agent-send' (SPC n O, misc/todo-agent.el in the doom
# config); usable by hand too.
#
#   workmux-todo repos      label<TAB>path of the known repos (known_repos)
#   workmux-todo profiles   Pi profiles (agents of the workmux config)
#   workmux-todo start --repo <path> --profile <p> --name <n>
#                      --prompt-file <f> --task-id <id> --task-title <t>
#       workmux add -b from the repo's default branch (local branch, else
#       origin/<base>), with <f> as the agent prompt, then link the worktree
#       to the task (workmux-todo-lib.sh) so prefix X merge / approve-merge /
#       local can offer to mark it DONE. Never switches the tmux client.
#       Starts a tmux server (throwaway session) when none runs: workmux needs
#       one. Prints the worktree path last; non-zero + "workmux-todo: ..." on
#       stderr on failure.

die() {
  printf 'workmux-todo: %s\n' "$*" >&2
  exit 1
}

bootstrap="workmux-todo-bootstrap"

cmd_start() {
  local repo="" profile="" name="" prompt="" id="" title="" base path rc
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "missing value for $1"
    case "$1" in
      --repo) repo="$2" ;;
      --profile) profile="$2" ;;
      --name) name="$2" ;;
      --prompt-file) prompt="$2" ;;
      --task-id) id="$2" ;;
      --task-title) title="$2" ;;
      *) die "unknown option $1" ;;
    esac
    shift 2
  done
  [ -n "$repo" ] || die "missing --repo"
  [ -n "$profile" ] || die "missing --profile"
  [ -n "$name" ] || die "missing --name"
  [ -n "$prompt" ] || die "missing --prompt-file"
  [ -n "$id" ] || die "missing --task-id"
  [ -n "$title" ] || die "missing --task-title"
  [ -f "$prompt" ] || die "prompt file not found: $prompt"
  cd "$repo" || die "cannot cd to $repo"

  base="$(default_branch "$repo")" || die "no default branch in $repo (origin/HEAD, main, master)"
  git show-ref --verify --quiet "refs/heads/$base" || base="origin/$base"

  local started=""
  if ! tmux has-session 2>/dev/null; then
    tmux new-session -d -s "$bootstrap" || die "cannot start a tmux server"
    started=1
  fi
  rc=0
  workmux add -b -a "$profile" --base "$base" -P "$prompt" "$name" >&2 || rc=$?
  [ -z "$started" ] || tmux kill-session -t "=$bootstrap" 2>/dev/null || true
  [ "$rc" -eq 0 ] || die "workmux add $name failed in $repo"

  path="$(workmux path "$name")" || die "workmux path $name failed"
  todo_link_write "$path" "$id" "$title" || die "cannot link $path to the task"
  printf '%s\n' "$path"
}

case "${1:-}" in
  repos) known_repos ;;
  profiles)
    config="$(workmux config path)" || die "workmux config path failed"
    yq -r '.agents | keys | .[]' "$config"
    ;;
  start)
    shift
    cmd_start "$@"
    ;;
  *) die "usage: workmux-todo repos | profiles | start --repo ... (see header)" ;;
esac
