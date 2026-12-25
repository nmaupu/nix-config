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
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    disko,
    nixos-hardware,
    workmux,
    import-tree,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    overlays = [(import ./pkgs)];

    denCfg =
      (nixpkgs.lib.evalModules {
        specialArgs = {inherit inputs;};
        modules = [(import-tree ./modules/den)];
      }).config;

    mkHost = hostname:
      nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {inherit inputs;};
        modules = [
          {nixpkgs.overlays = overlays;}
          disko.nixosModules.disko
          ./hosts/${hostname}
          denCfg.den.hosts.${system}.${hostname}.mainModule
        ];
      };
  in {
    nixosConfigurations = {
      nmaupu-laptop = mkHost "nmaupu-laptop";
    };

    # User config, applied on its own with `update-home` (not part of the
    # NixOS system: no home-manager NixOS module).
    homeConfigurations."nmaupu@nmaupu-laptop" = home-manager.lib.homeManagerConfiguration {
      pkgs = import nixpkgs {
        inherit system overlays;
        config.allowUnfree = true;
      };
      extraSpecialArgs = {inherit inputs;};
      modules = [
        inputs.nix-index-database.homeModules.nix-index
        ./modules/home
        denCfg.den.homes.${system}."nmaupu@nmaupu-laptop".mainModule
      ];
    };

    # Expose custom packages: `nix build .#polybar-themes`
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

    formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
  };
}
