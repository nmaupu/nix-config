# Equivalent of (nmaupu home-services base): everyday packages.
# (qwerty-fr layout: services.xserver.xkb in modules/nixos/desktop.nix)
{ pkgs, config, inputs, ... }:

{
  home.packages = (with pkgs; [
    bash-completion
    bc
    dig
    curl
    evince
    lm_sensors
    firefox
    git
    htop
    jq
    keep-presence # custom (pkgs/)
    lftp
    neovim
    nodejs # npm, needed for pi and some lsp servers
    p7zip
    perl
    python3
    python3Packages.pip
    python3Packages.requests
    uv # python tools: `uv tool install ruff`, venvs with `uv venv` (replaces pipx)
    openvpn
    qutebrowser
    ripgrep
    fd
    rclone
    rsync
    recutils
    slack
    strace
    tig
    tree
    ungoogled-chromium
    google-chrome
    unrar
    unzip
    yq-go
    fontconfig
    telegram-desktop
    zoom-us
  ]) ++ (with inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
    [ tuicr ]);

  # guix locate -> `nix-locate bin/foo`; `, foo` runs foo without installing it.
  # Database comes prebuilt from the nix-index-database flake input (module
  # imported in flake.nix). Also installs zsh's command-not-found handler.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;

  xdg.configFile = {
    "nvim/init.vim".source = ../../files/nvim/init.vim;
    # diff watch on (workmux `tuicr` window), no update check
    "tuicr/config.toml".source = ../../files/tuicr/config.toml;
  };

  # npm global installs (pi, ...) go to ~/.npm-global (on PATH, see shells.nix)
  home.file.".npmrc".text = ''
    prefix=${config.home.homeDirectory}/.npm-global
  '';
}
