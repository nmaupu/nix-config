{
  den,
  lib,
  ...
}: {
  ## Testing VM aspect
  # NIX_DISK_IMAGE="$(mktemp -d)/test.qcow2" \
  #   nix run "path:.#nixosConfigurations.my-system.config.system.build.vm"
  # Exit with:
  # 'poweroff'
  den.aspects.test-vm = {
    graphics ? true,
    extraVmAttrs ? {},
    testUsers ? [],
    ...
  }: {
    includes = [den.aspects.sops];

    nixos.virtualisation.vmVariant = {config, ...}:
      lib.recursiveUpdate
      {
        virtualisation.graphics = graphics;
        services.getty.autologinUser = "root";

        # Set password to test for all given testUsers
        users.users = lib.genAttrs testUsers (u: {password = "test";});

        # The QEMU guest does not have the physical host's hibernation device.
        boot.resumeDevice = lib.mkForce "";
      }
      extraVmAttrs;
  };

  den.aspects.servers.test-vm = den.aspects.test-vm {
    graphics = false;
    extraVmAttrs = {
      # Override update-system
      systemd.services.update-system.script = lib.mkForce ''
        echo "update-system smoke test"
      '';

      # Disable timers and service calling external APIs
      systemd.services.hc-heartbeat.enable = false;
      systemd.timers.hc-heartbeat.enable = false;
      services.tailscale.enable = false;

      boot.initrd.availableKernelModules = ["qemu_fw_cfg"];

      virtualisation = {
        cores = 4;
        memorySize = 4096;
        diskSize = 8192;
      };

      sops = {
        useSystemdActivation = true;
        age = {
          keyFile = "/run/credentials/@system/sops-age";
          sshKeyPaths = lib.mkForce [];
        };
      };
    };
  };
}
