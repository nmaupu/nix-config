{lib, ...}: {
  option = lib.mkOption {
    description = "SOPS source file for the secret";
    default = {};
    type = lib.types.submodule {
      options = {
        file = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = "Path to the encrypted SOPS file. Null means no SOPS-managed secret";
        };

        secretKey = lib.mkOption {
          type = lib.types.str;
          description = "Secret key to look for";
        };
      };
    };
  };

  # mkConfig declares:
  # - the sops file (key sops.secrets.<name>.sopsFile)
  # - set the target with the secret file path
  mkConfig = {
    config,
    settings,
    target,
    ...
  }:
    lib.optionalAttrs (settings.file != null) (lib.mkMerge [
      {sops.secrets.${settings.secretKey}.sopsFile = settings.file;}
      (lib.setAttrByPath target config.sops.secrets.${settings.secretKey}.path)
    ]);
}
