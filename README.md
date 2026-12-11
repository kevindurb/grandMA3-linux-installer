# grandMA3 Linux Installer

A rootful, version-aware installer for running grandMA3 onPC on Linux. Developed
and tested with grandMA3 **2.5.1.1** on Fedora Kinoite 44 (KDE Wayland, AMD
Radeon RX 6700), including the demo show and 3D viewer.

## Requirements

- An x86_64 Linux system that meets [MA Lighting's hardware requirements](https://help2.malighting.com/Page/grandMA3/onpc_system_requirements/en/)
- `sudo` access
- `unzip`
- `xmllint` (`libxml2-utils` on Debian, `libxml2` on Fedora)
- `curl`
- `ar` and `tar` (`binutils` and tar)
- `cc` (`gcc`)
- `sha256sum`
- The system bzip2 library (`bzip2-libs` on Fedora)

## Installation

1. Download **grandMA3 Software x.x.x.x** from the **Software + Release Notes**
   section of [MA Lighting Downloads](https://www.malighting.com/downloads/products/grandma3/).
   The full package ZIP is supported.
2. Run:

   ```bash
   sudo ./install.sh /path/to/grandMA3_full_package.zip
   ```

3. Start grandMA3 with `gma3` or the **GrandMA3** desktop launcher.

The application runs as root. The launcher preserves `DISPLAY` and
`XAUTHORITY` so it can use the calling user's graphical session.

## Installed Files

- Application: `/root/MALightingTechnology/gma3_x.x.x/`
- Command: `/usr/local/bin/gma3`
- Desktop launcher: `~/.local/share/applications/gma3.desktop`
- Icon: `~/.local/share/gma3/gma3.ico`

`/usr/local/bin` is used instead of `/usr/bin`, which is read-only on Fedora
Atomic desktops such as Kinoite.

## Compatibility Fixes

The installer handles these issues automatically:

- Downloads a checksum-pinned `libprocps.so.8` into grandMA3's own library
  directory when required by `web_daemon`. System libraries are not replaced.
- Adds an application-local `libbz2.so.1.0` link when MA's bundled FFmpeg
  libraries require Debian's bzip2 SONAME.
- Builds and loads `gma3_stagemarker_fix.so` **only for grandMA3 2.5.1.1**.

### Stagemarker Workaround

grandMA3 2.5.1.1 leaves its built-in Stagemarker mesh index at `-1`, causing an
invalid read when the 3D viewer opens. `gma3_stagemarker_fix.c` intercepts only
that exact fault and substitutes the generic cube mesh. It does not patch the
grandMA3 executable or alter other fault handling.

This workaround is specific to **2.5.1.1** and must be reviewed before using it
with another grandMA3 version.

## NetworkManager Profiles

grandMA3 may report missing connection profiles or split profile names at
spaces. Rename affected profile IDs without changing their SSIDs or passwords:

```bash
nmcli connection modify "Old Profile Name" connection.id "OldProfileName"
```

If `USBNetwork` is missing, create an isolated placeholder that does not
automatically connect or alter networking:

```bash
nmcli connection add type ethernet ifname '' con-name USBNetwork \
  connection.autoconnect no ipv4.method disabled ipv6.method ignore
```

## Known Messages

- **RECOVERY MODE** is expected and does not prevent the UI or 3D viewer from
  working.
- Demo-show warnings about inconsistent face winding or reversed face normals
  are upstream model-asset warnings and can be ignored unless visual artifacts
  appear.
- `xset: command not found` may appear if your distribution does not provide
  the `xset` utility; it was not required for the tested 3D workflow.

## Uninstallation

```bash
sudo ./uninstall.sh
```

This removes all installed grandMA3 versions and show data under
`/root/MALightingTechnology`, the command, desktop launcher, and icon.
NetworkManager profile changes are left untouched.

## Credits

- Original installer: [routmoute/grandMA3-linux-installer](https://github.com/routmoute/grandMA3-linux-installer)
- Installation method discovered by johnsudaar and the [Audiofanzine forum](https://fr.audiofanzine.com/controleur-d-eclairage-informati/ma-lighting/grandma-onpc/forums/t.706000,grandma3-il-est-possible-de-le-faire-tourner-sur-linux.html)
