{
  inputs,
  den,
  ...
}: {
  den.aspects.base.includes = [
    den.aspects.nix-scripts
    den.aspects.base-pkgs
  ];
  den.aspects.base.homeManager = {
    pkgs,
    config,
    ...
  }: {
    # Provides programs.nix-index-database (prebuilt nix-locate / comma db).
    imports = [inputs.nix-index-database.homeModules.nix-index];

    home.packages = with pkgs; [
      bash-completion
      keep-presence
    ];

    # Database comes prebuilt from the nix-index-database flake input.
    # Also installs zsh's command-not-found handler.
    programs.nix-index.enable = true;
    programs.nix-index-database.comma.enable = true;

    # npm global installs (pi, ...) go to ~/.npm-global (on PATH, see the shells aspect)
    home.file.".npmrc".text = ''
      prefix=${config.home.homeDirectory}/.npm-global
    '';
  };
}
