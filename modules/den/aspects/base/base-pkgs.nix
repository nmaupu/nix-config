{
  den.aspects.base-pkgs = {
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        bc
        curl
        dig
        evince
        fd
        firefox
        fontconfig
        google-chrome
        htop
        jq
        lftp
        lm_sensors
        neovim
        openvpn
        p7zip
        perl
        python3
        python3Packages.pip
        python3Packages.requests
        qutebrowser
        rclone
        recutils
        ripgrep
        rsync
        slack
        strace
        telegram-desktop
        tree
        ungoogled-chromium
        unrar
        unzip
        uv # python tools: `uv tool install ruff`, venvs with `uv venv` (replaces pipx)
        yq-go
        zoom-us
      ];
    };
  };
}
