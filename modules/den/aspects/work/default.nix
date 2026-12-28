{den, ...}: {
  # Aspect specific to work
  den.aspects.work = {
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        git-secret
        skaffold
        temporal-cli
        terragrunt
      ];
    };
  };
}
