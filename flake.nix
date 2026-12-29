{
  description = "nmaupu's NixOS + Home Manager configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative disk layout (LUKS2 > LVM). Only acts when `disko` is run
    # explicitly, see README.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware";

    # Prebuilt weekly nix-index database: `nix-locate` (guix locate) and
    # `,` (comma) without running nix-index locally.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    den.url = "github:denful/den";
    import-tree.url = "github:vic/import-tree";

    llm-agents.url = "github:numtide/llm-agents.nix";

    workmux.url = "github:raine/workmux";

    devenv.url = "github:cachix/devenv";
  };

  outputs = {
    self,
    nixpkgs,
    import-tree,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    overlays = [(import ./pkgs)];

    denCfg =
      (nixpkgs.lib.evalModules {
        specialArgs = {inherit inputs;};
        modules = [(import-tree ./modules)];
      }).config;
  in {
    inherit (denCfg.flake) nixosConfigurations homeConfigurations;

    # Expose custom packages: e.g. `nix build .#polybar-themes`
    packages.${system} = let
      pkgs = import nixpkgs {
        inherit system overlays;
        config.allowUnfree = true;
      };
    in {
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

    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;
  };
}
