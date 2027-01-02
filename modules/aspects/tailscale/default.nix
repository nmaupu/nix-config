{
  den,
  lib,
  ...
}: let
  sopsSettings = import ../_sops-settings.nix {inherit lib;};
in {
  # Settings will later be available under host.settings.tailscale.sops
  den.aspects.tailscale.settings.sops = sopsSettings.option;

  den.aspects.tailscale.nixos = {
    host,
    config,
    ...
  }: let
    cfg = host.settings.tailscale;
  in
    lib.mkMerge [
      (sopsSettings.mkConfig
        {
          inherit config;
          settings = host.settings.tailscale.sops;
          target = ["services" "tailscale" "authKeyFile"];
        })
      {
        services.tailscale.enable = lib.mkDefault true;

        networking.firewall = {
          enable = lib.mkDefault true;
          trustedInterfaces = ["tailscale0"];
          allowedTCPPorts = [22];
          allowedUDPPorts = [config.services.tailscale.port];
        };
      }
    ];
}
