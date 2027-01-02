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

  # Host config is not available in settings
  den.hosts.x86_64-linux.server-test.settings = let
    testVmSopsFile = ../../secrets/test-vm.yaml;
  in {
    servers.update-system = {
      onCalendar = "*-*-* 03:15:00";
    };

    servers.k3s = {
      sops.file = testVmSopsFile;
      role = "server";
      nodeLabels = ["role=nas"];
      disabledComponents = ["traefik" "servicelb" "local-storage"];
    };

    tailscale.sops.file = testVmSopsFile;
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
