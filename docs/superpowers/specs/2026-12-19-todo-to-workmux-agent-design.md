# TODO.org → workmux agent: design

## Intent

`~/org/TODO.org` is the hand-kept list of work items (Doom Emacs, org-mode,
keywords `TODO` / `STRT` / `DONE`). workmux + Pi agents already do the
implementation work in worktrees (prefix X menu in tmux, this repo). Today
the two are disconnected: nothing has ever been handed from the list to an
agent.

Goal: from the TODO list, hand a task to a Pi agent in a fresh workmux
worktree, and keep the list in sync with that work:

- sending a task to an agent marks it `STRT`;
- finishing the work (PR merged / local merge) offers to mark it `DONE`.

The user reviews the agent's work, commits, pushes and opens the PR
**himself**. The agent only implements.

## Goals

1. From Emacs, cursor on a task of `~/org/TODO.org`, one key: choose a repo,
   a Pi profile and a worktree name, and the agent starts on the task in the
   background.
2. The agent's prompt is the task heading **plus its whole body** (every line
   below the heading, nested sub-headings included).
3. The task switches to `STRT` once the worktree is created.
4. When the worktree is finished from the tmux prefix X menu — merge,
   approve + merge, local merge — the user is asked whether to mark the
   linked task `DONE`.

## Non-goals

- No automatic commit / push / PR by the agent.
- No background watcher of GitHub: merges done in the GitHub web UI (the
  common case) are picked up when the worktree is cleaned up with prefix X
  `m` (it already handles "PR already merged → remove worktree").
- No change to the existing prefix X `n` (New worktree) flow.

## Anti-goals (failure even if it "works")

- Marking a task `DONE` without asking. One task may need several PRs, so
  **every** DONE is a y/N question, default No.
- Switching the user to the new tmux session, or popping a terminal. The
  agent is launched in the **background**; the user stays where he is.
- Corrupting or racing `TODO.org` edits held in an open Emacs buffer (the
  file lives in the Emacs daemon most of the time).
- Losing the task ↔ worktree link because a heading was edited (dates are
  appended to headings all the time, titles get reworded).

## Context (what exists)

### Emacs (`~/.config/doom`, separate git repo, not managed by nix)

- `misc/org.el`: workflow hook `my/org-todo-state-changed-h` on
  `org-after-todo-state-change-hook`. `STRT` appends `<today>` unless the
  title already has a date; `DONE` appends `<today>` (or ` <today>`).
  So `(org-todo "STRT")` / `(org-todo "DONE")` already produce the right
  dates — reuse them, do not stamp by hand.
- `misc/org-daily.el`: helpers `my/daily--clean` (strip timestamps, URLs),
  `my/daily--with-file`, keybindings under `SPC n` (`D`, `T`, `O`, `o`).
- `SPC n O` = `my/org-open-todo` (toggle TODO.org right-side popup).
- Emacs runs as a daemon (`services.emacs`, `modules/aspects/editor/default.nix`). The
  "floating TODO window" is an xmonad scratchpad: alacritty running
  `emacsclient -t` on the daemon (`modules/aspects/wm/_files/xmonad/xmonad.hs`, `todoOrg`).
  It is **not** inside tmux.
- Worktree sessions also run standalone `emacs -nw .` (workmux config), which
  load the same Doom config.

### tmux / workmux (this repo)

- `modules/aspects/development/_files/workmux/config.yaml`: `mode: session`, windows emacs / term / pi,
  Pi profiles under `agents:` (opus, opusfast, openai, …).
- `modules/aspects/development/_files/tmux/workmux-repos.sh`: `known_repos` (label<TAB>path), prepended to
  the menu scripts by `withRepos` in `modules/aspects/development/tmux.nix`.
- `modules/aspects/development/_files/tmux/workmux-new.sh`: repo → profile → name → `workmux add -b -a
  <profile> --base <default branch> <name>`; has `default_branch()`.
- `modules/aspects/development/_files/tmux/workmux-finish.sh`: prefix X actions `merge`, `approve-merge`,
  `local`, `remove`, `close`, … `merge`/`approve-merge` end with
  `workmux remove --force`, which kills the session **and the popup the
  script runs in**. `local` runs `workmux merge`, same effect.
- Scripts are `writeShellApplication`s referenced from tmux options; they
  are not on `PATH`.

## Design

### 1. Starting a task (Emacs side, `~/.config/doom`)

New command, e.g. `my/todo-send-to-agent`, bound to **`SPC n O`, replacing
the current TODO.org popup toggle** (user's decision, confirmed: the toggle
is dropped). Remove `my/org-open-todo` and its binding, and update the
`org-daily.el` header. Keep the `set-popup-rule!` for TODO.org. The xmonad
scratchpad is unaffected: it uses `my/org-open-todo-full` (`SPC n o`).

Flow, cursor anywhere inside a heading of `TODO.org`:

1. Refuse unless the heading is `TODO` or `STRT` (`STRT` is allowed: a task
   may be sent again for another PR).
   If the heading **already has an `:ID:`** (it was sent to an agent before),
   ask first, before any other prompt: `This task was already sent to an
   agent (another one may still be working on it). Send it again?` (y/N,
   default No; user's decision). No means stop, nothing changes.
2. Read the task: title (cleaned with `my/daily--clean`) and the full
   subtree text below the heading line (body + nested sub-headings, raw org).
3. Ask, in the minibuffer (`completing-read`), in this order:
   - repo — from the shared helper (§3, `repos`), same labels as prefix X `n`;
   - Pi profile — from the shared helper (`profiles`);
   - worktree / branch name — `read-string` pre-filled with a slug of the
     cleaned title, editable; empty = cancel.
4. Ensure the heading has an org `:ID:` (`org-id-get-create`).
5. Run the start helper (§3, `start`) **asynchronously** (Emacs must not
   freeze while workmux + post_create hooks run).
6. On success: `(org-todo "STRT")` on that heading (only if it was `TODO`;
   if already `STRT`, stamp today with `my/org-stamp-heading` so the
   daily picks it up), save the buffer, `message` the worktree name.
   On failure: show the helper's output in a buffer; the task is left as it
   was (the `:ID:` may stay, harmless).

Works the same from the floating scratchpad (`emacsclient -t`), a GUI frame
or `emacs -nw` inside tmux. Nothing switches tmux sessions.

The `STRT` change is made in the Emacs where the command ran (the user is
looking at that buffer) and saved at once; other Emacs processes pick it up
through auto-revert (my call).

The helper must work when no tmux client is attached (floating window) and
when no tmux server runs yet: the builder checks what `workmux add -b` does
in session mode in that case and, if needed, starts a detached server
first (my call: starting it is fine, failing silently is not).

### 2. The agent prompt

Built by Emacs, passed to the helper as a file. Content:

- the cleaned task title and the raw subtree body;
- for a sub-task (`** TODO …`), the cleaned titles of its parent headings as
  context (my call: `Check moments activity` alone is meaningless without
  `Integrate temporal to backend-go`);
- a short framing (my call): you are in a fresh worktree of <repo>;
  implement this task; run the repo's build / lint / tests when you can work
  out how; **do not commit, push, or open a PR** — the user reviews and does
  that; finish with a summary of what changed and what is left.

Pi runs it unattended ("auto mode" = prompt injected at start by workmux,
nobody at the keyboard).

### 3. Shared helper (new, this repo, on `PATH`)

One `writeShellApplication` installed in `home.packages` (name is the
builder's call, e.g. `workmux-todo`), built `withRepos` so it shares
`known_repos`. Subcommands:

- `repos` — `known_repos` output (label<TAB>path).
- `profiles` — keys of `.agents` in `workmux config path` (as `workmux-new`).
- `start --repo <path> --profile <p> --name <n> --prompt-file <f>
  --task-id <id> --task-title <t>` —
  `cd <repo>`, compute base like `workmux-new` (`default_branch`, local
  branch else `origin/<base>`), `workmux add -b -a <p> --base <base>
  -P <f> <n>`, then record the task link in the new worktree (§4).
  Never switches the tmux client. Non-zero exit + readable message on any
  failure (name taken, no tmux server, …).

`default_branch()` moves from `workmux-new.sh` to the shared
`workmux-repos.sh` so both use the same code.

### 4. Task ↔ worktree link

- Key: the org `:ID:` property of the heading (stable across title edits).
- Stored per worktree, in a place that disappears with the worktree and is
  not tracked by git. My call: a small file in the worktree's private git
  dir (`$(git rev-parse --git-dir)/workmux-todo`), holding the ID and the
  title at start time (the title is only for the y/N prompt text).
  Builder may pick another per-worktree store with the same properties.

### 5. Finishing (tmux side, `workmux-finish.sh`)

For `merge`, `approve-merge` and `local`, when the worktree has a task link:

- once the merge is known to have succeeded (PR state `MERGED` /
  `workmux merge` succeeded) and **before** anything that kills the
  session/popup, ask `Mark "<title>" DONE? [y/N]` (default No);
- on yes: mark DONE through the Emacs daemon (§6). A failure there is a
  warning (`! could not mark …, do it by hand`), never blocks the cleanup.

`local` currently delegates everything to `workmux merge`, which removes the
session at the end; the builder must reorder (e.g. `workmux merge --keep`,
ask, then remove, or ask before with the answer applied after success) so
the question is asked while the popup is still alive and DONE is only
applied if the merge succeeded.

`remove`, `close`, `approve`, `pr`, `url`, `open`: task untouched.

The same task may be linked to several live worktrees (sent again for a
second PR, after the confirmation of §1 step 1). The default-No DONE
question covers finishing one of them.

Already-`DONE` task (an earlier PR of the same task): don't ask.
Task not found (archived to `TODO-old.org`, deleted): warn, continue.

### 6. Editing TODO.org from shell

Always through the Emacs daemon: `emacsclient --eval` calling an Emacs
function (e.g. `my/todo-mark-done-by-id`) that finds the heading by `:ID:`
in `~/org/TODO.org`, runs `(org-todo "DONE")` (so the existing hook stamps
the date), and saves. Never edit the file with sed/awk.

Lookup (my calls):
- Search the `TODO.org` buffer directly for the `:ID:` property (visit the
  file if needed). Do **not** rely on `org-id-locations`: no org-id setup
  exists, and the ID may have been created in another Emacs process.
- Not in `TODO.org` but found in `TODO-old.org`: it was archived, so it is
  already finished. Don't ask, print a one-line note.
- Found nowhere: warn, continue.
- The finish script first asks Emacs for the task state, so it can skip the
  question for `DONE` or archived tasks, then asks y/N, then marks it.

The builder checks that `emacsclient` reaches the `services.emacs` daemon
from a tmux popup's environment (socket path), and passes `-s` explicitly
if it doesn't.
If the daemon is unreachable, report it (warning above) — do not start one
and do not fall back to raw edits.

Other Emacs processes holding TODO.org (standalone `emacs -nw` in worktree
sessions) rely on Doom's auto-revert; nothing extra planned.

## Constraints

- Two repos: `~/.config/doom` (Emacs Lisp, its own git) and this nix-config
  repo (shell + nix). No commits / pushes by the builder; the user handles
  git.
- Shell scripts follow the existing style: `writeShellApplication`
  (shellcheck), `fail`/`warn`/`ok`/`confirm` helpers, errors keep popups open.
- No Bazel involved. Nix changes are applied by the user (home-manager
  switch).
- `gh` stays unpinned (user's keyring auth), as in the existing scripts.

## Left to the builder

- Names of the Emacs functions, the helper binary and its subcommands.
- Slug rules for the default worktree name.
- Exact prompt framing wording.
- How Emacs runs the helper asynchronously and reports errors.
- Exact restructuring of `local` in `workmux-finish.sh`.
- Doc comments / headers updates (`org-daily.el` header lists `SPC n O`,
  `workmux-finish.sh` usage block).

## Revision 2026-12-19: AGNT state instead of SPC n O

User decisions after the first e2e test:

- Entry point is **`C-c C-t g`**: a new TODO keyword **`AGNT(g)`** (after
  `STRT` in the main sequence, same face), "STRT done by an agent". Also
  agenda `t`. Cycling (S-left/S-right) through AGNT starts nothing.
- AGNT is set **immediately**; repo / profile / name are asked right after
  (deferred via `run-at-time`, like ARCHIVE). Cancel, refusal or a failed
  `workmux-todo start` puts the **previous state back**.
- Allowed from **any open state** (or no keyword); DONE/KILL/ARCHIVE are
  refused (state restored). Re-sending (task has an `:ID:`) still asks first.
- Date: stamped only once the agent really started (`my/org-stamp-heading
  t`), so a cancelled send leaves no date for the daily.
- AGNT counts as started in the daily (with STRT) and in quick-add's parent
  list. Finishing (`prefix X`) is unchanged: AGNT is an open state.
- **`SPC n O` is the TODO.org popup toggle again** (`my/org-open-todo`
  restored); `my/todo-agent-send` is gone.

## Revision 2026-12-19: per-task settings

User decisions: answers can live in the task's **properties drawer**:

| Property         | Value                                | Inherited (parents, `#+PROPERTY:`) |
|------------------|--------------------------------------|------------------------------------|
| `AGENT_REPO`     | repo label as listed (`known_repos`) | yes                                |
| `AGENT_PROFILE`  | Pi profile                           | yes                                |
| `AGENT_WORKTREE` | worktree / branch name               | no (a name can be used once)       |

- **Only missing values are asked.** A value that is not a known repo /
  profile counts as missing; the prompt says it is unknown (my call).
- An **asked** repo / profile is **saved** on the task's own drawer (not when
  it came from a parent); the worktree name is never saved.
- The drawer is not part of the agent prompt (already the case).
