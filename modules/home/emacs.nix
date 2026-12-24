# Doom Emacs. The doom-emacs script clones doom + the config repo on first run
# (the config must stay writable, so it is not managed by nix).
{ pkgs, ... }:

let
  emacsPkg = (pkgs.emacsPackagesFor pkgs.emacs).emacsWithPackages (epkgs: [
    epkgs.vterm # prebuilt so doom's :term vterm does not need cmake at runtime
  ]);
in
{
  home.packages = with pkgs; [
    # doom deps
    alejandra # nix formatter
    cmake
    delve
    emacsPkg
    fd
    gnumake
    golangci-lint
    gomodifytags
    gopls
    jansson
    libtool
    ripgrep
    rust-analyzer
    sbcl
    shellcheck
    shfmt
    terraform-ls
  ];

  services.emacs = {
    enable = true;
    package = emacsPkg;
    client.enable = true;
    # Start with the X session (graphical-session.target), not at user login:
    # it then gets DISPLAY/XAUTHORITY, needed by xclip (Doom clipboard in
    # terminal frames). Started before them, xclip fails in the daemon.
    startWithUserSession = "graphical";
    # Guix shepherd: emacs --fg-daemon
  };

  home.file.".local/bin/doom-emacs" = {
    source = ../../files/emacs/doom-emacs;
    executable = true;
  };
}
