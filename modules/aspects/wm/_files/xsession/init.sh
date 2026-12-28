# ~/.xsession body (xsession.initExtra, modules/den/aspects/wm/home.nix), run before the
# window manager. Not a standalone script: the placeholders of the screen
# lock section (between at signs) are replaced by store paths at build time:
# xsecurelock's dimmer and ./xsecurelock-fingerprint.sh.

exec >> "$HOME/.xsession.log" 2>> "$HOME/.xsession.err"
echo "xsession : $(date)"
echo 1>&2 "xsession : $(date)"

# Adding missing resolution for C49RG90 wide monitor
xrandr --newmode "4096x1440_30.00" 234.17 4096 4288 4712 5328 1440 1441 1444 1465 -HSync +Vsync
xrandr --newmode "5120x1440_30.00" 292.75  5120 5360 5888 6656  1440 1443 1453 1468 -hsync +vsync
xrandr --addmode DP-1-1 "4096x1440_30.00"
xrandr --addmode DP-1-1 "5120x1440_30.00"
xrandr --addmode HDMI-1 "5120x1440_30.00"
xrandr --addmode HDMI-1 "4096x1440_30.00"

# Paint the root window, otherwise the last closed window stays "ghosted"
# on screen (nothing redraws the empty root). Colour = colBG in xmonad.hs.
xsetroot -solid '#0f0f0f' -cursor_name left_ptr

mkdir -p ~/.logs

# Display hotplug (dock, ultrawide coming back from sleep): never stay
# without a screen. Logs to ~/.logs/switch-to-screen.log
"$HOME/.config/xmonad/scripts/switch-to-screen.sh" watch &

## systray programs
pasystray &>~/.logs/pasystray.log &
blueman-applet &>~/.logs/blueman-applet.log &
telegram-desktop -startintray &>~/.logs/telegram-desktop.log &
1password --silent &>~/.logs/1password.log &
slack --startup &

# Screen lock: xsecurelock + fingerprint.
# nixpkgs builds xsecurelock with the "login" PAM service, use its own
# (password only, modules/den/aspects/wm/system.nix).
xset s 180 10
XSECURELOCK_PAM_SERVICE=xsecurelock \
    XSECURELOCK_COMPOSITE_OBSCURER=0 \
    XSECURELOCK_SHOW_HOSTNAME=0 \
    XSECURELOCK_SHOW_USERNAME=0 \
    XSECURELOCK_PASSWORD_PROMPT=cursor \
    XSECURELOCK_SHOW_DATETIME=1 \
    xss-lock -n "@dimmer@" -l -- "@locker@" &

# Keyboard layout (qwerty-fr, CapsLock = Escape, Shift+Escape = ~) is set
# at the X server level: services.xserver.xkb in modules/den/aspects/wm/system.nix
