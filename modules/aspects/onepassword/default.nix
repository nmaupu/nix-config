{
  den.aspects.onepassword = {
    includes = [
      # Get user from Den entities
      # This is called once per user and merge the result in polkitPolicyOwners
      ({user, ...}: {nixos.programs._1password-gui.polkitPolicyOwners = [user.userName];})
    ];

    nixos = {
      programs._1password.enable = true;
      programs._1password-gui = {
        enable = true;
      };

      # Browser integration: nixpkgs' firefox wrapper exec's `.firefox-wrapped`
      # (Guix equivalent: /etc/1password/custom_allowed_browsers)
      environment.etc."1password/custom_allowed_browsers" = {
        text = ''
          firefox
          .firefox-wrapped
          chromium
          .chromium-wrapped
        '';
        mode = "0755";
      };
    };
  };
}
