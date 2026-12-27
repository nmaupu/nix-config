# workmux info for one tmux session, rendered for the status bar:
#   pi 🤖 working 2m | +staged ~unstaged ↑unmerged | PR #42 open ✓
# Usage: tmux-workmux-session-info <session_name>
# Prints nothing for sessions without a workmux worktree.
#
# PR status comes from gh (workmux list skips PRs in --json mode). gh is
# slow and hits the network: it runs in the background, at most every
# $PR_TTL seconds per worktree, and the last result is cached.

# jq programs are single-quoted on purpose: $vars in them are jq variables
# (SC2016 is excluded in modules/den/aspects/development/tmux.nix).

session="${1:-}"
[ -n "$session" ] || exit 0

PR_TTL=60
grey="#[fg=colour245]"
green="#[fg=colour076]"
yellow="#[fg=colour220]"
blue="#[fg=colour39]"
purple="#[fg=colour134]"
red="#[fg=colour160]"
reset="#[default]"

json="$(workmux status --all --git --json 2>/dev/null)" || exit 0

# One TSV line per agent of this session: workdir, kind, status, elapsed.
# Panes without a real status ("-") still give the workdir and git state.
mapfile -t agents < <(jq -r --arg s "$session" '
  .agents[] | select(.session == $s)
  | [.workdir, .agent_kind, .status, (.elapsed_secs // "" | tostring)]
  | @tsv' <<<"$json")
[ "${#agents[@]}" -gt 0 ] || exit 0

workdir="${agents[0]%%$'\t'*}"

human() {
  local s="$1"
  if [ "$s" -lt 60 ]; then printf '%ds' "$s"
  elif [ "$s" -lt 3600 ]; then printf '%dm' $((s / 60))
  else printf '%dh%02dm' $((s / 3600)) $((s % 3600 / 60))
  fi
}

# --- agents ---------------------------------------------------------------
parts=()
for line in "${agents[@]}"; do
  IFS=$'\t' read -r _ kind status elapsed <<<"$line"
  case "$status" in
    working) icon="🤖" color="$blue" ;;
    waiting) icon="💬" color="${yellow}#[bold]" ;;
    done) icon="✅" color="$green" ;;
    *) continue ;;
  esac
  txt="${color}${kind} ${icon} ${status}"
  [ -n "$elapsed" ] && txt="$txt $(human "$elapsed")"
  parts+=("${txt}${reset}")
done

# --- git state of the worktree --------------------------------------------
git="$(jq -r --arg s "$session" --arg g "$green" --arg y "$yellow" --arg b "$blue" --arg n "$grey" --arg r "$reset" '
  first(.agents[] | select(.session == $s) | .git // empty)
  | [ (if .has_staged then "\($g)+staged" else empty end),
      (if .has_unstaged then "\($y)~unstaged" else empty end),
      (if .has_unmerged_commits then "\($b)↑unmerged" else empty end) ]
  | if length == 0 then "\($n)clean\($r)" else (join(" ") + $r) end' <<<"$json")"
[ -n "$git" ] && parts+=("$git")

# --- pull request (cached, refreshed in the background) -------------------
cache_dir="${XDG_RUNTIME_DIR:-/tmp}/tmux-workmux-pr"
cache="$cache_dir/$(printf '%s' "$workdir" | tr '/ ' '__')"
mkdir -p "$cache_dir"

now="$(date +%s)"
mtime="$(stat -c %Y "$cache" 2>/dev/null || echo 0)"
if [ $((now - mtime)) -ge "$PR_TTL" ] && command -v gh >/dev/null; then
  # Touch first: the next refreshes (every status-interval) don't respawn gh.
  touch "$cache"
  (
    cd "$workdir" || exit 0
    pr="$(gh pr view --json number,state,isDraft,statusCheckRollup --jq '
      def checks:
        [.statusCheckRollup[]? | (.conclusion // .state // "") as $c | .status as $st
         | if ($c | IN("FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED")) then "fail"
           elif ($c == "" or $c == "PENDING" or $c == "EXPECTED" or ($st != null and $st != "COMPLETED")) then "pending"
           else "ok" end]
        | if length == 0 then ""
          elif any(. == "fail") then " ✗"
          elif any(. == "pending") then " …"
          else " ✓" end;
      "\(.number)\t\(if .isDraft then "draft" else (.state | ascii_downcase) end)\t\(checks)"
    ' 2>/dev/null)" || pr=""
    printf '%s' "$pr" >"$cache.tmp" && mv "$cache.tmp" "$cache"
  ) >/dev/null 2>&1 &
fi

if [ -s "$cache" ]; then
  IFS=$'\t' read -r number state checks <"$cache" || true
  case "$state" in
    open) color="$green" ;;
    merged) color="$purple" ;;
    closed) color="$red" ;;
    *) color="$grey" ;;
  esac
  parts+=("${color}PR #${number} ${state}${checks}${reset}")
fi

# --- render ----------------------------------------------------------------
out=""
for p in "${parts[@]}"; do
  out="${out:+$out | }$p"
done
printf '%s ' "$out"
