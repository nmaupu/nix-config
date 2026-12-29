{inputs, ...}: {
  flake-file.inputs.llm-agents.url = "github:numtide/llm-agents.nix";

  den.aspects.git.homeManager = {pkgs, ...}: {
    home.packages = with pkgs;
      [
        git
        tig
        meld # merge tool (gitconfig)
      ]
      ++ [
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.tuicr
      ];

    home.file = {
      ".gitconfig".source = ./_files/git/gitconfig;
      ".gitconfig-perso".source = ./_files/git/gitconfig-perso;
    };

    xdg.configFile = {
      # diff watch on (workmux `tuicr` window), no update check
      "tuicr/config.toml".source = ./_files/tuicr/config.toml;
    };
  };
}
