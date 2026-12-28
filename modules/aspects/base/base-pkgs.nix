{
  den.aspects.base-pkgs.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      bc
      curl
      dig
      fd
      fontconfig
      htop
      jq
      lftp
      lm_sensors
      p7zip
      perl
      python3
      python3Packages.pip
      python3Packages.requests
      recutils
      ripgrep
      rsync
      strace
      tree
      unrar
      unzip
      uv # python tools: `uv tool install ruff`, venvs with `uv venv` (replaces pipx)
      yq-go
    ];
  };
}
