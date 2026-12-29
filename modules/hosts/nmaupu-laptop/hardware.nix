{
  den.aspects.nmaupu-laptop.nixos = {
    pkgs,
    lib,
    config,
    ...
  }: {
    hardware = {
      cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
      enableRedistributableFirmware = true; # linux-firmware, sof-firmware, ...

      graphics = {
        enable = true;
        extraPackages = with pkgs; [
          intel-media-driver # VA-API (iHD) for Arc 140V
          vpl-gpu-rt # Intel oneVPL (QSV)
        ];
      };
    };
  };
}
