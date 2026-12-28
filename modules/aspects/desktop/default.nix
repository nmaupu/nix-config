{
  den.aspects.desktop.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      evince
      firefox
      google-chrome
      qutebrowser
      rclone
      slack
      telegram-desktop
      ungoogled-chromium
      zoom-us
    ];
  };
}
