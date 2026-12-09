#!/bin/sh
# Plectrum, in one line:
#   curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh
# Options go after "sh -s --":
#   curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh -s -- --terminal --skin ~/Downloads/MySkin.osk
# Run it again to update. This only fetches the newest Plectrum from GitHub and runs its install.sh.
# Everything sits in one function that runs on the last line, so a download cut short runs nothing.

plectrum_get() {
    set -eu
    repo=${PLECTRUM_REPO:-schpeterzon/plectrum}
    ref=${PLECTRUM_REF:-main}
    say() { printf '\033[1;33m•\033[0m %s\n' "$*"; }
    die() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

    [ "$(id -u)" -ne 0 ] || die "Run this as yourself, not as root (no sudo in front). It asks for sudo when it needs it."
    for c in curl tar gzip bash; do
        command -v "$c" >/dev/null 2>&1 || die "This needs $c. Install it first, then run the line again."
    done

    tmp=$(mktemp -d "${TMPDIR:-/tmp}/plectrum.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 130' INT TERM

    say "Downloading Plectrum ($repo, $ref)"
    curl -fsSL "https://github.com/$repo/archive/refs/heads/$ref.tar.gz" | tar -xzf - -C "$tmp" --strip-components=1 \
        || die "The download failed. Check the internet connection and try again."
    [ -f "$tmp/install.sh" ] || die "The download has no install.sh in it."

    # This script arrives through a pipe, so the installer gets the keyboard instead (sudo asks for a password).
    if (exec </dev/tty) 2>/dev/null; then
        bash "$tmp/install.sh" "$@" </dev/tty
    else
        bash "$tmp/install.sh" "$@"
    fi
}

plectrum_get "$@"
