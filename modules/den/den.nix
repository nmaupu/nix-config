{inputs, ...}: let
  arch = "x86_64-linux";
  user = "nmaupu";
  hostname = "nmaupu-laptop";
in {
  imports = [inputs.den.flakeModule];

  # Entities: what exists.
  den.hosts.${arch}.${hostname} = {};
  den.homes.${arch}."${user}@${hostname}" = {
    pkgs = import inputs.nixpkgs {
      system = arch;
      overlays = [(import ../../pkgs)];
      config.allowUnfree = true;
    };
  };
}
