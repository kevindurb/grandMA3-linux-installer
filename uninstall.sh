#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "This script must be run with sudo" >&2
    exit 1
fi

GMA3_INSTALL_ROOT=/root
BIN_DIR=/usr/local/bin
REAL_USER=${SUDO_USER:-$USER}
USER_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)

printf 'This removes all grandMA3 versions and show data from %s/MALightingTechnology.\n' \
    "$GMA3_INSTALL_ROOT"
printf 'Continue? [y/N] '
read -r REPLY
case $REPLY in
    y | Y) ;;
    *)
        echo "Uninstall cancelled."
        exit 0
        ;;
esac

rm -rf -- "$GMA3_INSTALL_ROOT/MALightingTechnology"
rm -f -- "$BIN_DIR/gma3"
rm -f -- "$USER_HOME/.local/share/applications/gma3.desktop"
rm -rf -- "$USER_HOME/.local/share/gma3"

printf '%s\n' "GrandMA3 has been uninstalled."
printf '%s\n' "NetworkManager profile changes, if any, were left untouched."
