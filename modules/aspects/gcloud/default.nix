{
  den.aspects.gcloud.homeManager = {pkgs, ...}: let
    gcloud = pkgs.google-cloud-sdk.withExtraComponents (
      with pkgs.google-cloud-sdk.components; [
        gke-gcloud-auth-plugin
        minikube
      ]
    );
  in {
    home.packages = [gcloud];
  };
}
