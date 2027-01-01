{lib, ...}: {
  den.aspects.servers.base.nixos = {pkgs, ...}: let
    autoHomeRepo = https://github.com/nmaupu-org/auto-home.git;
  in {
    environment.variables.EDITOR = "vim";

    environment.systemPackages = with pkgs; [
      age
      dnsutils
      git
      inetutils
      jq
      k9s
      sops
      ssh-to-age
      tree
      vim
    ];

    services.journald.settings.Journal.Storage = "persistent";

    # Capture kernel crash dumps into /var/crash for post-mortem analysis
    boot.crashDump.enable = true;

    # Hardware watchdog: systemd pets /dev/watchdog every 30s.
    # If the system freezes (D-state hang, deep C-state, any cause), the
    # hardware timer fires independently of the CPU and hard-resets the machine.
    # This works even when NMI watchdog is blind (e.g. Intel C10 state).
    systemd.settings.Manager.RuntimeWatchdogSec = "60s";
    # During shutdown/reboot, systemd-shutdown resets the watchdog to the
    # hardware max (10min for iTCO_wdt). Cap it so a hang in the kernel
    # reboot path (e.g. NIC/iSCSI driver not releasing) triggers a hard reset
    # within 2 minutes instead of waiting the full hardware timeout.
    systemd.settings.Manager.RebootWatchdogSec = "120s";

    # Reboot automatically after a kernel panic (10s delay)
    boot.kernel.sysctl."kernel.panic" = 10;
    boot.kernel.sysctl."kernel.panic_on_oops" = 1;
    # Reboot on soft lockup, hard lockup, or hung task (otherwise the machine freezes silently)
    boot.kernel.sysctl."kernel.softlockup_panic" = 1;
    boot.kernel.sysctl."kernel.hung_task_panic" = 1;
    # Hard lockup: CPU completely stuck, NMI watchdog fires — also trigger a panic
    boot.kernel.sysctl."kernel.hardlockup_panic" = 1;

    nix.settings.experimental-features = ["nix-command" "flakes"];
    nix.settings.download-buffer-size = 524288000; # 500MiB

    nix.gc = {
      automatic = lib.mkDefault true;
      dates = lib.mkDefault "weekly";
      options = lib.mkDefault "--delete-older-than 30d";
    };
    nix.settings.auto-optimise-store = true;

    sops.age.sshKeyPaths = lib.mkDefault ["/etc/ssh/ssh_host_ed25519_key"];

    # Clone auto-home repo on first boot if not already present
    systemd.services.clone-auto-home = {
      description = "Clone auto-home repository";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target"];
      wants = ["network-online.target"];
      unitConfig.ConditionPathExists = "!/root/auto-home";
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        RemainAfterExit = true;
      };
      script = ''
        ${pkgs.git}/bin/git clone ${autoHomeRepo} /root/auto-home
      '';
    };
  };
}
