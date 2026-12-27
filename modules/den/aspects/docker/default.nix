{
  den.aspects.docker.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      docker-compose
      skopeo
      dive
    ];
  };
}
