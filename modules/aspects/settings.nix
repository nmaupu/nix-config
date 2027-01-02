{
  den,
  lib,
  ...
}: {
  # See https://den.denful.dev/guides/aspect-settings/
  # This is global and provide a way to configure "settings" in aspects
  # See servers/update-system for an example
  den.reservedKeys = ["settings"];
  den.schema.host.imports = [
    {
      options.settings = lib.mkOption {
        type = import ./_settings-type.nix {inherit den lib;};
        default = {};
      };
    }
  ];
}
