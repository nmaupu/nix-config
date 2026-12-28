# Run by ~/.xsession once xmonad exits (logout, modules/den/aspects/wm/home.nix).
#
# The tmux server outlives the X session: on the next login it still carries
# the old session's environment (DISPLAY, XAUTHORITY, DBUS_SESSION_BUS_ADDRESS)
# and its panes can no longer reach the new one: clipcopy, xdg-open, ... are
# broken. Kill it; the next `tmux` starts a fresh server and continuum restores
# the sessions (resurrect save done just before, so nothing is lost).
#
# Output goes to ~/.xsession.log / ~/.xsession.err.

uid="$(id -u)"

if tmux list-sessions >/dev/null 2>&1; then
    # Save now: continuum only autosaves every 15 min. Synchronous run-shell,
    # bounded so a stuck save never blocks the logout.
    save="$(tmux show-option -gqv @resurrect-save-script-path)"
    if [ -n "$save" ]; then
        if timeout 30 tmux run-shell "$save quiet"; then
            echo "tmux: sessions saved (resurrect)"
        else
            echo >&2 "tmux: resurrect save failed or timed out"
        fi
    fi
    tmux kill-server && echo "tmux: server killed"
fi

# Leftovers: servers on other sockets (-L/-S), or one the client above cannot
# talk to (server started by an older tmux before a switch: protocol mismatch).
if pkill -x -u "$uid" 'tmux: server'; then
    echo "tmux: remaining servers killed"
fi

exit 0
