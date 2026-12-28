{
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
