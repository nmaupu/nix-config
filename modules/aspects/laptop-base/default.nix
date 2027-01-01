{lib, ...}: {
  den.schema.user.options.isTrusted = lib.mkEnableOption "add user to nixos.nix.trusted-users";

  den.schema.host.options.timezone = lib.mkOption {
    type = lib.types.str;
    default = "Europe/Paris";
  };

  den.aspects.laptop-base = {host, ...}: {
    includes = [
      ({user, ...}:
        lib.optionalAttrs user.isTrusted {
          nixos.nix.settings.trusted-users = [user.userName];
        })
    ];

    nixos = {pkgs, ...}: {
      nixpkgs.config.allowUnfree = true;

      time.timeZone = host.timezone;

      nix = {
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          # Lets ~/.config/nix/nix.conf add substituters/netrc-file (work caches)
          # cache.nixos.org (+ key) is the NixOS default, nothing to add here.
          auto-optimise-store = true;
        };

        # Nix store GC
        # Can be overriden directly in the host aspect if needed
        gc = {
          automatic = lib.mkDefault true;
          dates = lib.mkDefault "05:00";
          options = lib.mkDefault "--delete-older-than 60d";
        };
      };

      # Needed for zsh as login shell (sets up /etc/zshrc, completions path, ...)
      programs.zsh.enable = true;

      console.keyMap = "us";

      # Run unpatched dynamic binaries (goenv's go toolchains, tfenv's terraform,
      # npm prebuilt natives such as pi-lens' ast-grep, ...). Replaces the Guix
      # LD_LIBRARY_PATH wrappers.
      programs.nix-ld = {
        enable = true;
        libraries = with pkgs; [
          stdenv.cc.cc.lib
          zlib
          openssl
          libxml2
          icu
        ];
      };

      programs.dconf.enable = true;

      environment.systemPackages = with pkgs; [
        bluez
        brightnessctl
        exfat
        file
        git
        gvfs
        libva-utils
        lvm2
        ntfs3g
        nfs-utils
        vim
        wget
        curl
        usbutils
        pciutils
      ];

      # /bin/bash for scripts hardcoding it (Guix: extra-special-file "/bin/bash")
      # NixOS already provides /bin/sh and /usr/bin/env. /bin is a symlink to
      # usr/bin, so target /usr/bin directly: an extra entry in a real /bin breaks
      # the 'binsh' activation snippet (rmdir /.bin.tmp) on the /bin -> usr/bin
      # migration.
      systemd.tmpfiles.rules = [
        "L+ /usr/bin/bash - - - - ${pkgs.bash}/bin/bash"
      ];
    };
  };
}
