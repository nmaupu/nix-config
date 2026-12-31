{lib, ...}: {
  den.schema.user.options.allowKeyboardConfiguration = lib.mkEnableOption "allow user to configure keyboard via USB";

  den.aspects.hw-keyboard.includes = [
    ({user, ...}:
      lib.optionalAttrs user.allowKeyboardConfiguration {
        nixos.users.users.${user.userName}.extraGroups = ["plugdev"];
      })
  ];

  den.aspects.hw-keyboard.nixos = {pkgs, ...}: let
    zsaUdevRules = pkgs.writeTextDir "lib/udev/rules.d/50-zsa.rules" (builtins.readFile ./_files/50-zsa.rules);
  in {
    users.groups.plugdev = {};
    services.udev.packages = [zsaUdevRules];
  };
}
