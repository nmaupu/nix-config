{
  den,
  lib,
  ...
}: {
  den.aspects.update-system-test = {
    includes = with den.aspects; [
      den.batteries.hostname
      servers.test-vm
      servers.update-system
      servers.zsh
      openssh
      servers.nma-test-sops
    ];
    nixos.system.stateVersion = "26.11";
  };

  den.hosts.x86_64-linux.update-system-test.settings = {
    servers.update-system = {
      onCalendar = "*-*-* 03:15:00";
    };
  };
}
