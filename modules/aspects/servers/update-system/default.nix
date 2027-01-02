{
  den,
  lib,
  ...
}: {
  # Only possible because of ../../_settings-type.nix
  den.aspects.servers.update-system.settings = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to enable the automatic update timer. The update-system script remains available manually.";
    };

    hcPingUUID = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "healthchecks.io check UUID for the heartbeat timer. Leave empty to disable heartbeat.";
    };

    onCalendar = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* 00/6:00:00";
      description = "systemd OnCalendar expression for the update timer";
    };
  };

  den.aspects.servers.update-system.nixos = {
    pkgs,
    host,
    ...
  }: let
    cfg = host.settings.servers.update-system;

    updateSystemPkg = pkgs.writeShellScriptBin "update-system" ''
      set -e
      cd /root/auto-home
      ${pkgs.git}/bin/git fetch --all
      ${pkgs.git}/bin/git reset --hard origin/master
      ${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ./nix#${host.hostName}
    '';
  in {
    environment.systemPackages = [updateSystemPkg];

    systemd.services.update-system = {
      description = "Auto-update NixOS system configuration";
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        Environment = "PATH=/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin";
      };
      script = "${updateSystemPkg}/bin/update-system";
    };

    systemd.timers.update-system = lib.mkIf cfg.enable {
      description = "Daily NixOS system update";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = cfg.onCalendar;
        Persistent = true;
      };
    };

    systemd.services.hc-heartbeat = lib.mkIf (cfg.hcPingUUID != "") {
      description = "Ping healthchecks.io to signal machine is alive";
      serviceConfig = {
        Type = "oneshot";
        User = "root";
      };
      script = ''
        ${pkgs.curl}/bin/curl -fsS --retry 3 https://hc-ping.com/${cfg.hcPingUUID} > /dev/null
      '';
    };

    systemd.timers.hc-heartbeat = lib.mkIf (cfg.hcPingUUID != "") {
      description = "Heartbeat ping to healthchecks.io every 10 minutes";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "1min";
        OnUnitActiveSec = "10min";
      };
    };
  };
}
