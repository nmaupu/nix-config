#!/usr/bin/env bash
# Literal $ and quotes in test data on purpose; todo_* come from the sourced lib.
# shellcheck disable=SC2016,SC2089,SC2090,SC2154 source-path=SCRIPTDIR/..
# Tests for the workmux-todo / tmux-workmux-review helpers and their shared
# libs (no dependencies besides git, jq, awk).
# Usage: bash modules/den/aspects/development/_files/tmux/tests/run-tests.sh
#
# Scripts are assembled like modules/den/aspects/development/tmux.nix does (libs prepended),
# with stubs for tmux / workmux / emacsclient / gh / fzf first on PATH. Each stub logs
# its argv to $LOG.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$here/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export LOG="$tmp/log"
bin="$tmp/bin"
mkdir -p "$bin"
export PATH="$bin:$PATH"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# --- assembled scripts -------------------------------------------------------
build() { # build <out> <file>... : bash script = libs + script, like nix
  local out="$1"
  shift
  {
    printf '#!/usr/bin/env bash\nset -euo pipefail\n'
    cat "$@"
  } >"$out"
  chmod +x "$out"
}
build "$bin/workmux-todo" "$src/workmux-repos.sh" "$src/workmux-todo-lib.sh" "$src/workmux-todo.sh"
build "$bin/tmux-workmux-review" "$src/workmux-repos.sh" "$src/workmux-review.sh"
build "$bin/tmux-workmux-finish" "$src/workmux-todo-lib.sh" "$src/workmux-finish.sh"
build "$bin/workmux-tuicr" "$src/workmux-tuicr.sh"

# --- stubs -------------------------------------------------------------------
cat >"$bin/tmux" <<'EOF'
#!/usr/bin/env bash
echo "tmux $*" >>"$LOG"
case "${1:-}" in
  has-session) exit "${TMUX_HAS_SESSION:-0}" ;;
  # one session per worktree of the current repo
  list-sessions) git worktree list --porcelain | awk '/^worktree / { print substr($0, 10) "\tsess" }' ;;
  new-window) echo @1 ;;
  # pane_id, window_name, pane_current_command, bracket_paste_flag
  list-panes) printf '%%9\tpi\tpi\t1\n' ;;
  load-buffer) cat >"$(dirname "$LOG")/tmux-buffer" ;;
esac
exit 0
EOF
cat >"$bin/workmux" <<'EOF'
#!/usr/bin/env bash
echo "workmux $*" >>"$LOG"
case "$1" in
  add)
    [ "${WORKMUX_ADD_RC:-0}" = 0 ] || { echo "workmux add failed" >&2; exit "$WORKMUX_ADD_RC"; }
    name="${!#}"
    if [[ " $* " == *" --pr "* ]]; then
      # like workmux: reuse the local PR branch as is, else create it
      if git show-ref -q --verify refs/heads/feat; then
        git worktree add -q "${PWD}__worktrees/feat" feat >/dev/null 2>&1
      else
        git worktree add -q -b feat "${PWD}__worktrees/feat" FETCH_HEAD >/dev/null 2>&1
      fi
    else
      git worktree add -q -b "$name" "${PWD}__worktrees/$name" >/dev/null 2>&1
    fi
    ;;
  path) echo "${PWD}__worktrees/$2" ;;
  config) echo "$WM_CONFIG" ;;
esac
EOF
cat >"$bin/emacsclient" <<'EOF'
#!/usr/bin/env bash
echo "emacsclient $*" >>"$LOG"
[ -z "${EMACS_ERR:-}" ] || echo "$EMACS_ERR" >&2
if [ -n "${EMACS_OUT_FILE:-}" ]; then
  # successive outputs, one line per call
  head -n1 "$EMACS_OUT_FILE"
  sed -i 1d "$EMACS_OUT_FILE"
else
  printf '%s\n' "${EMACS_OUT:-}"
fi
exit "${EMACS_RC:-0}"
EOF
cat >"$bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "gh $*" >>"$LOG"
case "$1 $2" in
  "search prs")
    [ "${GH_SEARCH_RC:-0}" = 0 ] || exit "$GH_SEARCH_RC"
    printf '%s\n' "${GH_SEARCH_JSON:-[]}"
    ;;
  "api user") echo me ;;
  "pr view")
    if [[ " $* " == *" --json number,"* ]]; then
      # workmux-finish load_pr: number state head base url author title
      printf '7\t%s\t%s\tmain\thttps://github.com/o/r/pull/7\t%s\tMy PR\n' \
        "${GH_PR_STATE:-MERGED}" "$(git rev-parse HEAD)" "${GH_PR_AUTHOR:-alice}"
    else
      # PR #7 of o/r: same-repo branch feat (fields of the --jq filter)
      printf 'OPEN\tfeat\tfalse\to\tMy PR\n'
    fi
    ;;
esac
EOF
cat >"$bin/fzf" <<'EOF'
#!/usr/bin/env bash
echo "fzf $*" >>"$LOG"
cat >"$(dirname "$LOG")/fzf-in"
# --print-query: the PR URL typed as query, no selection
echo https://github.com/o/r/pull/7
EOF
cat >"$bin/tuicr" <<'EOF'
#!/usr/bin/env bash
echo "tuicr $*" >>"$LOG"
# TUICR_COMMIT: commit everything before quitting (tree clean again)
if [ -n "${TUICR_COMMIT:-}" ]; then
  git add -A && git commit -q -m wip
fi
exit "${TUICR_RC:-0}"
EOF
chmod +x "$bin"/tmux "$bin"/workmux "$bin"/emacsclient "$bin"/gh "$bin"/fzf "$bin"/tuicr

# --- fixtures ----------------------------------------------------------------
new_repo() { # new_repo <dir>: git repo on main with one commit
  git init -q -b main "$1"
  git -C "$1" commit -q --allow-empty -m init
}

reset() {
  : >"$LOG"
  unset TMUX_HAS_SESSION WORKMUX_ADD_RC EMACS_OUT EMACS_RC EMACS_ERR EMACS_OUT_FILE CONFIRM \
    GH_SEARCH_JSON GH_SEARCH_RC GH_PR_STATE GH_PR_AUTHOR TUICR_COMMIT TUICR_RC
  rm -rf "$tmp/r" "$tmp/r__worktrees" "$tmp/c" "$tmp/c__worktrees" "${tmp:?}/home" "$tmp/gh" "$tmp/run"
  new_repo "$tmp/r"
  echo "prompt" >"$tmp/prompt.md"
}

start() { # start <repo> [extra args]: workmux-todo start with the usual args
  local repo="$1"
  shift
  workmux-todo start --repo "$repo" --profile opus --name my-task \
    --prompt-file "$tmp/prompt.md" --task-id abc-123 --task-title 'Fix "x" $HOME' "$@"
}

# --- assertions --------------------------------------------------------------
failures=0
current=""
# Tests run in a subshell where errexit is off (if context): exit on failure.
fail_test() {
  echo "  $current: $*" >&2
  exit 1
}
assert_eq() { [ "$1" = "$2" ] || fail_test "expected [$2], got [$1]"; }
assert_log() { grep -qF -- "$1" "$LOG" || fail_test "log lacks [$1]: $(cat "$LOG")"; }
assert_no_log() { ! grep -qF -- "$1" "$LOG" || fail_test "log has [$1]"; }
# no workmux call (fzf's line mentions tmux-workmux-review)
assert_no_workmux() { ! grep -q '^workmux ' "$LOG" || fail_test "workmux called: $(cat "$LOG")"; }
log_line() { grep -nF -- "$1" "$LOG" | head -1 | cut -d: -f1; }

# --- tests: link + emacs lib ---------------------------------------------------
# shellcheck source=workmux-todo-lib.sh
source "$src/workmux-todo-lib.sh"

test_link_roundtrip() {
  local wt="$tmp/r__worktrees/w"
  git -C "$tmp/r" worktree add -q -b w "$wt"
  todo_link_write "$wt" abc-123 'Fix "x" $HOME'
  todo_link_read "$wt"
  assert_eq "$todo_id" abc-123
  assert_eq "$todo_title" 'Fix "x" $HOME'
  assert_eq "$(todo_link_path "$wt")" "$tmp/r/.git/worktrees/w/workmux-todo"
  [ ! -e "$wt/workmux-todo" ] || fail_test "link file inside the worktree"
  if todo_link_read "$tmp/r"; then fail_test "main checkout has no link"; fi
  assert_eq "$todo_id" ""
}

test_todo_emacs_strips_quotes() {
  EMACS_OUT='"STRT"'
  export EMACS_OUT
  assert_eq "$(todo_emacs my/todo-agent-state-by-id abc-123)" STRT
  assert_log 'emacsclient --eval (my/todo-agent-state-by-id "abc-123")'
}

# --- tests: todo_offer_done ----------------------------------------------------
# Stand-ins for workmux-finish's helpers: log, confirm answers $CONFIRM.
ok() { echo "ok $*" >>"$LOG"; }
warn() { echo "warn $*" >>"$LOG"; }
confirm() {
  echo "confirm $1" >>"$LOG"
  [ "${CONFIRM:-n}" = y ]
}

linked_worktree() { # linked_worktree <title>: worktree linked to task abc-123
  local wt="$tmp/r__worktrees/w"
  git -C "$tmp/r" worktree add -q -b w "$wt"
  todo_link_write "$wt" abc-123 "$1"
  printf '%s\n' "$wt"
}

emacs_answers() { # emacs_answers <line>...: successive emacsclient outputs
  export EMACS_OUT_FILE="$tmp/emacs-out"
  printf '%s\n' "$@" >"$EMACS_OUT_FILE"
}

test_offer_done_no_link() {
  todo_offer_done "$tmp/r"
  assert_eq "$(cat "$LOG")" ""
}

test_offer_done_yes() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"STRT"' '"done"'
  CONFIRM=y todo_offer_done "$wt"
  assert_log 'confirm Mark "My task" DONE?'
  assert_log 'emacsclient --eval (my/todo-agent-mark-done-by-id "abc-123")'
  assert_log 'ok Marked "My task" DONE'
}

test_offer_done_no() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"TODO"' '"done"'
  CONFIRM=n todo_offer_done "$wt"
  assert_log 'confirm Mark "My task" DONE?'
  assert_no_log 'my/todo-agent-mark-done-by-id'
}

test_offer_done_already_done() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"DONE"'
  CONFIRM=y todo_offer_done "$wt"
  assert_no_log 'confirm'
  assert_no_log 'my/todo-agent-mark-done-by-id'
}

test_offer_done_archived() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"ARCHIVED"'
  CONFIRM=y todo_offer_done "$wt"
  assert_log 'ok "My task" already archived'
  assert_no_log 'confirm'
}

test_offer_done_missing() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"MISSING"'
  CONFIRM=y todo_offer_done "$wt"
  assert_log 'warn Task "My task" not found in TODO.org'
  assert_no_log 'confirm'
}

test_offer_done_mark_fails() {
  local wt
  wt="$(linked_worktree "My task")"
  emacs_answers '"STRT"' '"conflict"'
  CONFIRM=y todo_offer_done "$wt"
  assert_log 'warn Could not mark "My task" DONE (conflict)'
}

test_offer_done_daemon_down() {
  local wt rc=0
  wt="$(linked_worktree "My task")"
  export EMACS_RC=1
  CONFIRM=y todo_offer_done "$wt" || rc=$?
  assert_eq "$rc" 0
  assert_log 'warn Emacs daemon unreachable: mark "My task" DONE by hand'
  assert_no_log 'confirm'
}

test_offer_done_emacs_error() {
  local wt
  wt="$(linked_worktree "My task")"
  export EMACS_RC=1 EMACS_ERR="*ERROR*: Symbol's function definition is void: my/todo-agent-state-by-id"
  CONFIRM=y todo_offer_done "$wt"
  assert_log "warn Emacs error: Symbol's function definition is void: my/todo-agent-state-by-id (mark \"My task\" DONE by hand)"
  assert_no_log 'unreachable'
}

test_offer_done_title_special_chars() {
  local wt
  wt="$(linked_worktree 'a "b" $c `d`')"
  emacs_answers '"TODO"'
  CONFIRM=n todo_offer_done "$wt"
  assert_log 'confirm Mark "a "b" $c `d`" DONE?'
}

# --- tests: todo_log_review ---------------------------------------------------
test_lisp_str_escapes() {
  assert_eq "$(todo_lisp_str 'a "b" \c $d')" '"a \"b\" \\c $d"'
}

test_log_review_added() {
  EMACS_OUT='"added"'
  export EMACS_OUT
  todo_log_review o/r 7 'Bump "x" \y' https://github.com/o/r/pull/7
  assert_log 'emacsclient --eval (my/todo-agent-log-review "o/r" "7" "Bump \"x\" \\y" "https://github.com/o/r/pull/7")'
  assert_log 'ok Added to TODO.org (DONE): Review PR o/r#7: Bump "x" \y (https://github.com/o/r/pull/7)'
}

test_log_review_already() {
  EMACS_OUT='"already"'
  export EMACS_OUT
  todo_log_review o/r 7 t https://github.com/o/r/pull/7
  assert_log 'ok PR #7 already in TODO.org'
}

test_log_review_conflict() {
  EMACS_OUT='"conflict"'
  export EMACS_OUT
  todo_log_review o/r 7 t https://github.com/o/r/pull/7
  assert_log 'warn Could not add "Review PR o/r#7: t (https://github.com/o/r/pull/7)" to TODO.org (conflict)'
}

test_log_review_daemon_down() {
  local rc=0
  export EMACS_RC=1
  todo_log_review o/r 7 t https://github.com/o/r/pull/7 || rc=$?
  assert_eq "$rc" 0
  assert_log 'warn Emacs daemon unreachable: add "Review PR o/r#7: t (https://github.com/o/r/pull/7)" to TODO.org by hand'
}

test_log_review_emacs_error() {
  export EMACS_RC=1 EMACS_ERR="*ERROR*: Symbol's function definition is void: my/todo-agent--todo-file"
  todo_log_review o/r 7 t https://github.com/o/r/pull/7
  assert_log "warn Emacs error: Symbol's function definition is void: my/todo-agent--todo-file (add"
}

# --- tests: workmux-todo -------------------------------------------------------
test_start_calls_workmux() {
  local out
  out="$(cd /; start "$tmp/r")"
  assert_log "workmux add -b -a opus --base main -P $tmp/prompt.md my-task"
  assert_eq "$(tail -n1 <<<"$out")" "$tmp/r__worktrees/my-task"
  assert_eq "$(cat "$tmp/r/.git/worktrees/my-task/workmux-todo")" "abc-123
Fix \"x\" \$HOME"
  assert_no_log "new-session"
}

test_start_base_falls_back_to_origin() {
  git clone -q "$tmp/r" "$tmp/c"
  git -C "$tmp/c" checkout -q -b other
  git -C "$tmp/c" branch -q -D main
  start "$tmp/c" >/dev/null
  assert_log "--base origin/main"
}

test_start_bootstraps_tmux_server() {
  export TMUX_HAS_SESSION=1
  start "$tmp/r" >/dev/null
  local n a k
  n="$(log_line "tmux new-session -d -s workmux-todo-bootstrap")"
  a="$(log_line "workmux add")"
  k="$(log_line "tmux kill-session -t =workmux-todo-bootstrap")"
  [ -n "$n" ] && [ -n "$a" ] && [ -n "$k" ] || fail_test "missing calls: $(cat "$LOG")"
  [ "$n" -lt "$a" ] && [ "$a" -lt "$k" ] || fail_test "wrong order: $(cat "$LOG")"
}

test_start_workmux_failure() {
  export TMUX_HAS_SESSION=1 WORKMUX_ADD_RC=1
  if start "$tmp/r" >/dev/null 2>"$tmp/err"; then fail_test "should fail"; fi
  [ ! -e "$tmp/r/.git/worktrees/my-task/workmux-todo" ] || fail_test "link written"
  assert_log "tmux kill-session -t =workmux-todo-bootstrap"
  grep -q '^workmux-todo: ' "$tmp/err" || fail_test "stderr: $(cat "$tmp/err")"
}

test_start_missing_arg() {
  if workmux-todo start --repo "$tmp/r" --profile opus --name n \
    --prompt-file "$tmp/prompt.md" --task-title t >/dev/null 2>"$tmp/err"; then
    fail_test "should fail"
  fi
  grep -q '^workmux-todo: ' "$tmp/err" || fail_test "stderr: $(cat "$tmp/err")"
  assert_no_log "workmux add"
}

test_profiles() {
  export WM_CONFIG="$tmp/wm.yaml"
  printf 'agent: pi\nagents:\n  opus:\n    type: pi\n  openai:\n    type: pi\n' >"$WM_CONFIG"
  assert_eq "$(workmux-todo profiles | sort | tr '\n' ' ')" "openai opus "
}

test_repos() {
  local home="$tmp/home"
  mkdir -p "$home/work/perso/foo/.git" "$home/work/perso/foo__worktrees" "$home/work/pro/bereal/api/.git"
  assert_eq "$(HOME="$home" workmux-todo repos)" "foo	$home/work/perso/foo
bereal-api	$home/work/pro/bereal/api"
}

# --- tests: tmux-workmux-review ----------------------------------------------
# Known repo ~/work/perso/r, origin = bare repo at a github.com-like path
# (o/r), PR #7 = branch feat. v1: first PR head, also the local feat branch
# left over from a previous review.
rr="$tmp/home/work/perso/r"
wt="${rr}__worktrees/feat"
review_fixture() {
  local origin="$tmp/gh/github.com/o/r.git"
  git init -q --bare "$origin"
  new_repo "$rr"
  git -C "$rr" remote add origin "$origin"
  git -C "$rr" push -q origin main
  v1="$(pr_commit main v1)"
  git -C "$rr" branch feat "$v1"
}
pr_commit() { # pr_commit <parent> <msg>: push a new PR #7 head, print its sha
  local sha
  sha="$(git -C "$rr" commit-tree "main^{tree}" -p "$1" -m "$2")"
  git -C "$rr" push -q -f origin "$sha:refs/heads/feat" "$sha:refs/pull/7/head"
  printf '%s\n' "$sha"
}
# PR list cache under $XDG_RUNTIME_DIR (wiped by reset)
export XDG_RUNTIME_DIR="$tmp/run"
pr_cache="$tmp/run/tmux-workmux-review/prs.tsv"
# Private ignored repos file under $XDG_CONFIG_HOME (in $tmp/home, wiped by
# reset): never the user's own.
export XDG_CONFIG_HOME="$tmp/home/.config"
review() { # review [args]: tmux-workmux-review, stdin = answers to prompts
  (cd / && HOME="$tmp/home" tmux-workmux-review "$@") >"$tmp/out" 2>&1
}
searches() { grep -c '^gh search prs' "$LOG" || true; }
assert_out() { grep -qF -- "$1" "$tmp/out" || fail_test "output lacks [$1]: $(cat "$tmp/out")"; }

test_review_new_branch() {
  review_fixture
  git -C "$rr" branch -D -q feat
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "workmux add -b -a opus -p You are in a git worktree checked out on PR #7"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v1"
  # own window: the workmux `tuicr` one shows local changes
  assert_log "-n tuicr-pr -c $wt"
  assert_log "tuicr pr --no-update-check https://github.com/o/r/pull/7"
  assert_log "tmux switch-client -t =sess"
}

test_review_stale_branch_fast_forwarded() {
  review_fixture
  local v2
  v2="$(pr_commit "$v1" v2)"
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(git -C "$rr" rev-parse feat)" "$v2"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v2"
  assert_out "fast-forwarded"
}

test_review_rebased_branch_reset() {
  review_fixture
  local v2
  v2="$(pr_commit main v2-rebased)"
  review <<<"" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_out "diverged"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v2"
  assert_out "${v1:0:12}" # old tip shown, for recovery
}

test_review_rebased_branch_kept() {
  review_fixture
  pr_commit main v2-rebased >/dev/null
  review <<<"n" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v1"
  assert_log "workmux add"
}

test_review_branch_ahead_kept() {
  review_fixture
  local mine
  mine="$(git -C "$rr" commit-tree "main^{tree}" -p "$v1" -m mine)"
  git -C "$rr" branch -f feat "$mine"
  review <<<"" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$mine"
  assert_out "on top of the PR head"
}

test_review_agent_yes() {
  review_fixture
  review <<<"y" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "workmux add -b -a opus -p You are in a git worktree checked out on PR #7"
  assert_no_log "tmux paste-buffer"
}

test_review_agent_no_prefills_prompt() {
  review_fixture
  review <<<"n" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "workmux add -b -a opus --pr https://github.com/o/r/pull/7"
  assert_no_log " -p You are"
  assert_log "tmux paste-buffer -p -r -d -b workmux-review-"
  assert_log "-t %9"
  grep -qF 'checked out on PR #7 (https://github.com/o/r/pull/7): "My PR"' "$tmp/tmux-buffer" ||
    fail_test "buffer: $(cat "$tmp/tmux-buffer")"
  # pasted before leaving the popup
  [ "$(log_line 'tmux paste-buffer')" -lt "$(log_line 'tmux switch-client')" ] ||
    fail_test "paste after switch: $(cat "$LOG")"
}

test_review_existing_worktree_no_agent_question() {
  review_fixture
  git -C "$rr" worktree add -q "$wt" feat
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "workmux open feat"
  assert_no_log "tmux paste-buffer"
}

pr_json() { # pr_json <number> <author> [assignee...]: one gh search prs hit
  local n="$1" author="$2" a
  shift 2
  a="$(printf '%s\n' "$@" | jq -R 'select(. != "") | {login: .}' | jq -s .)"
  jq -n --argjson n "$n" --arg au "$author" --argjson a "$a" '{
    number: $n, title: "t\($n)", url: "https://github.com/o/r/pull/\($n)",
    repository: {name: "r", nameWithOwner: "o/r"}, author: {login: $au},
    assignees: $a, isDraft: false}'
}

test_review_list_skips_prs_assigned_to_others() {
  review_fixture
  # Renovate PRs: only the ones assigned to me (#2, #6), never unassigned (#3)
  GH_SEARCH_JSON="$(jq -s . <(pr_json 1 'renovate[bot]' other) \
    <(pr_json 2 'renovate[bot]' me) <(pr_json 3 'renovate[bot]') \
    <(pr_json 4 alice alice) <(pr_json 5 bob other me) \
    <(pr_json 6 'renovate[bot]' other me) <(pr_json 7 carol) \
    <(pr_json 8 'renovate[bot]' 'renovate[bot]'))"
  export GH_SEARCH_JSON
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(cut -f2 "$tmp/fzf-in" | tr '\n' ' ')" "#2 #4 #5 #6 #7 "
}

test_review_list_skips_ignored_repos() {
  review_fixture
  # Private list (comments, blank lines, spaces, any case, no final newline):
  # Acme/Secret and x/y are skipped; a secret of another owner stays.
  mkdir -p "$XDG_CONFIG_HOME/workmux"
  printf '# private\n\n  acme/SECRET  # too noisy\nx/y' >"$XDG_CONFIG_HOME/workmux/review-ignored-repos"
  GH_SEARCH_JSON="$(jq -s . <(pr_json 1 alice) \
    <(pr_json 2 alice | jq '.repository = {name: "secret", nameWithOwner: "Acme/Secret"}
      | .url = "https://github.com/Acme/Secret/pull/2"') \
    <(pr_json 3 alice | jq '.repository = {name: "secret", nameWithOwner: "other/secret"}
      | .url = "https://github.com/other/secret/pull/3"') \
    <(pr_json 4 alice | jq '.repository = {name: "y", nameWithOwner: "x/y"}
      | .url = "https://github.com/x/y/pull/4"'))"
  export GH_SEARCH_JSON
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(cut -f1,2 "$tmp/fzf-in" | tr '\t\n' ' ;')" "r #1;secret #3;"
}

test_review_list_no_ignored_repos_file() {
  review_fixture
  GH_SEARCH_JSON="$(jq -s . <(pr_json 1 alice))"
  export GH_SEARCH_JSON
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(cut -f2 "$tmp/fzf-in")" "#1"
}

test_review_list_cached() {
  review_fixture
  GH_SEARCH_JSON="$(jq -s . <(pr_json 1 alice))"
  export GH_SEARCH_JSON
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(searches)" 2 # --assignee + --review-requested
  assert_eq "$(cut -f2 "$pr_cache")" "#1"
  # Second run within the TTL: served from the cache, even if gh changed.
  GH_SEARCH_JSON="$(jq -s . <(pr_json 2 alice))"
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(searches)" 2
  assert_eq "$(cut -f2 "$tmp/fzf-in")" "#1"
  assert_log "min ago" # cache age in the fzf header
}

test_review_list_cache_expired() {
  review_fixture
  GH_SEARCH_JSON="$(jq -s . <(pr_json 1 alice))"
  export GH_SEARCH_JSON
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  touch -d '6 minutes ago' "$pr_cache" || fail_test "no cache"
  GH_SEARCH_JSON="$(jq -s . <(pr_json 2 alice))"
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(searches)" 4
  assert_eq "$(cut -f2 "$tmp/fzf-in")" "#2"
}

test_review_list_search_failure_not_cached() {
  review_fixture
  export GH_SEARCH_RC=1
  if review </dev/null; then fail_test "should fail"; fi
  assert_out "gh search prs failed"
  [ ! -e "$pr_cache" ] || fail_test "failed search cached"
  assert_no_workmux
}

test_review_fzf_refresh_binding() {
  review_fixture
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "ctrl-r:reload($bin/tmux-workmux-review --list-prs)"
}

test_review_fzf_open_binding() {
  review_fixture
  review </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "ctrl-o:execute-silent($bin/tmux-workmux-review --open {q} {5})"
}

# --open: no known repo needed (no fixture), nothing but tmux calls.
assert_only_tmux() { ! grep -qv '^tmux ' "$LOG" || fail_test "not only tmux: $(cat "$LOG")"; }

test_review_open_selected() {
  review --open 'foo' https://github.com/o/r/pull/7 </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "tmux run-shell -b gh pr view --web https://github.com/o/r/pull/7 "
  assert_only_tmux
}

test_review_open_query_url_wins() {
  review --open https://github.com/O/x/pull/9/files https://github.com/o/r/pull/7 </dev/null ||
    fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "tmux run-shell -b gh pr view --web https://github.com/O/x/pull/9 "
  assert_no_log "pull/7"
  assert_only_tmux
}

test_review_open_nothing() {
  review --open 'foo' '' </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "tmux display-message -d 4000 No PR selected"
  assert_no_log "run-shell"
}

test_review_list_prs_refreshes() {
  review_fixture
  mkdir -p "$(dirname "$pr_cache")"
  printf 'old\n' >"$pr_cache" # fresh, but ignored
  GH_SEARCH_JSON="$(jq -s . <(pr_json 3 alice))"
  export GH_SEARCH_JSON
  review --list-prs </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(cut -f2 "$tmp/out")" "#3"
  assert_eq "$(cut -f2 "$pr_cache")" "#3"
  assert_no_log "fzf"
  assert_no_workmux
}

test_review_list_prs_failure_keeps_cache() {
  review_fixture
  mkdir -p "$(dirname "$pr_cache")"
  printf 'o\t#1\tt\t(a)\turl\n' >"$pr_cache"
  export GH_SEARCH_RC=1
  review --list-prs </dev/null || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(cut -f2 "$tmp/out")" "#1" # last list, rather than nothing
  assert_eq "$(cut -f2 "$pr_cache")" "#1"
}

test_review_bad_arg() {
  review_fixture
  if review --no-agent </dev/null; then fail_test "should fail"; fi
  assert_no_log "workmux add"
  if review --open </dev/null; then fail_test "--open without args should fail"; fi
  assert_no_log "run-shell"
}

test_review_existing_worktree_fast_forwarded() {
  review_fixture
  git -C "$rr" worktree add -q "$wt" feat
  local v2
  v2="$(pr_commit "$v1" v2)"
  review <<<"" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log "workmux open feat"
  assert_no_log "workmux add"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v2"
}

test_review_existing_worktree_rebased_reset() {
  review_fixture
  git -C "$rr" worktree add -q "$wt" feat
  local v2
  v2="$(pr_commit main v2-rebased)"
  review <<<"y" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v2"
}

test_review_existing_worktree_dirty_untouched() {
  review_fixture
  git -C "$rr" worktree add -q "$wt" feat
  echo wip >"$wt/f" && git -C "$wt" add f
  pr_commit "$v1" v2 >/dev/null
  review <<<"" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(git -C "$wt" rev-parse HEAD)" "$v1"
  assert_out "uncommitted changes"
  assert_log "workmux open feat"
}

test_review_branch_in_main_checkout() {
  review_fixture
  git -C "$rr" checkout -q feat
  if review <<<""; then fail_test "should fail"; fi
  assert_out "main checkout"
  assert_no_workmux
}

# --- tests: tmux-workmux-finish merge ------------------------------------------
# Review worktree of PR #7 (feat), already merged on GitHub (gh stub).
finish_merge() { # finish_merge: tmux-workmux-finish merge in the worktree, answers yes
  review_fixture
  git -C "$rr" worktree add -q "$wt" feat
  (cd "$wt" && tmux-workmux-finish merge <<<"y") >"$tmp/out" 2>&1
}

test_finish_merge_logs_review() {
  export EMACS_OUT='"added"'
  finish_merge || fail_test "rc $?: $(cat "$tmp/out")"
  assert_log 'emacsclient --eval (my/todo-agent-log-review "o/r" "7" "My PR" "https://github.com/o/r/pull/7")'
  assert_out "Added to TODO.org (DONE): Review PR o/r#7: My PR"
  # before the removal, which kills the popup
  [ "$(log_line 'emacsclient')" -lt "$(log_line 'workmux remove')" ] ||
    fail_test "logged after removal: $(cat "$LOG")"
}

test_finish_merge_own_pr_not_logged() {
  export GH_PR_AUTHOR=me
  finish_merge || fail_test "rc $?: $(cat "$tmp/out")"
  assert_no_log 'emacsclient'
  assert_log 'workmux remove --force feat'
}

# --- tests: workmux-tuicr -----------------------------------------------------
# In $tmp/r (clean). Polls fast; timeout bounds the endless wait loop.
export WORKMUX_TUICR_POLL=0.1
tuicr_calls() { grep -c '^tuicr ' "$LOG" || true; }

test_tuicr_waits_for_first_change() {
  (cd "$tmp/r" && timeout 5 workmux-tuicr </dev/null) >"$tmp/out" 2>&1 &
  local pid=$!
  sleep 0.5
  assert_eq "$(tuicr_calls)" 0
  assert_out "No local changes in $tmp/r yet"
  echo x >"$tmp/r/new-file"
  # tuicr quits, tree still dirty: Enter prompt, EOF on stdin ends it
  wait "$pid" || fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(tuicr_calls)" 1
  assert_log "tuicr -w"
  assert_out "tuicr exited (0). Enter: reopen it"
}

test_tuicr_reopens_on_enter() {
  echo x >"$tmp/r/new-file"
  export TUICR_RC=1
  (cd "$tmp/r" && timeout 5 workmux-tuicr <<<"") >"$tmp/out" 2>&1 ||
    fail_test "rc $?: $(cat "$tmp/out")"
  assert_eq "$(tuicr_calls)" 2
  assert_out "tuicr exited (1)"
}

test_tuicr_waits_again_when_clean() {
  echo x >"$tmp/r/new-file"
  export TUICR_COMMIT=1
  local rc=0
  (cd "$tmp/r" && timeout 1 workmux-tuicr </dev/null) >"$tmp/out" 2>&1 || rc=$?
  # still waiting when killed, no Enter prompt
  assert_eq "$rc" 124
  assert_eq "$(tuicr_calls)" 1
  assert_out "No local changes in $tmp/r yet"
  if grep -qF "Enter: reopen" "$tmp/out"; then fail_test "prompted: $(cat "$tmp/out")"; fi
}

test_tuicr_not_a_repo() {
  mkdir -p "$tmp/home"
  if (cd "$tmp/home" && GIT_CEILING_DIRECTORIES="$tmp" timeout 5 workmux-tuicr) >"$tmp/out" 2>&1; then
    fail_test "expected a failure"
  fi
  assert_out "workmux-tuicr: not in a git work tree"
  assert_eq "$(tuicr_calls)" 0
}

test_tuicr_rejects_arguments() {
  if (cd "$tmp/r" && workmux-tuicr -r main) >"$tmp/out" 2>&1; then
    fail_test "expected a failure"
  fi
  assert_out "usage: workmux-tuicr"
}

# --- runner --------------------------------------------------------------------
for t in $(declare -F | awk '$3 ~ /^test_/ { print $3 }'); do
  current="$t"
  reset
  if ("$t"); then
    echo "ok   $t"
  else
    echo "FAIL $t"
    failures=$((failures + 1))
  fi
done
[ "$failures" -eq 0 ] || {
  echo "$failures test(s) failed"
  exit 1
}
echo "all tests passed"
