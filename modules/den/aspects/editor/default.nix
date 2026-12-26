{
  den.aspects.editor = {
    homeManager = {pkgs, ...}: let
      emacsPkg = (pkgs.emacsPackagesFor pkgs.emacs).emacsWithPackages (epkgs: [
        epkgs.vterm # prebuilt so doom's :term vterm does not need cmake at runtime
      ]);

      doom-emacs = pkgs.writeShellApplication {
        name = "doom-emacs";
        runtimeInputs = [pkgs.git];
        text = builtins.readFile ./_files/emacs/doom-emacs;
      };

      doomDeps = with pkgs; [
        alejandra # nix formatter
        delve
        fd
        gnumake
        golangci-lint
        gomodifytags
        gopls
        jansson
        libtool
        ripgrep
        rust-analyzer
        sbcl
        shellcheck
        shfmt
        terraform-ls
      ];
    in {
      home.packages = with pkgs;
        lib.lists.flatten [
          neovim
          emacsPkg
          doomDeps
          doom-emacs
        ];

      xdg.configFile = {
        "nvim/init.vim".source = ./_files/nvim/init.vim;
      };

      services.emacs = {
        enable = true;
        package = emacsPkg;
        client.enable = true;
        # Start with the X session (graphical-session.target), not at user login:
        # it then gets DISPLAY/XAUTHORITY, needed by xclip (Doom clipboard in
        # terminal frames). Started before them, xclip fails in the daemon.
        startWithUserSession = "graphical";
      };
    };
  };
}
