{
  den.aspects.wm = {
    homeManager = {
      pkgs,
      lib,
      config,
      ...
    }: let
      # Read by both the daemon and `greenclip print` (rofi, mod+v).
      greenclipConfig = (pkgs.formats.toml {}).generate "greenclip.toml" {
        greenclip = {
          max_history_length = 1000; # default 50 is way too short
          max_selection_size_bytes = 0; # no limit
          history_file = "${config.xdg.cacheHome}/greenclip.history";
          # Not /tmp: systemd-tmpfiles purges it after 10 days, leaving image
          # entries in the history pointing to missing files.
          image_cache_directory = "${config.xdg.cacheHome}/greenclip";
          enable_image_support = true;
          use_primary_selection_as_input = false;
          trim_space_from_selection = true;
          blacklisted_applications = [];
          static_history = [];
        };
      };

      # xss-lock's locker: xsecurelock + fingerprint verifier, both usable at the
      # same time (details in the script).
      lockWithFingerprint = pkgs.writeShellApplication {
        name = "xsecurelock-fingerprint";
        runtimeInputs = with pkgs; [
          xsecurelock
          fprintd
          xdotool
          coreutils
        ];
        # no errexit / pipefail: wait and kill return non-zero on purpose
        bashOptions = ["nounset"];
        text = builtins.readFile ./_files/xsession/xsecurelock-fingerprint.sh;
      };

      # Run when xmonad exits: kills the tmux server(s), stuck with the dead X
      # session's environment otherwise (details in the script).
      tmuxKillServer = pkgs.writeShellApplication {
        name = "tmux-kill-server";
        runtimeInputs = with pkgs; [
          tmux
          procps
          coreutils
        ];
        text = builtins.readFile ./_files/xsession/tmux-kill-server.sh;
      };
    in {
      home.packages = with pkgs; [
        acpi
        arandr
        blueman
        picom
        xsecurelock
        xss-lock
        xclip
        xmodmap
        xrandr
        xrdb
        xsetroot
        psmisc # killall, used by ~/.config/polybar/launch.sh to restart the bar
        xkbcomp
        setxkbmap
        xmessage # useful when recompiling xmonad in case of errors
        alsa-utils
        brightnessctl
        haskellPackages.greenclip
        dmenu
        dunst
        flameshot
        fzf
        polybar
        rofi
        pasystray
        pwvucontrol
        lxappearance
        gopass # rofiPass binding in xmonad.hs
      ];

      xdg.configFile = {
        "xmonad/xmonad.hs".source = ./_files/xmonad/xmonad.hs;
        "xmonad/scripts" = {
          source = ./_files/xmonad/scripts; # scripts are +x in git
          recursive = true;
        };
        "dunst/dunstrc".source = ./_files/dunst/dunstrc;
        "picom/picom.conf".source = ./_files/picom/picom.conf;
        "flameshot/flameshot.ini".source = ./_files/flameshot/flameshot.ini;
        "greenclip.toml".source = greenclipConfig;
        # xmonad.hs: spawnOnce "$HOME/.config/polybar/launch.sh --forest"
        "polybar" = {
          source = pkgs.polybar-themes;
          # Store files are immutable: polybar's -r (inotify) never fires on switch
          onChange = ''
            ${pkgs.procps}/bin/pkill -USR1 -x polybar || true
          '';
        };
      };

      xsession = {
        enable = true;
        # xmonad returns on quit (mod+shift+q), not on restart (exec in place):
        # the next line runs at logout only, before graphical-session.target stops.
        windowManager.command = ''
          xmonad
          ${lib.getExe tmuxKillServer}
        '';
        # Store paths substituted into the file's placeholders
        initExtra =
          builtins.replaceStrings
          ["@dimmer@" "@locker@"]
          [
            "${pkgs.xsecurelock}/libexec/xsecurelock/dimmer"
            (lib.getExe lockWithFingerprint)
          ]
          (builtins.readFile ./_files/xsession/init.sh);
      };

      # Polkit authentication agent: xmonad has none, so 1Password's "Unlock using
      # system authentication" failed (FailedSystemAuthenticationChallenge). Shows
      # the password / fingerprint prompt (modules/nixos/fingerprint.nix).
      services.polkit-gnome.enable = true;

      # Guix home shepherd services
      systemd.user.services.greenclip = {
        Unit = {
          Description = "Greenclip clipboard manager daemon";
          After = ["graphical-session.target"];
          PartOf = ["graphical-session.target"];
          # Config is only read at startup
          X-Restart-Triggers = ["${greenclipConfig}"];
        };
        Service = {
          ExecStart = "${pkgs.haskellPackages.greenclip}/bin/greenclip daemon";
          Restart = "on-failure";
        };
        Install.WantedBy = ["graphical-session.target"];
      };
    };
  };
}
