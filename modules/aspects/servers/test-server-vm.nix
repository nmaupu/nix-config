{lib, ...}: {
  den.aspects.test-server-vm = {
    ## Testing VM aspect
    # NIX_DISK_IMAGE="$(mktemp -d)/test.qcow2" \
    #   nix run "path:.#nixosConfigurations.my-system.config.system.build.vm"
    # Exit with:
    # 'poweroff'
    nixos.virtualisation.vmVariant = {
      virtualisation.graphics = false;
      services.getty.autologinUser = "root";

      # Override update-system
      systemd.services.update-system.script = lib.mkForce ''
        echo "update-system smoke test"
      '';

      # Disable timers and service calling external APIs
      systemd.services.hc-heartbeat.enable = false;
      systemd.timers.hc-heartbeat.enable = false;
    };
  };
}
