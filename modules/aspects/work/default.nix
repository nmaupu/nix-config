{den, ...}: {
  # Aspect specific to work
  den.aspects.work = {
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        git-secret
        skaffold
        sops
        temporal-cli
        terragrunt
        vault
      ];
    };
  };
}
