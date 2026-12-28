{
  den.aspects.wm.nixos = {pkgs, ...}: let
    # qwerty-fr symbols + a `default` section adding Shift+Escape = ~ on <ESC>
    # and on <CAPS> (CapsLock acts as Escape, replaces the caps:escape option
    # which would otherwise override <CAPS> after us).
    qwertyFrSymbols = pkgs.runCommand "qwerty-fr-symbols" {} ''
      cat ${pkgs.qwerty-fr}/share/X11/xkb/symbols/us_qwerty-fr > $out
      cat >> $out <<'EOF'

      default partial alphanumeric_keys
      xkb_symbols "nmaupu" {
          include "qwerty-fr(qwerty-fr)"
          key <ESC>  { type[Group1] = "TWO_LEVEL", [ Escape, asciitilde ] };
          key <CAPS> { type[Group1] = "TWO_LEVEL", [ Escape, asciitilde ] };
      };
      EOF
    '';
  in {
    services.xserver = {
      enable = true;

      # Server-level keymap: applied to every keyboard, including ones hot-plugged
      # later (e.g. via the monitor's USB hub when switching its input source).
      xkb = {
        layout = "qwerty-fr";
        variant = "";
        model = "thinkpad";
        extraLayouts.qwerty-fr = {
          description = "US keyboard with french symbols - AltGr combination";
          languages = [
            "eng"
            "fra"
          ];
          symbolsFile = qwertyFrSymbols;
        };
      };

      # xmonad installed system-wide so `xmonad --recompile` (mod+ctrl+r) finds ghc and
      # the libraries; the config stays in ~/.config/xmonad/xmonad.hs (home-manager).
      windowManager.xmonad = {
        enable = true;
        enableContribAndExtras = true;
        extraPackages = hp: [
          hp.raw-strings-qq
          hp.regex-base
          hp.regex-tdfa
        ];
      };

      # Session running ~/.xsession (written by home-manager, ./home.nix)
      displayManager.session = [
        {
          manage = "window";
          name = "home-manager";
          start = ''
            ${pkgs.runtimeShell} $HOME/.xsession &
            waitPID=$!
          '';
        }
      ];

      excludePackages = [pkgs.xterm];
    };

    services.displayManager = {
      sddm.enable = true;
      defaultSession = "none+home-manager";
    };

    # Touchpad tapping (Guix xorg InputClass)
    services.libinput = {
      enable = true;
      touchpad.tapping = true;
    };

    # xsecurelock needs a PAM service; xss-lock itself is started from ~/.xsession
    # (keeps the XSECURELOCK_* env vars of the session).
    security.pam.services.xsecurelock = {};

    # gnome-keyring unlocked at login
    services.gnome.gnome-keyring.enable = true;
    security.pam.services.sddm.enableGnomeKeyring = true;

    fonts = {
      enableDefaultPackages = true;
      fontconfig.enable = true;
      packages = with pkgs; [
        nerd-fonts.commit-mono
        nerd-fonts.iosevka
        nerd-fonts.fantasque-sans-mono
        nerd-fonts.noto
        nerd-fonts.droid-sans-mono
        nerd-fonts.terminess-ttf
        nerd-fonts.jetbrains-mono
        source-han-serif
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
        polybar-themes-fonts # custom (pkgs/)
      ];
    };

    environment.systemPackages = with pkgs; [
      xsecurelock
      xss-lock
      xset
      xkbcomp
      xmodmap
      xrandr
      xrdb
      setxkbmap
      xmessage
      lxappearance
    ];
  };
}
