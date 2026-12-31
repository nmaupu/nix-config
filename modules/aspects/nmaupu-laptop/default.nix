# ThinkPad X1 Carbon Gen 13 (21NSCTO1WW), Intel Core Ultra 7 258V (Lunar Lake),
# Arc 140V iGPU, Intel BE200 Wi-Fi 7, 32GB RAM, 1TB NVMe (upgraded to Samsung SSD 9100 Pro, NVMe 2.0 PCIe 5.0x4 2To)
#
# Filesystems, LUKS and LVM are declared in ./_disko.nix (single source of
# truth for the disk layout); disko generates fileSystems / swapDevices /
# boot.initrd.luks from it.
{
  inputs,
  den,
  ...
}: {
  den.aspects.nmaupu-laptop = let
    # All users receive those default group on this system
    defaultGroups = {user, ...}: {
      nixos.users.users.${user.userName}.extraGroups = ["tty" "input"];
    };
  in {
    includes = with den.aspects; [
      den.batteries.hostname
      defaultGroups

      locales
      nix-base

      audio
      bluetooth
      devenv
      fingerprint
      fwupd
      hw-keyboard
      laptop-services
      netdata
      networking
      onepassword
      printing
      syncthing
      virtualisation
      wm
    ];

    nixos = {
      config,
      lib,
      pkgs,
      ...
    }: {
      nixpkgs.overlays = [(import ../../../pkgs)];

      imports = [
        inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-13th-gen
        inputs.disko.nixosModules.disko
        ./_disko.nix
      ];

      # Do not change after install (see NixOS manual, "stateVersion").
      system.stateVersion = "26.11";
      nixpkgs.hostPlatform = "x86_64-linux";
    };
  };
}
