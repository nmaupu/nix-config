# xss-lock's locker: xsecurelock (password, through PAM) with a fingerprint
# verifier running next to it. PAM only tries one method after the other,
# this way both work at any time, and a finger unlocks without a key press.
# The verifier is optional: if it breaks, the password still works.
# Usage: xss-lock ... -- xsecurelock-fingerprint (started from ~/.xsession,
# ./init.sh). Logs to ~/.xsession.log.
#
# Built with writeShellApplication (modules/aspects/wm/home.nix): nounset only, no
# errexit (wait / kill return non-zero on purpose).

log() { echo "xsecurelock-fingerprint: $(date '+%F %T') $*"; }

# xss-lock -l starts us on logind's PrepareForSleep. A scan started now (it
# D-Bus activates fprintd, which exits when idle) runs into the suspend:
# fprintd comes up too late to take its sleep delay inhibitor, so it never
# suspends the sensor (nor enables USB wakeup). The sensor sleeps mid-scan,
# drops off USB on resume and fprintd's re-probe fails ("Ignoring device due
# to initialization error"): no reader until fprintd restarts, which the retry
# loop below prevents. Only scan once logind is no longer preparing for sleep
# (user.slice is frozen while suspended, this resumes after the thaw).
preparing_for_sleep() {
  [ "$(busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
    org.freedesktop.login1.Manager PreparingForSleep 2>/dev/null)" = "b true" ]
}

# Killed by SIGTERM (finger), xsecurelock skips its clean exit and the
# window that had the focus no longer gets keys: restore it afterwards.
focused=$(xdotool getwindowfocus 2>/dev/null || true)

xsecurelock "$@" &
locker=$!

# xss-lock -l hands a sleep delay lock to the locker (XSS_SLEEP_LOCK_FD),
# xsecurelock closes it once the screen is locked so suspend can go on.
# Drop our copy so neither this script nor the verifier holds suspend.
if [ -n "${XSS_SLEEP_LOCK_FD:-}" ]; then
  eval "exec ${XSS_SLEEP_LOCK_FD}<&-"
fi

# Own process group (set -m), to kill fprintd-verify along with the loop:
# a leftover verify would keep the reader claimed (sudo, polkit).
set -m
(
  while kill -0 "$locker" 2>/dev/null; do
    if preparing_for_sleep; then
      sleep 0.5
      continue
    fi
    # -f any: any enrolled finger (default: only the first enrolled one).
    # Unlock on the match line: fprintd-verify then still stops the scan
    # and releases the reader before exiting, no need to wait for that.
    # (its output is flushed line by line)
    fprintd-verify -f any 2>/dev/null |
      while IFS= read -r line; do
        case "$line" in
          "Verify result: verify-match"*)
            kill -TERM "$locker" # xsecurelock exits on SIGTERM: unlocked
            exit 0
            ;;
        esac
      done
    # no-match, error (reader gone after resume, ...): try again
    sleep 0.5
  done
) &
verifier=$!
set +m

# xss-lock kills us (SIGTERM) on `loginctl unlock-session`
trap 'kill -TERM "$locker" 2>/dev/null' TERM INT HUP
status=0
while kill -0 "$locker" 2>/dev/null; do
  wait "$locker"
  status=$?
done
kill -TERM -- "-$verifier" 2>/dev/null

# 0: unlocked with the password (clean exit); else killed (finger, or
# `loginctl unlock-session`)
if [ "$status" -ne 0 ] && [ -n "$focused" ]; then
  xdotool windowfocus "$focused" 2>/dev/null || true
  log "killed ($status), focus $focused restored, now $(xdotool getwindowfocus 2>/dev/null)"
fi
exit 0
