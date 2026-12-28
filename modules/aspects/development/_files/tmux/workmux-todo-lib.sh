# Shared by workmux-todo and workmux-finish (prepended to them in tmux.nix):
# link between a workmux worktree and the ~/org/TODO.org task it was started
# from (see workmux-todo.sh and misc/todo-agent.el in the doom config).
#
# The link lives in the worktree's private git dir (gone with the worktree,
# never tracked): line 1 = org :ID: of the task, line 2 = its title.

todo_link_path() { # todo_link_path <worktree-dir>
  printf '%s/workmux-todo\n' "$(git -C "$1" rev-parse --path-format=absolute --git-dir)"
}

todo_link_write() { # todo_link_write <worktree-dir> <id> <title>
  local f
  f="$(todo_link_path "$1")" || return 1
  printf '%s\n%s\n' "$2" "$3" >"$f"
}

# Sets todo_id and todo_title; returns 1 (both empty) without a link.
# shellcheck disable=SC2034 # globals for the caller
todo_link_read() { # todo_link_read <worktree-dir>
  local f
  todo_id="" todo_title=""
  f="$(todo_link_path "$1" 2>/dev/null)" || return 1
  [ -f "$f" ] || return 1
  {
    IFS= read -r todo_id || true
    IFS= read -r todo_title || true
  } <"$f"
  [ -n "$todo_id" ]
}

# Calls a misc/todo-agent.el function on the Emacs daemon with string
# arguments; prints its string result without the quotes. Returns 1 if the
# daemon is unreachable, 2 if the Lisp call failed (e.g. todo-agent.el not
# loaded yet in the daemon), the error message being printed instead of the
# result.
todo_emacs() { # todo_emacs <lisp-function> <arg>...
  local out form="($1" a
  shift
  for a in "$@"; do form+=" $(todo_lisp_str "$a")"; done
  form+=")"
  if ! out="$(emacsclient --eval "$form" 2>&1)"; then
    case "$out" in
      *'*ERROR*'*)
        printf '%s\n' "${out#*\*ERROR\*: }"
        return 2
        ;;
    esac
    return 1
  fi
  out="$(tail -n1 <<<"$out")"
  out="${out#\"}"
  printf '%s\n' "${out%\"}"
}

# Emacs Lisp string literal for <s> (quoted, \ and " escaped).
todo_lisp_str() { # todo_lisp_str <s>
  local s="${1//\\/\\\\}"
  printf '"%s"' "${s//\"/\\\"}"
}

# Warning for a failed todo_emacs (rc 1 or 2, its output) about todo_title.
todo_emacs_warn() { # todo_emacs_warn <rc> <todo_emacs output>
  if [ "$1" -eq 2 ]; then
    warn "Emacs error: $2 (mark \"$todo_title\" DONE by hand)"
  else
    warn "Emacs daemon unreachable: mark \"$todo_title\" DONE by hand"
  fi
}

# After a merge: if the worktree comes from a TODO.org task, ask whether to
# mark it DONE (default No: a task may need several PRs). Uses the caller's
# ok / warn / confirm. Never fails: the cleanup must go on.
todo_offer_done() { # todo_offer_done <worktree-dir>
  local state res rc=0
  todo_link_read "$1" || return 0
  state="$(todo_emacs my/todo-agent-state-by-id "$todo_id")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    todo_emacs_warn "$rc" "$state"
    return 0
  fi
  case "$state" in
    DONE | KILL) return 0 ;;
    ARCHIVED)
      ok "\"$todo_title\" already archived"
      return 0
      ;;
    MISSING)
      warn "Task \"$todo_title\" not found in TODO.org"
      return 0
      ;;
  esac
  confirm "Mark \"$todo_title\" DONE?" || return 0
  res="$(todo_emacs my/todo-agent-mark-done-by-id "$todo_id")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    todo_emacs_warn "$rc" "$res"
  elif [ "$res" = "done" ]; then
    ok "Marked \"$todo_title\" DONE"
  else
    warn "Could not mark \"$todo_title\" DONE ($res)"
  fi
  return 0
}

# After merging someone else's PR (reviewed, see workmux-review): log it in
# TODO.org as a DONE entry stamped today, through the Emacs daemon
# (my/todo-agent-log-review, misc/todo-agent.el in the doom config).
# Uses the caller's ok / warn. Never fails: the cleanup must go on.
todo_log_review() { # todo_log_review <owner/repo> <number> <title> <url>
  local entry="Review PR $1#$2: $3 ($4)" res rc=0
  res="$(todo_emacs my/todo-agent-log-review "$@")" || rc=$?
  if [ "$rc" -eq 2 ]; then
    warn "Emacs error: $res (add \"$entry\" to TODO.org by hand)"
  elif [ "$rc" -ne 0 ]; then
    warn "Emacs daemon unreachable: add \"$entry\" to TODO.org by hand"
  elif [ "$res" = added ]; then
    ok "Added to TODO.org (DONE): $entry"
  elif [ "$res" = already ]; then
    ok "PR #$2 already in TODO.org"
  else
    warn "Could not add \"$entry\" to TODO.org ($res)"
  fi
  return 0
}
