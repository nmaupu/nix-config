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
  den.aspects.servers.test-vm = {
    includes = [den.aspects.sops];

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

      # Mount host's ~/.config/sops/test-vm into /run/sops-vm-key inside the QEMU guest
      virtualisation.sharedDirectories.sops-key = {
        source = "$HOME/.config/sops/test-vm";
        target = "/run/sops-vm-key";
      };
    };

    nixos.sops = {
      # Use lib.mkForce to override sshKeyPaths defined in your base sops aspect
      age.sshKeyPaths = lib.mkForce [];
      age.keyFile = "/run/sops-vm-key/key.txt";
    };
  };

  den.aspects.servers.nma-test-sops.nixos = {config, ...}: {
    sops.secrets.telegram_token = {
      sopsFile = ../../../secrets/bastion.yaml;
    };

    sops.templates.hello = {
      path = "/etc/hello.txt";
      owner = "root";
      mode = "0400";
      content = ''
        api_key="${config.sops.placeholder.telegram_token}"
      '';
    };
  };
}
