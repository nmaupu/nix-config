{
  den.aspects.imaging.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      gimp
      gthumb
      imagemagick
    ];
  };
}
