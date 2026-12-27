{
  den.aspects.nmaupu-laptop.nixos = {pkgs, ...}: {
    boot = {
      # Guix was on a 7.x kernel; Lunar Lake graphics/wifi want something recent.
      kernelPackages = pkgs.linuxPackages_latest;

      initrd = {
        availableKernelModules = [
          "xhci_pci"
          "thunderbolt"
          "nvme"
          "usb_storage"
          "sd_mod"
        ];
        kernelModules = ["dm-snapshot"];
        # LVM on top of LUKS: activate the VG in the initrd
        services.lvm.enable = true;
      };

      kernelModules = ["kvm-intel"];
      extraModulePackages = [];

      # boot.resumeDevice (hibernation) is set by disko from the swap LV (/dev/nixos/swap)

      loader = {
        # systemd-boot with the ESP on /boot. Guix used GRUB with /boot on the
        # encrypted root (which is why the LUKS header was pbkdf2 for GRUB).
        # With the kernels on the ESP, LUKS2 can use argon2id and we only unlock once.
        systemd-boot = {
          enable = true;
          configurationLimit = 8;
        };
        efi.canTouchEfiVariables = true;
      };
    };
  };
}
