{
  den.aspects.container-tools.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      docker-compose
      skopeo
      dive
    ];
  };
}
