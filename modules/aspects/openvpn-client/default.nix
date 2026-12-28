{
  den.aspects.openvpn-client.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      openvpn
    ];
  };
}
