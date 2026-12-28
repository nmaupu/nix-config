{
  den.aspects.audio.includes = [
    ({user, ...}: {
      nixos.users.users.${user.userName}.extraGroups = ["audio"];
    })
  ];

  den.aspects.audio.nixos = {pkgs, ...}: {
    security.rtkit.enable = true;

    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };

    services.pulseaudio.enable = false;

    environment.systemPackages = with pkgs; [
      alsa-utils
      pavucontrol
      pwvucontrol
      pasystray
    ];
  };
}
