#!/usr/bin/env bash
# Switch between the laptop panel and the ultrawide (split in 3 virtual monitors).
#
#   reset    apply what is plugged in, forcing a fresh modeset (ctrl+alt+e)
#   auto     same decision, but does nothing when the display is already right
#   watch    run `auto` on every display hotplug event (started from ~/.xsession)
#   screen | laptop   force one side
#   status   print what was detected, change nothing
#
# Outputs are detected on every run: the ultrawide is the connected output
# offering $WIDE_MODE, whatever its name (MST names such as DP-1-1-6 change),
# and anything X still drives is turned off by name, connected or not.

: "${LAPTOP:=eDP-1}"
WIDE_MODE=5120x1440
# Without a rate xrandr picks the highest one, and 100 Hz gives a lit but black
# screen through the dock since its firmware 10.20. 60 Hz works.
: "${WIDE_RATE:=60}"
LEFT_WIDTH=1600
CENTER_WIDTH=2300
RIGHT_WIDTH=$((5120 - LEFT_WIDTH - CENTER_WIDTH))
LOG_FILE="$HOME/.logs/switch-to-screen.log"
LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/switch-to-screen.lock"

log() {
  mkdir -p "${LOG_FILE%/*}"
  echo "$(date '+%F %T') $*" >>"$LOG_FILE"
}

# One line per output: "<name> <connected|disconnected|unknown> <geometry|-> <wide|->".
# The geometry is set while X drives the output, even once it is disconnected.
outputs() {
  xrandr --query | awk -v mode="$WIDE_MODE" '
    function flush() { if (name) print name, conn, geo, wide }
    /^Screen/ { next }
    /^[^ \t]/ {
      flush(); name = $1; conn = $2; geo = "-"; wide = "-"
      for (i = 3; i <= NF; i++) if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) geo = $i
      next
    }
    $1 == mode { wide = "wide" }
    END { flush() }'
}

# What the kernel thinks of the connected connectors, for the log: when the
# screen stays dark, this tells a dead link from an output X did not re-enable.
kernelState() {
  local c
  for c in /sys/class/drm/card*-*/; do
    [ "$(cat "$c/status" 2>/dev/null)" = connected ] || continue
    printf ' %s=%s/%s' "$(basename "$c")" "$(cat "$c/enabled")" "$(cat "$c/dpms")"
  done
}

detect() {
  STATE=$(outputs)
  # Connected ultrawide, empty if none
  WIDE=$(awk -v l="$LAPTOP" '$1 != l && $2 == "connected" && $4 == "wide" { print $1; exit }' <<<"$STATE")
  # Any connected external output (ultrawide, projector, ...)
  EXTERNALS=$(awk -v l="$LAPTOP" '$1 != l && $2 == "connected" { print $1 }' <<<"$STATE")
  LAPTOP_GEO=$(awk -v l="$LAPTOP" '$1 == l { print $3 }' <<<"$STATE")
  WIDE_GEO=$(awk -v w="$WIDE" '$1 == w { print $3 }' <<<"$STATE")
}

# "--output X --off" for every output X still drives, except "$1"
offArgs() {
  awk -v keep="$1" '$1 != keep && $3 != "-" { printf "--output %s --off ", $1 }' <<<"$STATE"
}

deleteMonitors() {
  local m
  for m in CenterMonitor LeftMonitor RightMonitor; do
    xrandr --delmonitor "$m" 2>/dev/null
  done
}

inScreenState() {
  local monitors
  monitors=$(xrandr --listmonitors)
  [ "$WIDE_GEO" = "${WIDE_MODE}+0+0" ] &&
    [ -z "$(offArgs "$WIDE")" ] &&
    [ "$(grep -cE '(Left|Center|Right)Monitor ' <<<"$monitors")" -eq 3 ] &&
    grep -qE "CenterMonitor .*[[:space:]]${WIDE}[[:space:]]*\$" <<<"$monitors"
}

switchToScreen() {
  log "-> screen ($WIDE)"
  # shellcheck disable=SC2046 # offArgs prints separate arguments
  xrandr $(offArgs "$WIDE") \
    --output "$WIDE" --primary --mode "$WIDE_MODE" --rate "$WIDE_RATE" --pos 0x0 --rotate normal || return 1

  deleteMonitors
  xrandr --setmonitor LeftMonitor "$LEFT_WIDTH/345x1440/290+0+0" none
  xrandr --setmonitor CenterMonitor "$CENTER_WIDTH/345x1440/290+$LEFT_WIDTH+0" "$WIDE"
  xrandr --setmonitor RightMonitor "$RIGHT_WIDTH/345x1440/290+$((LEFT_WIDTH + CENTER_WIDTH))+0" none
}

switchToLaptop() {
  log "-> laptop ($LAPTOP)"
  # shellcheck disable=SC2046 # offArgs prints separate arguments
  xrandr --output "$LAPTOP" --primary --mode 1920x1200 --pos 0x0 --rotate normal \
    $(offArgs "$LAPTOP")
  deleteMonitors
}

# Kill and relaunch a fresh polybar. 9>&-: polybar must not inherit the lock.
relaunchBar() {
  "$HOME/.config/polybar/launch.sh" --forest 9>&-
}

# Never leave the session without a display, falling back to the laptop panel
screenOrLaptop() {
  if ! switchToScreen; then
    log "xrandr could not enable $WIDE"
    detect
    switchToLaptop
  fi
}

auto() {
  log "auto: wide=${WIDE:-none} laptop=$LAPTOP_GEO kernel:$(kernelState)"
  if [ -n "$WIDE" ]; then
    inScreenState && return 0
    screenOrLaptop
  elif [ -z "$EXTERNALS" ] && [ "$LAPTOP_GEO" = - ]; then
    switchToLaptop
  else
    return 0
  fi
  relaunchBar
}

# Same round trip as doing laptop then screen by hand: forces a new modeset
reset() {
  log "reset: wide=${WIDE:-none} laptop=$LAPTOP_GEO kernel:$(kernelState)"
  switchToLaptop
  if [ -n "$WIDE" ]; then
    sleep 1
    detect
    [ -n "$WIDE" ] && screenOrLaptop
  fi
  relaunchBar
}

# Hotplug events come in bursts: wait for X to settle, drop the rest of the burst
watch() {
  local line
  udevadm monitor --udev --subsystem-match=drm | while read -r line; do
    [[ $line == *change* ]] || continue
    sleep 2
    while read -r -t 0.2 line; do :; done
    "$0" auto </dev/null # must not eat the events waiting on stdin
  done
}

case "$1" in
  watch)
    watch
    exit
    ;;
  status)
    detect
    echo "$STATE"
    echo "wide=${WIDE:-none} externals=${EXTERNALS:-none} laptop=$LAPTOP_GEO kernel:$(kernelState)"
    inScreenState && echo "in screen state"
    exit 0
    ;;
  reset | auto | screen | laptop) ;;
  *)
    echo "Usage: $0 reset|auto|watch|screen|laptop|status"
    exit 1
    ;;
esac

# One switch at a time (hotplug watcher vs keybinding)
exec 9>"$LOCK_FILE"
flock 9
detect

case "$1" in
  reset) reset ;;
  auto) auto ;;
  laptop)
    switchToLaptop
    relaunchBar
    ;;
  screen)
    [ -n "$WIDE" ] || { echo "No ${WIDE_MODE} screen connected."; exit 1; }
    screenOrLaptop
    relaunchBar
    ;;
esac
