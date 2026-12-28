{lib, ...}: {
  den.schema.user.options.allowPrinting = lib.mkEnableOption "allow user to print";

  den.aspects.printing.includes = [
    ({user, ...}:
      lib.optionalAttrs user.allowPrinting {
        nixos.users.users.${user.userName}.extraGroups = ["lp"];
      })
  ];

  den.aspects.printing.nixos = {pkgs, ...}: {
    services.printing = {
      enable = true;
      webInterface = true;
      drivers = with pkgs; [
        brlaser
        cups-filters
      ];
    };
  };
}
