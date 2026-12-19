{ pkgs, inputs, ... }:

let
  # Shared repo list (known_repos), prepended to the prefix X menu scripts.
  withRepos = file: builtins.readFile ../../files/tmux/workmux-repos.sh + "\n" + builtins.readFile file;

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
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ../../files/tmux/workmux-session-info.sh;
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
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ../../files/tmux/workmux-finish.sh;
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
    text = withRepos ../../files/tmux/workmux-new.sh;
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
    text = withRepos ../../files/tmux/workmux-open.sh;
  };

  # prefix X menu entry: pick a PR waiting for me (or paste its URL), check it
  # out with workmux add --pr and a review prompt for Pi, plus a focused
  # tuicr window showing the PR diff.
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
    text = withRepos ../../files/tmux/workmux-review.sh;
  };

  sysstat = "${pkgs.tmuxPlugins.sysstat}/share/tmux-plugins/sysstat";
in
{
  home.packages = [ pkgs.tmux ];

  home.file = {
    ".tmux.conf".source = ../../files/tmux/tmux.conf;
    ".tmux.theme.conf".source = ../../files/tmux/tmux.theme.conf;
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
      set -g @resurrect-processes '"pi->pi --continue" "~/bin/emacs -nw->command emacs -nw ." "devenv shell"'
      run-shell ${pkgs.tmuxPlugins.resurrect.rtp}
      # After resurrect (reads its save/restore script paths). Autosave hooks
      # into status-right (set by the theme, sourced before this file).
      set -g @continuum-save-interval '15'
      set -g @continuum-restore 'on'
      run-shell ${pkgs.tmuxPlugins.continuum.rtp}
    '';
  };
}
