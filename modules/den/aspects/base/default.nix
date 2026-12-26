{den, ...}: {
  den.aspects.base = {
    includes = [
      den.aspects.nix-scripts
      den.aspects.base-pkgs
    ];

    homeManager = {
      pkgs,
      config,
      inputs,
      ...
    }: {
      # Provides programs.nix-index-database (prebuilt nix-locate / comma db).
      imports = [inputs.nix-index-database.homeModules.nix-index];

      home.packages = with pkgs; [
        bash-completion
        keep-presence
      ];

      # Database comes prebuilt from the nix-index-database flake input (module
      # imported in flake.nix). Also installs zsh's command-not-found handler.
      programs.nix-index.enable = true;
      programs.nix-index-database.comma.enable = true;

      # npm global installs (pi, ...) go to ~/.npm-global (on PATH, see shells.nix)
      home.file.".npmrc".text = ''
        prefix=${config.home.homeDirectory}/.npm-global
      '';
    };
  };
}
