{
  inputs,
  den,
  ...
}: {
  den.aspects.nmaupu-laptop = {
    includes = with den.aspects; [
      audio
    ];

    nixos = {
      nixpkgs.overlays = [(import ../../../pkgs)];
      imports = [
        inputs.disko.nixosModules.disko
        inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-13th-gen
        ../../../hosts/nmaupu-laptop
      ];
    };
  };
}
