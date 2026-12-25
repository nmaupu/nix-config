{den, ...}: {
  den.aspects.base = {
    includes = [
      den.aspects.nix-scripts
      den.aspects.base-pkgs
    ];

    homeManager = {
      programs.nix-index.enable = true;
      programs.nix-index-database.comma.enable = true;
    };
  };
}
