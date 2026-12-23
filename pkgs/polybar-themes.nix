# nmaupu's fork of adi1090x/polybar-themes, "simple" flavour only
# (linked to ~/.config/polybar; xmonad runs ~/.config/polybar/launch.sh --forest)
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:

stdenvNoCC.mkDerivation {
  pname = "polybar-themes";
  version = "0-unstable-2025-05-14";

  src = fetchFromGitHub {
    owner = "nmaupu";
    repo = "polybar-themes";
    rev = "9dcfdbe9291c76f5b954a338bc48dd57863fa142";
    hash = "sha256-v/wzJIfOz5hg+it3nfH/QPnAgxgLe5SMofOmqmU0Xek=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r simple/. $out/

    # thermal_zoneN/hwmonN numbering is not stable across boots: select the
    # zone by type (polybar >= 3.7) instead of a hardcoded sysfs path.
    substituteInPlace $out/forest/modules.ini \
      --replace-fail \
        'hwmon-path = /sys/devices/virtual/thermal/thermal_zone0/hwmon1/temp1_input' \
        'zone-type = acpitz'

    runHook postInstall
  '';

  meta = {
    description = "Polybar themes (simple flavour), nmaupu fork";
    homepage = "https://github.com/nmaupu/polybar-themes";
    license = lib.licenses.gpl3Only;
  };
}
