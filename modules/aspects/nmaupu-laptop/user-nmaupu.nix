{
  inputs,
  den,
  ...
}: {
  # User for this host
  den.aspects."nmaupu@nmaupu-laptop" = {
    includes = with den.aspects; [
      den.batteries.define-user # home.username + home.homeDirectory derived from the home's name
      den.batteries.primary-user # isNormalUser, wheel, networkmanager
      (den.batteries.user-shell "zsh") # shell + programs.zsh.enable

      base
      container-tools
      desktop
      development
      editor
      gcloud
      git
      imaging
      k8s
      openvpn-client
      shells
      virtualisation
      wm
      work
    ];

    user = {
      description = "Nicolas Maupu";
      extraGroups = ["tty" "input"];
    };

    homeManager = {pkgs, ...}: {
      # Do not change after install.
      home.stateVersion = "26.11";

      xdg.enable = true;
      programs.home-manager.enable = true;
    };
  };
}
