{lib, ...}: {
  den.aspects.tailscale.settings = {
    sops = lib.mkOption {
      description = "SOPS source for the tailscale auth key.";
      default = {};
      type = lib.types.submodule {
        options = {
          file = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Path to the encrypted SOPS file. Null means no SOPS-managed token.";
          };

          authKeyName = lib.mkOption {
            type = lib.types.str;
            default = "tailscale_auth_key";
            description = "Name of the auth key entry in the SOPS file.";
          };
        };
      };
    };
  };

  den.aspects.tailscale.nixos = {
    host,
    config,
    ...
  }: let
    cfg = host.settings.tailscale;
  in {
    sops.secrets.${cfg.sops.authKeyName}.sopsFile = cfg.sops.file;

    services.tailscale = {
      enable = lib.mkDefault true;
      authKeyFile = lib.mkIf (cfg.sops.file != null) config.sops.secrets.${cfg.sops.authKeyName}.path;
    };

    networking.firewall = {
      enable = true;
      trustedInterfaces = ["tailscale0"];
      allowedTCPPorts = [22];
      allowedUDPPorts = [config.services.tailscale.port];
    };
  };
}
