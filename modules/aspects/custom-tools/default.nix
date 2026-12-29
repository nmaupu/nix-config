{
  inputs,
  lib,
  ...
}: let
  reposList = [
    "pennyvat"
    "airbnb-invoice-generator"
  ];
  fInputs = lib.genAttrs reposList (repo: {
    url = "github:nmaupu/${repo}";
  });
in {
  flake-file.inputs = fInputs;

  den.aspects.custom-tools.homeManager = {pkgs, ...}: {
    home.packages = builtins.map (repo: inputs.${repo}.packages.${pkgs.stdenv.hostPlatform.system}.default) reposList;
  };
}
