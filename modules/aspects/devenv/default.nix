{inputs, ...}: {
  flake-file.inputs.devenv.url = "github:cachix/devenv";

  den.aspects.devenv.nixos = {pkgs, ...}: {
    # Installing devenv system-wide
    environment.systemPackages = [
      inputs.devenv.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];

    # Trust the upstream cache so devenv doesn't build from scratch
    nix.settings = {
      extra-substituters = ["https://devenv.cachix.org"];
      extra-trusted-public-keys = [
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      ];
    };
  };
}
