{
  den.aspects.tmux = {
    homeManager = {
      inputs,
      pkgs,
      ...
    }: let
      # Shared shell libs, prepended to the scripts using them:
      # - repos: known_repos + default_branch (prefix X menu, workmux-todo)
      # - todo:  worktree <-> TODO.org task link + emacsclient calls
      libs = {
        repos = ./_files/tmux/workmux-repos.sh;
        todo = ./_files/tmux/workmux-todo-lib.sh;
      };
      withLibs = ls: file:
        builtins.concatStringsSep "\n" (map builtins.readFile (ls ++ [file]));

      # Agent state, git state and PR of one session's worktree (top-right).
      # gh is not pinned: the one on PATH carries the user's auth (keyring).
      workmux-session-info = pkgs.writeShellApplication {
        name = "tmux-workmux-session-info";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.jq
          pkgs.coreutils
        ];
        # jq programs are single-quoted on purpose ($vars are jq variables)
        excludeShellChecks = ["SC2016"];
        text = builtins.readFile ./_files/tmux/workmux-session-info.sh;
      };

      # prefix X menu actions: create/merge/approve/open/copy PR, local merge,
      # remove, close.
      workmux-finish = pkgs.writeShellApplication {
        name = "tmux-workmux-finish";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.git
          pkgs.coreutils
          pkgs.tmux
          pkgs.xclip
        ];
        # jq programs (--jq) are single-quoted on purpose
        excludeShellChecks = ["SC2016"];
        # emacsclient (TODO.org DONE) is not pinned either: the daemon's own.
        text = withLibs [libs.todo] ./_files/tmux/workmux-finish.sh;
      };

      # prefix X menu entry: pick a repo + Pi profile, name it, workmux add.
      workmux-new = pkgs.writeShellApplication {
        name = "tmux-workmux-new";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.git
          pkgs.coreutils
          pkgs.gawk
          pkgs.tmux
          pkgs.fzf
          pkgs.yq-go
        ];
        text = withLibs [libs.repos] ./_files/tmux/workmux-new.sh;
      };

      # prefix X menu entry: pick any worktree of the known repos (even without a
      # tmux session) and workmux open -c it.
      workmux-open = pkgs.writeShellApplication {
        name = "tmux-workmux-open";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.git
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gawk
          pkgs.tmux
          pkgs.fzf
        ];
        text = withLibs [libs.repos] ./_files/tmux/workmux-open.sh;
      };

      # prefix X menu entry: pick a PR waiting for me (list cached 5 min, ctrl-r
      # refreshes it; or paste its URL), check it
      # out with workmux add --pr (leftover local branch synced with the PR head
      # first) and a review prompt for Pi (sent now, or left unsent in Pi's input:
      # asked after the pick), plus a focused
      # tuicr-pr window showing the PR diff. ctrl-o in the PR list: open the PR in
      # the browser instead (no worktree).
      # gh is not pinned: the one on PATH carries the user's auth (keyring).
      workmux-review = pkgs.writeShellApplication {
        name = "tmux-workmux-review";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.git
          pkgs.coreutils
          pkgs.gnused
          pkgs.gawk
          pkgs.jq
          pkgs.tmux
          pkgs.fzf
        ];
        text = withLibs [libs.repos] ./_files/tmux/workmux-review.sh;
      };

      # SPC n O in Emacs (misc/todo-agent.el, doom config): start a Pi agent on a
      # TODO.org task in a background workmux worktree. On PATH (called by Emacs).
      workmux-todo = pkgs.writeShellApplication {
        name = "workmux-todo";
        runtimeInputs = [
          inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.git
          pkgs.coreutils
          pkgs.gawk
          pkgs.tmux
          pkgs.yq-go
        ];
        text = withLibs [libs.repos libs.todo] ./_files/tmux/workmux-todo.sh;
      };

      # workmux `tuicr` window (files/workmux/config.yaml): `tuicr -w` on the
      # worktree, started on its first change and kept open. On PATH (typed into
      # the window's shell by workmux). tuicr itself is not pinned (base.nix).
      workmux-tuicr = pkgs.writeShellApplication {
        name = "workmux-tuicr";
        runtimeInputs = [pkgs.git pkgs.coreutils];
        text = builtins.readFile ./_files/tmux/workmux-tuicr.sh;
      };

      sysstat = "${pkgs.tmuxPlugins.sysstat}/share/tmux-plugins/sysstat";
    in {
      home.packages = [
        pkgs.tmux
        inputs.workmux.packages.${pkgs.stdenv.hostPlatform.system}.default
        workmux-todo
        workmux-tuicr
      ];
      home.file = {
        ".tmux.conf".source = ./_files/tmux/tmux.conf;
        ".tmux.theme.conf".source = ./_files/tmux/tmux.theme.conf;
        # Nix-provided plugins and helpers (no tpm), sourced at the end of .tmux.conf
        ".tmux.nix.conf".text = ''
          # q: shell-quotes the name (workmux names start with an icon + space)
          set -g @wg_workmux_session "#(${workmux-session-info}/bin/tmux-workmux-session-info #{q:session_name})"
          # Used by the prefix X menu (tmux.conf)
          set -g @workmux_finish "${workmux-finish}/bin/tmux-workmux-finish"
          set -g @workmux_new "${workmux-new}/bin/tmux-workmux-new"
          set -g @workmux_open "${workmux-open}/bin/tmux-workmux-open"
          set -g @workmux_review "${workmux-review}/bin/tmux-workmux-review"
          # sysstat widgets as options, used with #{E:@sysstat_*} in the theme.
          # The plugin only interpolates status-left/right placeholders, and the
          # widgets live in status-format[1]: call its scripts directly.
          set -g @sysstat_cpu "#(${sysstat}/scripts/cpu.sh)"
          set -g @sysstat_mem "#(${sysstat}/scripts/mem.sh)"
          set -g @sysstat_loadavg "#(${sysstat}/scripts/loadavg.sh)"
          # Still loaded: sets @sysstat_cpu_tmp_dir, needed by cpu.sh
          run-shell ${pkgs.tmuxPlugins.sysstat.rtp}

          # Sessions survive a reboot: resurrect saves/restores sessions, windows,
          # pane layouts, working dirs and pane contents (prefix C-s / prefix C-r);
          # continuum saves every 15 min and restores when the tmux server starts.
          set -g @resurrect-dir '~/.local/share/tmux/resurrect'
          set -g @resurrect-capture-pane-contents 'on'
          # Programs relaunched on restore, on top of the plugin defaults (vim,
          # nvim, less, man, htop, ...). Matched against the saved `ps` command:
          # - pi shows up as plain `pi` (flags lost): resume its latest session
          # - emacs is saved with its /nix/store path (may be gc'ed): relaunch
          #   from PATH, bypassing the zsh Doom wrapper, on the pane dir
          #   (workmux worktree windows run `emacs -nw .`)
          # - devenv shell (workmux `term` windows) as-is
          # - workmux-tuicr (workmux `tuicr` windows) is saved as
          #   `<store bash> <store path>/bin/workmux-tuicr`: relaunch from PATH
          # - tuicr (`tuicr pr ... <url>`, tuicr-pr windows of PR reviews) as-is
          set -g @resurrect-processes '"pi->pi --continue" "~/bin/emacs -nw->command emacs -nw ." "devenv shell" "~bin/workmux-tuicr->workmux-tuicr" "tuicr"'
          run-shell ${pkgs.tmuxPlugins.resurrect.rtp}
          # After resurrect (reads its save/restore script paths). Autosave hooks
          # into status-right (set by the theme, sourced before this file).
          set -g @continuum-save-interval '15'
          set -g @continuum-restore 'on'
          run-shell ${pkgs.tmuxPlugins.continuum.rtp}
        '';
      };
    };
  };
}
