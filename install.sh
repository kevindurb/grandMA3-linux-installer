#!/bin/sh
set -eu

if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
    echo "Usage: sudo $0 /path/to/grandMA3_full_package.zip" >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "This script must be run with sudo" >&2
    exit 1
fi

for dependency in unzip xmllint curl ar tar sha256sum cc; do
    if ! command -v "$dependency" >/dev/null 2>&1; then
        echo "Missing required command: $dependency" >&2
        exit 1
    fi
done

ARCHIVE=$(readlink -f "$1")
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
GMA3_INSTALL_ROOT=/root
BIN_DIR=/usr/local/bin
LIBPROCPS_URL=https://deb.debian.org/debian/pool/main/p/procps/libprocps8_3.3.17-5_amd64.deb
LIBPROCPS_SHA256=0a60017f0229cd4eec95b9f354c68312cc4ca4770ba8c01f545fd9c02b34e8a0

REAL_USER=${SUDO_USER:-$USER}
USER_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
REAL_GROUP=$(id -gn "$REAL_USER")
if [ -z "$USER_HOME" ]; then
    echo "Could not determine home directory for $REAL_USER" >&2
    exit 1
fi

WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/grandMA3-install.XXXXXX")
trap 'rm -rf -- "$WORK_DIR"' EXIT
trap 'exit 1' HUP INT TERM
mkdir -p "$WORK_DIR/package"
unzip -q -o "$ARCHIVE" -d "$WORK_DIR/package"

MA_DIR=$WORK_DIR/package/ma
RELEASEFILE=$(find "$MA_DIR" -maxdepth 1 -name 'release_stick_*.xml' -print | head -1)
if [ -z "$RELEASEFILE" ]; then
    echo "No grandMA3 stick release file found in $ARCHIVE" >&2
    exit 1
fi

FULLVERSION=$(xmllint --xpath '//GMA3/ReleaseFile/Version/text()' "$RELEASEFILE")
VERSION=${FULLVERSION%.*}
GMA3_HOME=$GMA3_INSTALL_ROOT/MALightingTechnology/gma3_$VERSION
GMA3_LIBS=$GMA3_HOME/shared/third_party
WEB_DAEMON=$GMA3_HOME/console/bin/web_daemon/web_daemon

printf 'Release file: %s\nFull version: %s\nVersion: %s\n' \
    "$RELEASEFILE" "$FULLVERSION" "$VERSION"

MA_PACKET_XPATH='//GMA3/ReleaseFile/MAPacket[not(contains(@Type, "sys")) and not(contains(@Type, "arm")) and not(contains(@Type, "gma2"))]'
(
    cd "$MA_DIR"
    xmllint --xpath "$MA_PACKET_XPATH/@Destination" "$RELEASEFILE" |
        sed 's/ Destination=/mkdir -p /' |
        sed "s|/home/ma|$GMA3_INSTALL_ROOT|" | sh
    xmllint --xpath "$MA_PACKET_XPATH/@*[name()=\"Name\" or name()=\"Destination\"]" "$RELEASEFILE" |
        sed 's/ Destination=/ -d /' | tr -d '\n' |
        sed 's/ Name=/\nunzip -q -o /g' |
        sed "s|/home/ma|$GMA3_INSTALL_ROOT|" | sh
)

if [ ! -x "$GMA3_HOME/console/bin/app_gma3" ]; then
    echo "grandMA3 application was not installed correctly" >&2
    exit 1
fi

# Fedora does not provide the libprocps.so.8 ABI required by web_daemon.
if LD_LIBRARY_PATH="$GMA3_LIBS" ldd "$WEB_DAEMON" | grep -q 'libprocps.so.8 => not found'; then
    echo "Installing application-local libprocps.so.8"
    curl -fL --proto '=https' --proto-redir '=https' \
        "$LIBPROCPS_URL" -o "$WORK_DIR/libprocps8.deb"
    printf '%s  %s\n' "$LIBPROCPS_SHA256" "$WORK_DIR/libprocps8.deb" |
        sha256sum -c -
    mkdir -p "$WORK_DIR/libprocps"
    (
        cd "$WORK_DIR"
        ar x libprocps8.deb
        tar -xf data.tar.xz -C "$WORK_DIR/libprocps"
    )
    LIBPROCPS_LIBRARY=$(find "$WORK_DIR/libprocps" -name 'libprocps.so.8.0.3' -print | head -1)
    install -m 0644 "$LIBPROCPS_LIBRARY" "$GMA3_LIBS/libprocps.so.8.0.3"
    ln -sfn libprocps.so.8.0.3 "$GMA3_LIBS/libprocps.so.8"
fi

# MA's bundled FFmpeg libraries expect Debian's bzip2 SONAME.
if [ -e "$GMA3_LIBS/libavformat.so.61" ] &&
    LD_LIBRARY_PATH="$GMA3_LIBS" ldd "$GMA3_LIBS/libavformat.so.61" |
        grep -q 'libbz2.so.1.0 => not found'; then
    BZ2_LIBRARY=$(ldconfig -p | awk '/libbz2\.so\.1 \(/{print $NF; exit}')
    if [ -z "$BZ2_LIBRARY" ]; then
        echo "libbz2.so.1 is required (install your distribution's bzip2 library)" >&2
        exit 1
    fi
    ln -sfn "$BZ2_LIBRARY" "$GMA3_LIBS/libbz2.so.1.0"
fi

PRELOAD=
if [ "$FULLVERSION" = 2.5.1.1 ]; then
    echo "Building grandMA3 2.5.1.1 Stagemarker workaround"
    cc -shared -fPIC -O2 -Wall -Wextra \
        -o "$GMA3_LIBS/gma3_stagemarker_fix.so" \
        "$SCRIPT_DIR/gma3_stagemarker_fix.c" -ldl
    install -m 0644 "$SCRIPT_DIR/gma3_stagemarker_fix.c" \
        "$GMA3_LIBS/gma3_stagemarker_fix.c"
    PRELOAD=$GMA3_LIBS/gma3_stagemarker_fix.so
fi

mkdir -p "$BIN_DIR"
cat > "$BIN_DIR/gma3" <<EOF
#!/bin/sh
GMA3_ROOT=$GMA3_HOME
GMA3_LIBS=$GMA3_LIBS

exec sudo env \\
    DISPLAY="\${DISPLAY:-:0}" \\
    XAUTHORITY="\${XAUTHORITY:-}" \\
    LD_LIBRARY_PATH="\$GMA3_LIBS" \\
    LD_PRELOAD="$PRELOAD" \\
    "\$GMA3_ROOT/console/bin/app_gma3" HOSTTYPE=onPC
EOF
chmod 0755 "$BIN_DIR/gma3"

mkdir -p "$USER_HOME/.local/share/applications" "$USER_HOME/.local/share/gma3"
install -m 0644 "$SCRIPT_DIR/gma3.ico" "$USER_HOME/.local/share/gma3/gma3.ico"
cat > "$USER_HOME/.local/share/applications/gma3.desktop" <<EOF
[Desktop Entry]
Type=Application
Terminal=true
Name=GrandMA3
Icon=$USER_HOME/.local/share/gma3/gma3.ico
Exec=$BIN_DIR/gma3
EOF
chown "$REAL_USER:$REAL_GROUP" \
    "$USER_HOME/.local/share/applications" \
    "$USER_HOME/.local/share/gma3" \
    "$USER_HOME/.local/share/gma3/gma3.ico" \
    "$USER_HOME/.local/share/applications/gma3.desktop"

if command -v restorecon >/dev/null 2>&1; then
    restorecon "$BIN_DIR/gma3" "$USER_HOME/.local/share/gma3/gma3.ico" \
        "$USER_HOME/.local/share/applications/gma3.desktop" 2>/dev/null || true
fi

printf '\nGrandMA3 %s installed successfully.\nRun with: gma3\n' "$FULLVERSION"
printf '%s\n' "The RECOVERY MODE banner is expected and does not prevent use."
