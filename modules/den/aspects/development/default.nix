{den, ...}: {
  # Dev tooling (non work-specific): toolchains, goenv/tfenv, gpg.
  den.aspects.development = {
    includes = [
      den.aspects.pi
      den.aspects.tmux
    ];
    homeManager = {
      pkgs,
      config,
      ...
    }: let
      goenvRoot = ".local/goenv";
      goenvData = ".local/goenv-data";
      tfenvData = ".local/tfenv-data";
    in {
      home.packages = with pkgs; [
        android-studio
        android-tools
        binutils
        cargo
        cmake
        devenv
        gcc
        gnumake
        gnupg
        go-jsonnet
        ollama
        openjdk
        pinentry-rofi
        pkg-config
        pre-commit
        protobuf
        proxychains-ng
        rustc
        tfenv
      ];

      xdg.configFile."workmux/config.yaml".source = ./_files/workmux/config.yaml;

      home.sessionVariables = {
        TFENV_CONFIG_DIR = "${config.home.homeDirectory}/${tfenvData}";
        GOENV_ROOT = "${config.home.homeDirectory}/${goenvData}";
      };

      # goenv needs a directory literally named "goenv" (see pkgs/goenv.nix);
      # ~/.local/goenv/bin is on PATH (shells.nix)
      home.file."${goenvRoot}".source = pkgs.goenv;

      services.gpg-agent = {
        enable = true;
        enableSshSupport = true;
        pinentry.package = pkgs.pinentry-rofi;
      };
      programs.gpg.enable = true;
    };
  };
}
