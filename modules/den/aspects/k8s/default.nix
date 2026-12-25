{
  den.aspects.k8s = {
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        argocd
        k9s
        kind
        krew # plugins land in ~/.krew (on PATH)
        kubectl
        kubernetes-helm
      ];
    };
  };
}
