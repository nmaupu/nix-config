{
  den,
  lib,
  ...
}: {
  den.aspects.server-test = {
    includes = with den.aspects; [
      den.batteries.hostname
      servers.test-vm # Include sops

      servers.base
      servers.update-system
      servers.zsh
      openssh
      servers.k3s
    ];

    nixos = {config, ...}: {
      system.stateVersion = "26.11";

      sops.secrets.k3s_cluster_token.sopsFile = ../../secrets/test-vm.yaml;
      services.k3s.tokenFile = config.sops.secrets.k3s_cluster_token.path;
    };
  };

  # Host config is not available in settings
  den.hosts.x86_64-linux.server-test.settings = {
    servers.update-system = {
      onCalendar = "*-*-* 03:15:00";
    };

    servers.k3s = {
      role = "server";
      nodeLabels = ["role=nas"];
      disabledComponents = ["traefik" "servicelb" "local-storage"];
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
