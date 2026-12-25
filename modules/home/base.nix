# Equivalent of (nmaupu home-services base): everyday packages.
# (qwerty-fr layout: services.xserver.xkb in modules/nixos/desktop.nix)
{
  pkgs,
  config,
  inputs,
  ...
}: {
  home.packages = with pkgs; [
    bash-completion
    keep-presence # custom (pkgs/)
  ];

  # guix locate -> `nix-locate bin/foo`; `, foo` runs foo without installing it.
  # Database comes prebuilt from the nix-index-database flake input (module
  # imported in flake.nix). Also installs zsh's command-not-found handler.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;

  # npm global installs (pi, ...) go to ~/.npm-global (on PATH, see shells.nix)
  home.file.".npmrc".text = ''
    prefix=${config.home.homeDirectory}/.npm-global
  '';
}
