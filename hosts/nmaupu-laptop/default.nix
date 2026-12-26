{
  imports = [
    ./hardware.nix
    ./disko.nix
    ../../modules/nixos
  ];

  networking.hostName = "nmaupu-laptop";

  # Do not change after install (see NixOS manual, "stateVersion").
  system.stateVersion = "26.11";
}
