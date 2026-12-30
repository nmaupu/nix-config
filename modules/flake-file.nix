{inputs, ...}: {
  imports = [inputs.flake-file.flakeModules.flake];

  flake-file = {
    description = "nmaupu's NixOS + Home Manager configuration";

    # This is the default but keep it here to make things clear
    # https://flake-file.denful.dev/guides/outputs/#the-default
    outputs = "inputs: import ./outputs.nix inputs";

    formatter = pkgs: pkgs.alejandra;

    inputs = {
      nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

      home-manager = {
        url = "github:nix-community/home-manager";
        inputs.nixpkgs.follows = "nixpkgs";
      };

      sops-nix = {
        url = "github:mic92/sops-nix";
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
      flake-file.url = "github:denful/flake-file";
      import-tree.url = "github:vic/import-tree";
    };
  };
}
