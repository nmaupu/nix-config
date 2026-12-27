{den, ...}: {
  den.aspects.work = {
    includes = with den.aspects; [
      docker
      k8s
      gcloud
    ];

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
