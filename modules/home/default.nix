{...}: {
  imports = [
    ./base.nix
    ./shells.nix
    ./wm.nix
  ];

  home = {
    username = "nmaupu";
    homeDirectory = "/home/nmaupu";
    # Do not change after install.
    stateVersion = "26.11";
  };

  xdg.enable = true;

  programs.home-manager.enable = true;
}
