# System services: network, printing, power, misc daemons.
{pkgs, ...}: {
  programs.nm-applet.enable = true;

  services = {
    # Printing / scanning
    printing = {
      enable = true;
      webInterface = true;
      drivers = with pkgs; [
        brlaser
        cups-filters
      ];
    };

    # Desktop plumbing (udisks, upower, ...)
    udisks2.enable = true;
    upower.enable = true;
    accounts-daemon.enable = true;
    colord.enable = true;
    geoclue2.enable = true;
    gvfs.enable = true;
    dbus.enable = true;

    # udev rules: brightnessctl (video group), MTP devices
    udev.packages = with pkgs; [
      brightnessctl
      libmtp
    ];

    # Power & thermal
    thermald.enable = true;
    tlp = {
      enable = true;
      settings = {
        CPU_BOOST_ON_AC = 1;
        WIFI_PWR_ON_BAT = "on";
      };
    };
    power-profiles-daemon.enable = false; # conflicts with tlp

    # Firmware updates (ThinkPad)
    fwupd.enable = true;

    syncthing = {
      enable = true;
      user = "nmaupu";
      dataDir = "/home/nmaupu";
    };
  };

  hardware = {
    sane.enable = true;
    usb-modeswitch.enable = true;
  };

  security.polkit.enable = true;
}
