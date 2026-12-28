{lib, ...}: {
  den.aspects.networking.nixos = {pkgs, ...}: {
    networking = {
      networkmanager = {
        enable = true;
        plugins = [pkgs.networkmanager-openvpn];
      };
      firewall = {
        enable = true;
        # tailscale
        trustedInterfaces = ["tailscale0"];
        allowedUDPPorts = [41641];
      };
    };

    services = {
      openssh.enable = true;
      tailscale.enable = true;

      # mDNS: resolve .local names (Guix: %mdns-host-lookup-nss)
      avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
      };
    };
  };
}
