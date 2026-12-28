# Equivalent of (nmaupu systems base): locale, user, nix daemon, base packages.
{pkgs, ...}: {
  users = {
    users.nmaupu = {
      isNormalUser = true;
      description = "Nicolas Maupu";
      home = "/home/nmaupu";
      shell = pkgs.zsh;
      group = "users";
      extraGroups = [
        "wheel"
        "networkmanager"
        "tty"
        "input"
        "lp"
        "audio"
        "video"
        "scanner"
      ];
    };
  };
}
