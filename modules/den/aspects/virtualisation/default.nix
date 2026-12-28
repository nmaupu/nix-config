{
  den.aspects.virtualisation = {
    includes = [
      # Get user from Den entities
      # This is called once per user and merge the result in user's extraGroups
      ({user, ...}: {
        nixos.users.users.${user.userName}.extraGroups = [
          "docker"
          "kvm"
          "libvirtd"
        ];
      })
    ];

    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [
        docker-compose
        skopeo
        dive
      ];
    };

    nixos = {pkgs, ...}: {
      # Go figure why NixOs writes virtualization with an 's' instead of a 'z'
      virtualisation = {
        docker = {
          enable = true;
          # Guix pinned the runc path because its runtime name changed on every
          # upgrade; nixpkgs' docker registers "runc" by name so no daemon.json needed.
          autoPrune = {
            enable = true;
            dates = "weekly";
          };
        };

        libvirtd = {
          enable = true;
          qemu = {
            package = pkgs.qemu_kvm;
            runAsRoot = false;
            swtpm.enable = true;
          };
        };
        spiceUSBRedirection.enable = true;
      };

      programs.virt-manager.enable = true;

      environment.systemPackages = with pkgs; [
        qemu
      ];
    };
  };
}
