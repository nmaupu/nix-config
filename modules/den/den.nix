{inputs, ...}: let
  arch = "x86_64-linux";
in {
  imports = [inputs.den.flakeModule];

  # Entities: what exists.
  den.hosts.${arch}.nmaupu-laptop = {
    users.nmaupu.syncthing = true;
    svc-fwupd = true;
  };

  den.homes.${arch}."nmaupu@nmaupu-laptop" = {
    pkgs = import inputs.nixpkgs {
      system = arch;
      overlays = [(import ../../pkgs)];
      config.allowUnfree = true;
    };
  };
}
