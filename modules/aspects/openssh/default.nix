{
  den,
  lib,
  ...
}: {
  den.aspects.openssh.settings = {
    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether or not to open ports in the firewall";
    };
    permitRootLogin = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether or not to permit root login";
    };
    passwordAuthentication = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether or not to allow password authentication";
    };
  };

  den.aspects.openssh.nixos = {host, ...}: let
    cfg = host.settings.openssh;
  in {
    services.openssh = {
      enable = true;
      openFirewall = cfg.openFirewall;
      settings = {
        PermitRootLogin =
          if cfg.permitRootLogin
          then "yes"
          else "no";
        PasswordAuthentication = cfg.passwordAuthentication;
      };
    };
  };
}
