{inputs, ...}: {
  flake-file.inputs.sops-nix = {
    url = "github:mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.sops.nixos = {
    imports = [inputs.sops-nix.nixosModules.sops];

    sops = {
      # Automatically derive age key from the host's SSH ed25519 key
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    };
  };

  den.aspects.sops.homeManager = {user, ...}: {
    imports = [inputs.sops-nix.homeManagerModules.sops];

    sops = {
      age.keyFile = "${user.home}/.config/sops/age/keys.txt";
    };
  };
}
