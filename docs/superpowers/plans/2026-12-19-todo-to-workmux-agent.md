# TODO.org → workmux agent Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `SPC n O` on a TODO.org task starts a Pi agent on it in a background workmux worktree and marks it `STRT`; finishing the worktree from prefix X offers to mark it `DONE`.

**Architecture:** Emacs (`~/.config/doom/misc/todo-agent.el`) reads the task, asks repo / profile / name, writes the prompt file and calls a new shell helper `workmux-todo start` asynchronously; the helper runs `workmux add -b` and writes a link file (task ID + title) into the worktree's private git dir. `workmux-finish.sh` reads that link and, after a successful merge, asks y/N and marks DONE through `emacsclient --eval` calling `todo-agent.el` functions.

**Tech Stack:** Emacs Lisp (Doom, org-mode, ERT), bash (`writeShellApplication`, shellcheck), Nix home-manager, workmux 0.1.289, tmux.

**Spec:** `docs/superpowers/specs/2026-12-19-todo-to-workmux-agent-design.md`

## Global Constraints

- Two repos: this one (`/home/nmaupu/work/perso/nix-config__worktrees/workmux-todo-integration`) and `~/.config/doom` (edit the live checkout in place). **Never `git commit` / `push` / branch in either**: every "Checkpoint" step means stop and let the user handle git.
- Task keywords: `TODO`, `STRT`, `DONE` (also `KILL`, `ARCHIVE` exist). State changes go through `(org-todo "…")` so `my/org-todo-state-changed-h` (misc/org.el) stamps dates; never stamp by hand except the STRT re-send case below.
- TODO file: `(expand-file-name "TODO.org" org-directory)`; archive: `(my/org-todo-archive-file)` (`TODO-old.org`).
- TODO.org is only edited from shell through `emacsclient --eval`; never sed/awk. Daemon unreachable ⇒ warning, never blocking, never starting a daemon.
- Every DONE is a y/N question, default No. Nothing switches the tmux client.
- `gh` and `emacsclient` stay unpinned (taken from PATH) in nix `runtimeInputs`.
- Shell style: existing `fail` / `warn` / `ok` / `confirm` helpers, `writeShellApplication` (passes shellcheck).
- No Bazel. Nix verification: `nix build '.#homeConfigurations."nmaupu@nmaupu-laptop".activationPackage' --no-link` (the user applies with `update-home`).

## Review Focus

1. Titles / bodies with `"`, `$`, backticks, newlines: must reach the prompt file and the y/N question verbatim (args passed as argv, never through a shell string) — tested in Task 1 (`todo-agent-prompt-special-chars`) and Task 3 (`test_offer_done_title_special_chars`).
2. `workmux add` fails (worktree name already taken): task state must stay untouched, error output shown — tested in Task 2 (`test_start_workmux_failure`) and Task 4 (`todo-agent-started-failure-keeps-state`).
3. TODO.org edited while the async `start` runs (heading moved by an insert above): STRT must land on the right heading — tested in Task 4 (`todo-agent-started-follows-marker`).
4. Emacs daemon down at finish time: cleanup continues with a warning — tested in Task 3 (`test_offer_done_daemon_down`).
5. No tmux server running (floating window right after login): helper bootstraps one and kills only its bootstrap session — tested in Task 2 (`test_start_bootstraps_tmux_server`).

---

## File Structure

`~/.config/doom` (Emacs):
- Create `misc/todo-agent.el` — task reading, slug, prompt, lookup by ID, mark DONE, the `my/todo-agent-send` command. No Doom macros in it (batch-testable).
- Create `misc/todo-agent-test.el` — ERT tests, runnable with `emacs -Q --batch`.
- Modify `misc/org-daily.el` — drop `my/org-open-todo`, bind `SPC n O` to `my/todo-agent-send`, header comment.
- Modify `config.el` — `(load! "misc/todo-agent.el")` after `misc/org-daily.el`.

This repo (shell / nix):
- Modify `modules/aspects/development/_files/tmux/workmux-repos.sh` — gains `default_branch` (moved from `workmux-new.sh`).
- Create `modules/aspects/development/_files/tmux/workmux-todo-lib.sh` — link file + emacsclient + `todo_offer_done` (shared by helper and finish).
- Create `modules/aspects/development/_files/tmux/workmux-todo.sh` — helper: `repos`, `profiles`, `start`.
- Modify `modules/aspects/development/_files/tmux/workmux-new.sh` — remove its `default_branch`.
- Modify `modules/aspects/development/_files/tmux/workmux-finish.sh` — DONE offer in `merge`, `approve-merge`, `local`.
- Modify `modules/aspects/development/tmux.nix` — `workmux-todo` package on PATH; finish built with the libs.
- Create `modules/aspects/development/_files/tmux/tests/run-tests.sh` — bash test runner with PATH stubs.

---

### Task 1: Emacs task model — read, slug, prompt, lookup, mark DONE

**Files:**
- Create: `~/.config/doom/misc/todo-agent.el`
- Create: `~/.config/doom/misc/todo-agent-test.el`

**Interfaces:**
- Produces (Lisp):
  - `(defvar my/todo-agent-file nil)` — when non-nil, overrides the TODO.org path (tests). `(my/todo-agent--todo-file) -> string`.
  - `(my/todo-agent--task-at-point) -> plist` `(:state STR :id STR-or-nil :title STR :parents LIST-of-STR :body STR :marker MARKER)`. Title cleaned with `my/daily--clean`; parents outermost first, cleaned; body = subtree text after the heading line, **without** the `:PROPERTIES:` drawer, trimmed, nested headings included verbatim.
  - `(my/todo-agent--slug TITLE) -> string` — downcase, runs of non `[a-z0-9]` → `-`, trimmed of `-`, cut to ≤ 50 chars at a `-` boundary when possible, then trimmed of `-`.
  - `(my/todo-agent--prompt TASK REPO-LABEL) -> string`.
  - `(my/todo-agent-state-by-id ID) -> string`: the TODO keyword (`"TODO"`, `"STRT"`, `"DONE"`, `"KILL"`, …, `""` if none) when found in TODO.org; `"ARCHIVED"` if found only in TODO-old.org; `"MISSING"` otherwise. Searches with `org-find-property "ID"` inside each file's buffer (`my/daily--with-file`), never `org-id-locations`.
  - `(my/todo-agent-mark-done-by-id ID) -> string`: `"done"` (was open, now `DONE` via `org-todo`, buffer saved), `"already"` (DONE/KILL), `"archived"`, `"missing"`.

- [ ] **Step 1: Write the failing tests** in `misc/todo-agent-test.el`. Header of the file (exact, it makes the Doom files loadable in `emacs -Q`):

```elisp
;;; misc/todo-agent-test.el -*- lexical-binding: t; -*-
(require 'ert) (require 'org) (require 'cl-lib)
(dolist (m '(after! map! set-popup-rule! load!))
  (unless (fboundp m)
    (eval `(defmacro ,m (&rest args)
             ,(when (eq m 'after!) '`(progn ,@(cdr args)))))))
(setq org-todo-keywords '((sequence "TODO(t)" "STRT(s)" "|" "DONE(d)" "KILL(k)")))
(defvar my/todo-agent-test-dir (file-name-directory (or load-file-name buffer-file-name)))
(load (expand-file-name "org.el" my/todo-agent-test-dir))
(load (expand-file-name "org-daily.el" my/todo-agent-test-dir))
(load (expand-file-name "todo-agent.el" my/todo-agent-test-dir))
```

A `with-todo-fixture` macro binds `org-directory` to a temp dir, writes `TODO.org` (and optionally `TODO-old.org`) from strings, binds `my/todo-agent-file`, kills the buffers afterwards. Tests:

```elisp
(ert-deftest todo-agent-slug ()
  (should (equal (my/todo-agent--slug "Add autocompletion of roles in the role ui")
                 "add-autocompletion-of-roles-in-the-role-ui"))
  (should (equal (my/todo-agent--slug "REDIS: get rid of REDIS_SHARDS_COUNT env var")
                 "redis-get-rid-of-redis-shards-count-env-var"))
  (should (<= (length (my/todo-agent--slug (make-string 80 ?a))) 50))
  (should-not (string-suffix-p "-" (my/todo-agent--slug "Improve resilience (regional clusters) - deploy some services to other clusters"))))

;; fixture:
;; * STRT Integrate temporal to backend-go (genservice)<2026-11-12 Thu>
;; ** TODO Check moments activity
;; :PROPERTIES:
;; :ID:       abc-123
;; :END:
;; Some body line with $HOME and "quotes"
;; *** DONE nested step<2026-11-13 Fri>
(ert-deftest todo-agent-task-at-point ()
  ;; point on "Check moments activity"
  ;; :state "TODO" :id "abc-123" :title "Check moments activity"
  ;; :parents ("Integrate temporal to backend-go (genservice)")  ; date stripped
  ;; :body contains "Some body line" and "*** DONE nested step", not ":PROPERTIES:"
  )
(ert-deftest todo-agent-prompt-special-chars ()
  ;; prompt contains the title, "Integrate temporal to backend-go (genservice)",
  ;; the body verbatim incl. `$HOME and "quotes"`, the repo label,
  ;; and the string "Do not commit, push or open a pull request"
  )
(ert-deftest todo-agent-state-by-id ()
  ;; "abc-123" in TODO.org -> "TODO"; "old-1" only in TODO-old.org -> "ARCHIVED";
  ;; "nope" -> "MISSING"
  )
(ert-deftest todo-agent-mark-done-by-id ()
  ;; first call -> "done"; TODO.org on disk now has "** DONE Check moments activity<"
  ;; (date stamped by the org.el hook); second call -> "already";
  ;; "old-1" -> "archived"; "nope" -> "missing"
  )
```

Write each commented test as real assertions with exactly those values.

- [ ] **Step 2: Run, expect failure**

Run: `cd ~/.config/doom && emacs -Q --batch -l misc/todo-agent-test.el -f ert-run-tests-batch-and-exit`
Expected: FAIL — `todo-agent.el` missing / functions void.

- [ ] **Step 3: Implement the Interfaces above in `misc/todo-agent.el`** (`;;; -*- lexical-binding: t; -*-`, `(require 'org)`, `(require 'org-id)`). Prompt text (exact copy, `%s` filled in order: repo label, outline line or empty, title, body or `(no details)`):

```text
You are in a fresh git worktree of the %s repository.
Implement the following task from my TODO list.
%s
Task: %s

Details:
%s

Work autonomously: explore the repository, implement the change, then run the
repo's build, lint and tests if you can work out how (devenv, Makefile,
package scripts, CI workflows...).
Do not commit, push or open a pull request: I review and do that myself.
Finish with a short summary of what you changed and what is left.
```

The outline line is `Context (parent tasks): A > B` for sub-tasks, empty otherwise.

- [ ] **Step 4: Run, expect pass** — same command; Expected: all `todo-agent-*` tests pass, 0 unexpected.

- [ ] **Step 5: Checkpoint** — stop; no commit (user handles git in `~/.config/doom`).

---

### Task 2: Shell helper `workmux-todo` + shared libs + nix wiring

**Files:**
- Modify: `modules/aspects/development/_files/tmux/workmux-repos.sh` (add `default_branch`, copied verbatim from `workmux-new.sh`)
- Modify: `modules/aspects/development/_files/tmux/workmux-new.sh` (delete its `default_branch`; header comment unchanged)
- Create: `modules/aspects/development/_files/tmux/workmux-todo-lib.sh`
- Create: `modules/aspects/development/_files/tmux/workmux-todo.sh`
- Create: `modules/aspects/development/_files/tmux/tests/run-tests.sh`
- Modify: `modules/aspects/development/tmux.nix`

**Interfaces:**
- Produces (bash, `workmux-todo-lib.sh`):
  - `todo_link_path <worktree-dir>` → prints `$(git -C dir rev-parse --path-format=absolute --git-dir)/workmux-todo`.
  - `todo_link_write <worktree-dir> <id> <title>` → file content: line 1 = id, line 2 = title.
  - `todo_link_read <worktree-dir>` → sets globals `todo_id`, `todo_title`; returns 1 (both empty) if no link file.
  - `todo_emacs <lisp-fn> <id>` → runs `emacsclient --eval "(<lisp-fn> \"<id>\")"`, prints the result without surrounding quotes; non-zero if emacsclient fails.
- Produces (CLI `workmux-todo`, on PATH):
  - `workmux-todo repos` → `known_repos` output (`label<TAB>path` lines).
  - `workmux-todo profiles` → one Pi profile per line (`yq -r '.agents | keys | .[]' "$(workmux config path)"`).
  - `workmux-todo start --repo <path> --profile <p> --name <n> --prompt-file <f> --task-id <id> --task-title <t>` → exit 0 and prints the worktree path on its last stdout line; non-zero with a one-line `workmux-todo: <reason>` on stderr otherwise. Base: `default_branch`, local branch if it exists else `origin/<base>` (as `workmux-new.sh`). If `tmux has-session` fails: `tmux new-session -d -s workmux-todo-bootstrap` before `workmux add`, `tmux kill-session -t =workmux-todo-bootstrap` after (success or failure). Runs `workmux add -b -a <p> --base <base> -P <f> <n>`, then `todo_link_write "$(workmux path <n>)" <id> <title>`.
- Nix: `withLibs = libs: file: concatenation of libs then file`; `workmux-todo` = `writeShellApplication { name = "workmux-todo"; runtimeInputs = [ workmux git coreutils gawk tmux yq-go ]; text = withLibs [ repos todo-lib ] ./_files/tmux/workmux-todo.sh; }` added to `home.packages`. Existing `withRepos` uses become `withLibs [ repos ]`.

- [ ] **Step 1: Write the failing tests** in `modules/aspects/development/_files/tmux/tests/run-tests.sh` (bash, `set -euo pipefail`, no deps). It builds each script like nix does (`cat workmux-repos.sh workmux-todo-lib.sh workmux-todo.sh > $tmp/workmux-todo`, bash shebang + `set -euo pipefail` prepended), creates a temp git repo with `main`, and puts stubs first on PATH:
  - `tmux` stub: appends argv to `$LOG`; `has-session` exits `$TMUX_HAS_SESSION` (default 0).
  - `workmux` stub: appends argv to `$LOG`; `add` exits `$WORKMUX_ADD_RC` (default 0) and on success does `git worktree add` of `<name>` into `$repo__worktrees/<name>`; `path <n>` prints that dir.
  - `emacsclient` stub: appends argv to `$LOG`; prints `$EMACS_OUT`, exits `$EMACS_RC`.

Tests (each a function, runner prints `ok`/`FAIL name`, exits non-zero on any failure):

```text
test_link_roundtrip            # write id "abc-123" title 'Fix "x" $HOME' -> read gives same values;
                               # file lives under the worktree's git dir, not in the worktree
test_start_calls_workmux       # LOG has: add -b -a opus --base main -P <f> my-task
                               # link file in my-task worktree = abc-123 / title; last stdout line = worktree path
test_start_base_falls_back_to_origin  # repo with no local main but origin/main -> --base origin/main
test_start_bootstraps_tmux_server     # TMUX_HAS_SESSION=1 -> LOG has new-session -d -s workmux-todo-bootstrap
                                      # before add, kill-session -t =workmux-todo-bootstrap after
test_start_workmux_failure     # WORKMUX_ADD_RC=1 -> exit != 0, no link file, bootstrap still killed when created
test_start_missing_arg         # no --task-id -> exit != 0, stderr starts with "workmux-todo:"
test_todo_emacs_strips_quotes  # EMACS_OUT='"STRT"' -> todo_emacs prints STRT
```

- [ ] **Step 2: Run, expect failure** — `bash modules/aspects/development/_files/tmux/tests/run-tests.sh`; Expected: FAIL (scripts missing).

- [ ] **Step 3: Implement** the lib, the helper, the `default_branch` move and the nix wiring per the Interfaces block. `workmux-todo.sh` starts with a header comment in the style of the other scripts (usage of each subcommand, called by `misc/todo-agent.el` in the doom config).

- [ ] **Step 4: Run, expect pass**
  - `bash modules/aspects/development/_files/tmux/tests/run-tests.sh` → all `ok`.
  - `shellcheck -s bash modules/aspects/development/_files/tmux/workmux-repos.sh modules/aspects/development/_files/tmux/workmux-todo-lib.sh modules/aspects/development/_files/tmux/workmux-todo.sh modules/aspects/development/_files/tmux/workmux-new.sh modules/aspects/development/_files/tmux/tests/run-tests.sh` → no output.
  - `nix build '.#homeConfigurations."nmaupu@nmaupu-laptop".activationPackage' --no-link` → succeeds.

- [ ] **Step 5: Checkpoint** — stop; no commit.

---

### Task 3: DONE offer in `workmux-finish.sh`

**Files:**
- Modify: `modules/aspects/development/_files/tmux/workmux-todo-lib.sh` (add `todo_offer_done`)
- Modify: `modules/aspects/development/_files/tmux/workmux-finish.sh`
- Modify: `modules/aspects/development/tmux.nix` (finish: `text = withLibs [ repos todo-lib ] …/workmux-finish.sh`)
- Modify: `modules/aspects/development/_files/tmux/tests/run-tests.sh`

**Interfaces:**
- Consumes: `todo_link_read`, `todo_emacs` (Task 2); Lisp `my/todo-agent-state-by-id`, `my/todo-agent-mark-done-by-id` (Task 1).
- Produces: `todo_offer_done <worktree-dir>` — always returns 0. Uses the caller's `ok` / `warn` / `confirm` (finish defines them; the test defines simple ones). Behaviour:
  - no link → silent;
  - state query fails → `warn 'Emacs daemon unreachable: mark "<title>" DONE by hand'`;
  - `DONE` / `KILL` → silent; `ARCHIVED` → `ok '"<title>" already archived'`; `MISSING` → `warn 'Task "<title>" not found in TODO.org'`;
  - otherwise `confirm "Mark \"<title>\" DONE?"`; yes → `todo_emacs my/todo-agent-mark-done-by-id` → `ok 'Marked "<title>" DONE'` on `done`, else `warn` with the returned value; no → nothing.

Wiring in `workmux-finish.sh`:
- `merge` / `approve-merge`: call `todo_offer_done "$top"` right after the PR is known merged (after `ok "PR #$number merged"` in the OPEN branch, after the confirm in the MERGED branch) — i.e. just before `git push origin --delete`, before anything removes the session.
- `local`: `workmux merge --keep "$wt" || fail …`, then `todo_offer_done "$top"`, then `workmux remove --force "$wt" || fail …`.
- Usage block at the top: one line saying merge / approve-merge / local offer to mark the linked TODO.org task DONE.

- [ ] **Step 1: Write the failing tests** (added to `run-tests.sh`, sourcing the lib with stub `ok`/`warn`/`confirm` that log, `confirm` answering `$CONFIRM` = y/n):

```text
test_offer_done_no_link          # no link file -> no emacsclient call, no output
test_offer_done_yes              # EMACS_OUT sequence "STRT" then "done", CONFIRM=y
                                 # -> confirm asked 'Mark "<title>" DONE?', mark-done called, ok logged
test_offer_done_no               # CONFIRM=n -> mark-done never called
test_offer_done_already_done     # state "DONE" -> no confirm
test_offer_done_archived         # state "ARCHIVED" -> ok '... already archived', no confirm
test_offer_done_daemon_down      # EMACS_RC=1 -> warn 'Emacs daemon unreachable...', returns 0
test_offer_done_title_special_chars  # title 'a "b" $c `d`' shown verbatim in the confirm text
```

(The `emacsclient` stub reads successive outputs from `$EMACS_OUT_FILE`, one line per call.)

- [ ] **Step 2: Run, expect failure** — `bash modules/aspects/development/_files/tmux/tests/run-tests.sh`; Expected: the new tests FAIL.

- [ ] **Step 3: Implement** `todo_offer_done` and the finish wiring above.

- [ ] **Step 4: Run, expect pass** — the test runner (all `ok`), `shellcheck -s bash modules/aspects/development/_files/tmux/workmux-finish.sh modules/aspects/development/_files/tmux/workmux-todo-lib.sh`, and the `nix build` from Global Constraints.

- [ ] **Step 5: Checkpoint** — stop; no commit.

---

### Task 4: `SPC n O` command in Emacs

**Files:**
- Modify: `~/.config/doom/misc/todo-agent.el`
- Modify: `~/.config/doom/misc/todo-agent-test.el`
- Modify: `~/.config/doom/misc/org-daily.el`
- Modify: `~/.config/doom/config.el`

**Interfaces:**
- Consumes: Task 1 functions; CLI `workmux-todo repos|profiles|start` (Task 2).
- Produces:
  - `(defvar my/todo-agent-helper "workmux-todo")`.
  - `(my/todo-agent--started MARKER) -> nil` — at MARKER: `TODO` → `(org-todo "STRT")`; `STRT` → `(my/org-stamp-heading t)`; then `save-buffer`.
  - `(my/todo-agent-send)` interactive. Order:
    1. must be in the TODO.org buffer on/inside a heading, else `user-error`; task = `my/todo-agent--task-at-point`; state not `TODO`/`STRT` → `user-error "Only TODO/STRT tasks can be sent"`.
    2. `:id` non-nil → `(y-or-n-p "This task was already sent to an agent (another one may still be working on it). Send it again? ")`; no → `user-error "Cancelled"`.
    3. repo: `completing-read "Repo: "` over labels of `(process-lines my/todo-agent-helper "repos")`, require-match.
    4. profile: `completing-read "Pi profile: "` over `(process-lines my/todo-agent-helper "profiles")`, require-match.
    5. name: `(read-string "Worktree name: " (my/todo-agent--slug title))`, empty → `user-error`.
    6. `org-id-get-create` at the heading, `save-buffer`.
    7. prompt → `make-temp-file "todo-agent-" nil ".md"`; `make-process` `:name "todo-agent"` `:buffer " *todo-agent*"` (fresh) with argv `(helper "start" "--repo" path "--profile" p "--name" n "--prompt-file" f "--task-id" id "--task-title" title)` — argv list, no shell.
    8. sentinel: on `exit` 0 → `my/todo-agent--started` on the task marker, `message "Agent started on %s (%s, %s)"` name repo profile; non-zero → `pop-to-buffer` the process buffer, `message` the failure, state untouched. Always delete the temp prompt file and the marker.
- `org-daily.el`: delete `my/org-open-todo` and its header line; header gets `;; - SPC n O  -> send the task at point to a Pi agent in a background workmux worktree (misc/todo-agent.el)`; the `map!` line becomes `:desc "Send task to agent" "O" #'my/todo-agent-send`. Keep `set-popup-rule!` for TODO.org.
- `config.el`: `(load! "misc/todo-agent.el")` right after `(load! "misc/org-daily.el")`.

- [ ] **Step 1: Write the failing tests** (in `todo-agent-test.el`):

```elisp
(ert-deftest todo-agent-started-todo-to-strt ()
  ;; TODO heading -> STRT, title gains <today>, file saved
  )
(ert-deftest todo-agent-started-strt-restamps ()
  ;; "** STRT Foo<2026-12-01 Tue>" -> "** STRT Foo<2026-12-01 Tue> <today>"
  )
(ert-deftest todo-agent-started-follows-marker ()
  ;; marker on "* TODO Target", then insert "* TODO Other\n" at point-min,
  ;; my/todo-agent--started -> "Target" is STRT, "Other" still TODO
  )
(ert-deftest todo-agent-started-failure-keeps-state ()
  ;; my/todo-agent-helper bound to a script printing "boom" and exiting 1,
  ;; cl-letf stubs completing-read / read-string / y-or-n-p;
  ;; my/todo-agent-send, then accept-process-output until the process is gone
  ;; -> heading still TODO, " *todo-agent*" contains "boom"
  )
(ert-deftest todo-agent-send-refuses-done ()
  ;; point on a DONE heading -> (should-error (my/todo-agent-send) :type 'user-error)
  )
(ert-deftest todo-agent-send-asks-when-id ()
  ;; heading with :ID:, y-or-n-p stubbed to return nil -> user-error, helper never called
  )
```

Write them as real assertions; `<today>` = `(format-time-string "<%Y-%m-%d %a>")`.

- [ ] **Step 2: Run, expect failure** — `cd ~/.config/doom && emacs -Q --batch -l misc/todo-agent-test.el -f ert-run-tests-batch-and-exit`; Expected: new tests FAIL.

- [ ] **Step 3: Implement** the Interfaces above.

- [ ] **Step 4: Run, expect pass** — same command, all tests pass. Then load into the running daemon without restarting: `emacsclient --eval '(progn (load "~/.config/doom/misc/todo-agent.el") (fboundp (quote my/todo-agent-send)))'` → `t`.

- [ ] **Step 5: Checkpoint** — stop; no commit.

---

### Task 5: End-to-end check (manual, with the user)

**Files:** none.

- [ ] **Step 1:** Ask the user to run `update-home` (applies Tasks 2–3) and reload Doom (`doom sync` not needed; `SPC h r r` or restart the daemon).
- [ ] **Step 2:** With the user, on a throwaway TODO entry in TODO.org (e.g. `* TODO test agent: add a line to README` in a perso repo), from the floating window: `SPC n O` → repo → profile → name. Expected: no session switch; `tmux list-sessions` shows the new session; the pi window received the prompt; heading is `STRT <today>` with an `:ID:` drawer; `<git-dir>/workmux-todo` holds the ID and title.
- [ ] **Step 3:** `SPC n O` on the same heading again → the "already sent" question appears; answer n → nothing happens.
- [ ] **Step 4:** In that worktree session, prefix X `l` (local merge) on a dummy commit → "Mark "…" DONE?" asked while the popup is still open; `y` → heading becomes `DONE <today>`; worktree and session removed.
- [ ] **Step 5:** Remove the throwaway TODO entry; report results. No commit.
