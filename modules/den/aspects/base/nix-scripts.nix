{
  den.aspects.nix-scripts = {
    homeManager = {
      inputs,
      pkgs,
      ...
    }: let
      header =
        builtins.replaceStrings ["@nix_config_dir@"] ["$HOME/work/perso/nix-config"]
        (builtins.readFile ./_files/header);

      update-nix = pkgs.writeShellApplication {
        name = "update-nix";
        runtimeInputs = with pkgs; [git nix];
        text = builtins.replaceStrings ["@header@"] [header] (builtins.readFile ./_files/update-nix);
      };

      update-home = pkgs.writeShellApplication {
        name = "update-home";
        runtimeInputs = [
          pkgs.nvd
          inputs.home-manager.packages.${pkgs.stdenv.hostPlatform.system}.default
        ];
        text = builtins.replaceStrings ["@header@"] [header] (builtins.readFile ./_files/update-home);
      };

      update-system = pkgs.writeShellApplication {
        name = "update-system";
        runtimeInputs = [pkgs.nvd];
        runtimeEnv = {
          UPDATE_HOME = update-home;
        };
        text = builtins.replaceStrings ["@header@"] [header] (builtins.readFile ./_files/update-system);
      };
    in {
      home.packages = [
        update-nix
        update-home
        update-system
      ];
    };
  };
}
