{den, ...}: {
  den.aspects.work = {
    includes = [den.aspects.k8s];
    homeManager = {pkgs, ...}: let
      gcloud = pkgs.google-cloud-sdk.withExtraComponents (
        with pkgs.google-cloud-sdk.components; [
          gke-gcloud-auth-plugin
          minikube
        ]
      );
    in {
      home.packages = with pkgs; [
        argocd
        docker-compose
        gcloud
        git-secret
        kubectl-view-allocations
        skaffold
        skopeo
        sops
        temporal-cli
        terragrunt
        vault
      ];
    };
  };
}
