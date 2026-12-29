#!/usr/bin/env bash
# Brings Plectrum up to date, the same way as running the install line again. osu!lazer is left alone: it updates itself.
# `plectrum update` runs this, and so does the button in the settings: in a terminal window (--window), since the
# installer may ask for your password. The installer replaces this very file, so it is read to the end first: { }
{
cd "$(dirname "$(readlink -f "$0")")" || exit 1
. ./lib.sh
window=; [ "${1:-}" != --window ] || { window=1; shift; }
noted() { sed -n "s/^$1=//p" version 2>/dev/null; }
[ ! -f /etc/systemd/system/plectrum-taps.service ] || set -- --taps "$@"
! grep -qs '^Current=plectrum$' /etc/sddm.conf /etc/sddm.conf.d/*.conf || set -- --login-screen "$@"      # not if you chose another one since
repo=$(noted repo) ref=$(noted ref)
PLECTRUM_REPO=${PLECTRUM_REPO:-${repo:-schpeterzon/plectrum}} PLECTRUM_REF=${PLECTRUM_REF:-${ref:-main}} sh ./get.sh --no-osu "$@"
ok=$?
if [ -n "$window" ]; then
    [ $ok = 0 ] || printf '\n\033[1;31m✗\033[0m %s\n' "The update stopped, see above. It is safe to try again."
    printf '\nPress Enter to close this window. '; read -r _
fi
exit $ok
}
