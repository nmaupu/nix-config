{
  self,
  nixpkgs,
  import-tree,
  ...
} @ inputs: let
  system = "x86_64-linux";
  pkgs = import nixpkgs {
    inherit system;
    overlays = [(import ./pkgs)];
    config.allowUnfree = true;
  };

  cfg =
    (nixpkgs.lib.evalModules {
      specialArgs = {inherit inputs;};
      modules = [(import-tree ./modules)];
    }).config;

  hosts = cfg.flake.nixosConfigurations;
in {
  inherit (cfg.flake) homeConfigurations;
  nixosConfigurations = builtins.removeAttrs hosts ["server-test"];

  # Expose custom packages: e.g. `nix build .#polybar-themes`.
  packages.${system} = {
    inherit
      (pkgs)
      polybar-themes
      polybar-themes-fonts
      goenv
      keep-presence
      pi-extensions
      anthropic-skills
      ;
    server-test-vm = hosts.server-test.config.system.build.vm;
  };

  apps.${system} = let
    lib = nixpkgs.lib;
  in {
    write-flake = {
      type = "app";
      program = lib.getExe (cfg.flake-file.apps.write-flake pkgs);
      meta.description = "Regenerate flake.nix from the module declarations";
    };

    # Run test-vm VM.
    # A private key file (sops) has to be given.
    # This key is local and should be added in .sops.yaml in order for the VM
    # to be able to decrypt secrets inside the VM!
    test-vm = {
      type = "app";
      meta.description = "Run a test VM";
      program = lib.getExe (pkgs.writeShellApplication {
        name = "run-test-vm";
        runtimeInputs = [pkgs.coreutils];
        text = ''
          if [ $# -lt 2 ]; then
            echo "Usage: nix run .#test-vm -- <path-to-sops-key> <vm-hostname>" >&2
            exit 1
          fi

          if ! sopsFile="$(realpath -e -- "$1" 2>/dev/null)" || [[ ! -f "$sopsFile" || ! -r "$sopsFile" ]]; then
            printf 'Error: expected a readable SOPS key file: %s\n' "$1" >&2
            exit 1
          fi
          hostname="$2"
          shift 2

          tmpdir="$(mktemp -d)"
          trap 'rm -rf -- "$tmpdir"' EXIT
          export NIX_DISK_IMAGE="$tmpdir/$hostname.qcow2"

          # -echr 0x1d -> ctrl+] for the qemu escape key
          nix run ".#$hostname-vm" -- \
            -fw_cfg "name=opt/io.systemd.credentials/sops-age,file=$sopsFile" \
            -echr 0x1d \
            "$@"
        '';
      });
    };
  };

  checks.${system}.check-flake-file = cfg.flake-file.check-flake-file pkgs;
  formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;
}
