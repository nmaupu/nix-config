# ThinkPad X1 Carbon Gen 13 (21NSCTO1WW), Intel Core Ultra 7 258V (Lunar Lake),
# Arc 140V iGPU, Intel BE200 Wi-Fi 7, 32GB RAM, 1TB NVMe (upgraded to Samsung SSD 9100 Pro, NVMe 2.0 PCIe 5.0x4 2To)
#
# Filesystems, LUKS and LVM are declared in ./_disko.nix (single source of
# truth for the disk layout); disko generates fileSystems / swapDevices /
# boot.initrd.luks from it.
{
  config,
  inputs,
  den,
  lib,
  ...
}: {
  den.aspects.nmaupu-laptop = let
    homeVM = config.flake.homeConfigurations."nmaupu@nmaupu-laptop";

    # All users receive those default group on this system
    defaultGroups = {user, ...}: {
      nixos.users.users.${user.userName}.extraGroups = ["tty" "input"];
    };
  in {
    includes = with den.aspects; [
      den.batteries.hostname
      defaultGroups

      locales
      laptop-base

      audio
      bluetooth
      devenv
      fingerprint
      fwupd
      laptop-services
      netdata
      networking
      onepassword
      printing
      syncthing
      virtualisation
      wm

      (test-vm {
        testUsers = ["nmaupu"];
        extraVmAttrs = {
          virtualisation = {
            # The first XMonad login compiles and links the user's configuration.
            memorySize = 4096;
            cores = 4;
            diskSize = 8192;
          };

          # Activate home when starting
          systemd.services.vm-home-nmaupu = {
            description = "Activate Home Manager for nmaupu in the VM";
            requiredBy = ["display-manager.service"];
            before = ["display-manager.service"];
            requires = ["nix-daemon.socket"];
            after = ["nix-daemon.socket"];

            unitConfig.RequiresMountsFor = "/home/nmaupu";
            path = [homeVM.pkgs.nix];
            environment.QT_QPA_PLATFORM = "offscreen";

            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              User = "nmaupu";
              ExecStart = "${homeVM.activationPackage}/activate";
            };
          };
        };
      })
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
