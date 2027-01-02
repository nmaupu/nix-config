{
  den,
  lib,
  ...
}: {
  den.aspects.server-test = {
    includes = with den.aspects; [
      den.batteries.hostname
      servers.test-vm # Include sops

      netdata
      servers.base
      servers.update-system
      servers.zsh
      openssh
      servers.k3s
      tailscale
    ];

    nixos = {config, ...}: {
      system.stateVersion = "26.11";
    };
  };

  # Host 'config' (parameter) cannot be available in settings directly
  # Override directly in aspect if 'config' is needed
  den.hosts.x86_64-linux.server-test.settings = let
    testVmSopsFile = ../../secrets/test-vm.yaml;
  in {
    servers.update-system = {
      onCalendar = "*-*-* 03:15:00";
      # hcPingUUID = ...;
    };

    servers.k3s = {
      sops = {
        file = testVmSopsFile;
        secretKey = "k3s_cluster_token";
      };
      role = "server";
      nodeLabels = ["role=nas"];
      disabledComponents = ["traefik" "servicelb" "local-storage"];
    };

    # Tailscale is disabled explicitely in test-vm.nix
    tailscale.sops = {
      file = testVmSopsFile;
      secretKey = "tailscale_auth_key";
    };
  };

  # This is a usage example
  den.aspects.servers.nma-test-sops.nixos = {config, ...}: {
    sops.secrets.telegram_token = {
      sopsFile = ../../secrets/bastion.yaml;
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
