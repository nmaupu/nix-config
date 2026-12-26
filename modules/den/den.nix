{inputs, ...}: let
  arch = "x86_64-linux";
in {
  imports = [inputs.den.flakeModule];

  # Entities: what exists.
  den.hosts.${arch}.nmaupu-laptop = {};
  den.homes.${arch}."nmaupu@nmaupu-laptop" = {};
}
