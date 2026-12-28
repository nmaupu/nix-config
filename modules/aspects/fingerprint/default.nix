# Fingerprint reader for polkit prompts (1Password "Unlock using
# system authentication", pkexec, ...). The screen lock does not go through
# PAM for the fingerprint: it runs a verifier next to xsecurelock so the
# password and the finger work at the same time (modules/den/aspects/wm/home.nix).
#
# X1 Carbon Gen 13 reader (power button): Synaptics 06cb:0123, supported by
# the stock libfprint `synaptics` driver (no TOD driver needed).
# Fingers are enrolled once by hand (`fprintd-enroll`, see README) and stored
# in /var/lib/fprint.
#
# Fingerprint is opt-in per PAM service rather than on every service (default
# of services.fprintd.enablePam, see nixpkgs#442117). Not enabled for:
#   - sddm: the login password also unlocks gnome-keyring
#   - xsecurelock: see above
#   - sudo / login / su: a terminal prompt would wait for a finger before
#     asking for the password
{
  den.aspects.fingerprint.nixos = {
    config,
    lib,
    pkgs,
    ...
  }: let
    # pam_fprintd and the password are tried one after the other (PAM stacks are
    # serial): keep the wait short before falling back to the password.
    fprintdSettings = {
      timeout = 10; # seconds, default 30
      max-tries = 3;
    };

    # The reader is in the power button: unreachable with the lid closed
    # (docked). Fails when the lid is closed so the PAM stack skips fprintd and
    # goes straight to the password (pam_exec logs failures: exit 0 in the
    # common, lid open, case).
    lidOpen = pkgs.writeShellScript "pam-lid-open" ''
      for f in /proc/acpi/button/lid/*/state; do
        [ -r "$f" ] || continue
        read -r _ state < "$f"
        [ "$state" = closed ] && exit 1
      done
      exit 0
    '';

    fingerprint = name: {
      fprintAuth = true;
      rules.auth = {
        fprintd.settings = fprintdSettings;
        # success (lid open): carry on with fprintd; anything else (lid closed,
        # script error): jump over the next rule (fprintd).
        # type=auth: only run for authentication, not for setcred.
        fprintd-skip-lid-closed = {
          control = "[success=ignore default=1]";
          modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
          args = [
            "quiet"
            "type=auth"
            "${lidOpen}"
          ];
          order = config.security.pam.services.${name}.rules.auth.fprintd.order - 10;
        };
      };
    };
  in {
    services.fprintd = {
      enable = true;
      enablePam = false;
    };

    security.pam.services =
      lib.genAttrs [
        "polkit-1" # 1Password system unlock, needs a polkit agent (modules/den/aspects/wm/home.nix)
      ]
      fingerprint;
  };
}
