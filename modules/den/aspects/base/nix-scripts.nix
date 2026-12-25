{
  den.aspects.nix-scripts = {
    homeManager = {
      inputs,
      pkgs,
      ...
    }: let
      header = builtins.readFile (pkgs.replaceVars ./_files/header {
        nix_config_dir = "$HOME/work/perso/nix-config";
      });

      update-nix = pkgs.writeShellApplication {
        name = "update-nix";
        runtimeInputs = with pkgs; [git nix];
        text = builtins.readFile (pkgs.replaceVars ./_files/update-nix {inherit header;});
      };

      update-home = pkgs.writeShellApplication {
        name = "update-home";
        runtimeInputs = [
          pkgs.nvd
          inputs.home-manager.packages.${pkgs.stdenv.hostPlatform.system}.default
        ];
        text = builtins.readFile (pkgs.replaceVars ./_files/update-home {inherit header;});
      };

      update-system = pkgs.writeShellApplication {
        name = "update-system";
        runtimeInputs = [pkgs.nvd];
        runtimeEnv = {
          UPDATE_HOME = update-home;
        };
        text = builtins.readFile (pkgs.replaceVars ./_files/update-system {inherit header;});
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
