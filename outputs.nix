{
  nixpkgs,
  import-tree,
  ...
} @ inputs: let
  system = "x86_64-linux";
  pkgs = import nixpkgs {
    inherit system;
    overlays = [(import ./pkgs)];
    config.allowUnfree = true;
  };

  cfg =
    (nixpkgs.lib.evalModules {
      specialArgs = {inherit inputs;};
      modules = [(import-tree ./modules)];
    }).config;
in {
  inherit (cfg.flake) nixosConfigurations homeConfigurations;

  # Expose custom packages: e.g. `nix build .#polybar-themes`.
  packages.${system} = {
    inherit
      (pkgs)
      polybar-themes
      polybar-themes-fonts
      goenv
      keep-presence
      pi-extensions
      anthropic-skills
      ;
  };

  apps.${system}.write-flake = {
    type = "app";
    program = nixpkgs.lib.getExe (cfg.flake-file.apps.write-flake pkgs);
    meta.description = "Regenerate flake.nix from the module declarations";
  };

  checks.${system}.check-flake-file = cfg.flake-file.check-flake-file pkgs;
  formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;
}
