{
  inputs,
  den,
  ...
}: {
  # User for this host
  den.aspects."nmaupu@nmaupu-laptop" = {
    includes = with den.aspects; [
      den.batteries.define-user # home.username + home.homeDirectory derived from the home's name
      base
      development
      editor
      gcloud
      git
      imaging
      k8s
      shells
      virtualisation
      wm
      work
    ];

    homeManager = {pkgs, ...}: {
      # Do not change after install.
      home.stateVersion = "26.11";

      xdg.enable = true;
      programs.home-manager.enable = true;

      home.packages = with pkgs; [
        sops
        vault
      ];
    };
  };
}
