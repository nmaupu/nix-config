# Netdata: live system metrics, http://localhost:19999
{ pkgs, ... }:

let
  # Stock netdata (nixpkgs here already tracks nixos-unstable): free, so it is
  # in cache.nixos.org (no local compile).
  # We do NOT use `withCloudUi = true` / `netdataCloud`: it makes the package
  # unfree (ncul1), which Hydra never builds, forcing a full local compile.
  netdataPkg = pkgs.netdata;

  # Netdata v2+ dashboard (closed-source static web UI) fetched separately instead.
  # Same pinned tarball nixpkgs uses for `withCloudUi`. To update, copy url/hash from
  # nixpkgs: pkgs/tools/system/netdata/default.nix (`dashboardPath = fetchzip { ... }`).
  dashboard = pkgs.fetchzip {
    url = "https://web.archive.org/web/20261109003701if_/https://app.netdata.cloud/agent.tar.gz";
    hash = "sha256-hA2ynyctynIJXyZFlcTtbm2sIVnMc87x+UMomMX0MvE=";
  };

  # Web root = dashboard files + the swagger files shipped by the stock package.
  # Mirrors what upstream's bundle_dashboard() cmake step installs into share/netdata/web.
  webDir = pkgs.runCommand "netdata-web-${netdataPkg.version}" { } ''
    mkdir -p $out
    cp -r ${dashboard}/agent/. $out/
    chmod -R u+w $out
    # Upstream fixup: some dashboard tarballs ship v2/ instead of v3/
    if [ -d $out/v2 ] && [ ! -d $out/v3 ]; then mv $out/v2 $out/v3; fi
    cp -r ${netdataPkg}/share/netdata/web/. $out/
  '';
in
{
  services.netdata = {
    enable = true;
    package = netdataPkg;
    config = {
      global = {
        # dbengine stores metrics on disk at /var/cache/netdata
        # Sizing: ~2000 metrics * 1 byte/s * 86400 s/day * 90 days / ~10x compression ≈ 1.5 GB
        # Using 6144 MB to cover ~3 months with headroom
        "memory mode" = "dbengine";
      };
      db = {
        "dbengine multihost disk space MB" = "6144";
      };
      directories = {
        # Serve the separately-fetched dashboard (see webDir above)
        "web" = "${webDir}";
      };
      web = {
        # Port 19999 is not opened in the firewall: reachable from localhost
        # and tailscale0 (trusted interface) only.
        "allow connections from" = "*";
      };
      cloud = {
        "enabled" = "no";
      };
    };
  };
}
