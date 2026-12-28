{lib, ...}: {
  den.schema.user.options.syncthing = lib.mkEnableOption "run the system syncthing instance as this user";

  den.aspects.syncthing.includes = [
    ({user, ...}:
      lib.optionalAttrs user.syncthing {
        nixos = {config, ...}: {
          services.syncthing = {
            enable = true;
            openDefaultPorts = true;
            user = user.userName;
            dataDir = config.users.users.${user.userName}.home;
          };
        };
      })
  ];
}
