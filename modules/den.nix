{inputs, ...}: let
  archLinux64 = "x86_64-linux";
in {
  imports = [inputs.den.flakeModule];

  # Entities: what exists.
  den.hosts.${archLinux64}.nmaupu-laptop = {
    users.nmaupu = {
      isTrusted = true;
      syncthing = true;
      allowVirtualisation = true;
      allowPrinting = true;
      allowKeyboardConfiguration = true;
    };
  };

  den.homes.${archLinux64}."nmaupu@nmaupu-laptop" = {
    pkgs = import inputs.nixpkgs {
      system = archLinux64;
      overlays = [(import ../pkgs)];
      config.allowUnfree = true;
    };
  };
}
