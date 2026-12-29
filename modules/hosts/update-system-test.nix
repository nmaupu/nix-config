{
  den,
  lib,
  ...
}: {
  den.aspects.update-system-test = {
    includes = [
      den.batteries.hostname
      den.aspects.test-server-vm
      den.aspects.update-system
    ];
    nixos.system.stateVersion = "26.11";
  };

  den.hosts.x86_64-linux.update-system-test.settings.update-system = {
    onCalendar = "*-*-* 03:15:00";
  };
}
