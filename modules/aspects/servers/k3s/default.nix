{
  den,
  lib,
  ...
}: {
  # Only possible because of ../../_settings-type.nix
  den.aspects.servers.k3s.settings = {
    role = lib.mkOption {
      type = lib.types.enum ["server" "agent"];
      default = "server";
      description = "k3s node role: server (control plane) or agent (worker only)";
    };

    serverUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "For agent nodes: URL of the k3s server (e.g. https://192.168.12.8:6443)";
    };

    sops = lib.mkOption {
      description = "SOPS source for the K3s cluster token.";
      default = {};
      type = lib.types.submodule {
        options = {
          file = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Path to the encrypted SOPS file. Null means no SOPS-managed token.";
          };

          tokenName = lib.mkOption {
            type = lib.types.str;
            default = "k3s_cluster_token";
            description = "Name of the token entry in the SOPS file.";
          };
        };
      };
    };

    nodeLabels = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Node labels to apply at startup (e.g. [ \"role=nas\" ])";
    };

    nodeTaints = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Node taints to apply at startup (e.g. [ \"role=nas:NoSchedule\" ])";
    };

    disabledComponents = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Built-in k3s components to disable — server only (e.g. traefik, servicelb, local-storage)";
    };

    enableLonghornSupport = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable open-iscsi on the host — required for Longhorn distributed storage";
    };
  };

  den.aspects.servers.k3s.nixos = {
    pkgs,
    host,
    config,
    ...
  }: let
    cfg = host.settings.servers.k3s;
  in {
    sops.secrets.${cfg.sops.tokenName}.sopsFile = cfg.sops.file;

    services.k3s = {
      enable = true;
      role = cfg.role;
      serverAddr = lib.mkIf (cfg.role == "agent") cfg.serverUrl;
      tokenFile = lib.mkIf (cfg.sops.file != null) config.sops.secrets.${cfg.sops.tokenName}.path;
      extraFlags = toString (
        (lib.optionals (cfg.role == "server")
          (["--embedded-registry"]
            ++ (map (c: "--disable ${c}") cfg.disabledComponents)))
        ++ (map (l: "--node-label ${l}") cfg.nodeLabels)
        ++ (map (t: "--node-taint ${t}") cfg.nodeTaints)
      );
    };

    # Opt every node into sharing images from all registries. JSON is valid YAML.
    # No endpoints: use Spegel first, retaining the default upstream fallback.
    environment.etc."rancher/k3s/registries.yaml".text = builtins.toJSON {
      mirrors."*" = {};
    };
    # K3s reads registry configuration at startup, including on agent nodes.
    systemd.services.k3s.restartTriggers = [
      config.environment.etc."rancher/k3s/registries.yaml".source
    ];

    # open-iscsi — required by Longhorn for block storage volumes
    services.openiscsi = lib.mkIf cfg.enableLonghornSupport {
      enable = true;
      name = "iqn.2016-04.com.open-iscsi:${config.networking.hostName}";
    };

    # Longhorn uses nsenter to call iscsiadm on the host at the standard FHS
    # path /usr/bin/iscsiadm — on NixOS binaries live in the store, so expose
    # it via a symlink (same pattern as zfs/zpool in nas/zfs.nix).
    systemd.tmpfiles.rules = lib.mkIf cfg.enableLonghornSupport [
      "L+ /usr/bin/iscsiadm - - - - ${pkgs.openiscsi}/bin/iscsiadm"
    ];

    # k3s bundles containerd; make sure the kernel has the required modules.
    boot.kernelModules = ["br_netfilter" "overlay"];

    # NFS client — required for k8s pods that mount NFS volumes directly.
    boot.supportedFilesystems = ["nfs"];

    # Firewall — NixOS merges these with ports from other modules automatically
    networking.firewall.allowedTCPPorts = [
      5001 # Spegel peer-to-peer image discovery (all nodes)
      6443 # k3s API server + Spegel image transfers (all nodes)
      10250 # kubelet metrics
      7946 # MetalLB memberlist (speaker coordination)
      9100 # Node-exporter daemon set port
    ];
    networking.firewall.allowedUDPPorts = [
      8472 # Flannel VXLAN
      7946 # MetalLB memberlist (speaker coordination)
    ];
  };
}
