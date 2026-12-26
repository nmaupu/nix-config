{den, ...}: {
  den.aspects."nmaupu@nmaupu-laptop" = {
    includes = with den.aspects; [
      den.batteries.define-user # home.username + home.homeDirectory derived from the home's name
      base
      development
      editor
      git
      k8s
      shells
      wm
      work
    ];

    homeManager = {
      # Do not change after install.
      home.stateVersion = "26.11";
      xdg.enable = true;
      programs.home-manager.enable = true;
    };
  };
}
