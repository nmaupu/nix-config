{
  den,
  lib,
  ...
}: {
  den.aspects.server-test = {
    includes = with den.aspects; [
      den.batteries.hostname
      servers.update-system
      servers.zsh
      openssh
      servers.nma-test-sops

      servers.test-vm
    ];
    nixos.system.stateVersion = "26.11";
  };

  den.hosts.x86_64-linux.server-test.settings = {
    servers.update-system = {
      onCalendar = "*-*-* 03:15:00";
    };
  };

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
