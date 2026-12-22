#!/bin/bash
# Build WolfMail Linux packages (.deb, .rpm, .pkg.tar.zst) from the linux-x86_64 release tarball.
# Modeled directly on WolfViewer's .github/scripts/wolfviewer-linux-packages.sh and
# WolfBasic's .github/scripts/wolfbasic-linux-packages.sh.
#
#   wolfmail-linux-packages.sh deb|rpm|arch <wolfmail-VER-linux-x86_64.tar.gz> <version> <out dir>
set -euo pipefail

KIND="${1:?deb|rpm|arch}"
TARBALL="$(readlink -f "${2:?release tarball}")"
VERSION="${3:?version}"
OUT="$(mkdir -p "${4:?out dir}" && cd "$4" && pwd)"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "bad version '$VERSION'" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/x" "$WORK/root/usr/bin"
tar -C "$WORK/x" -xzf "$TARBALL"
shopt -s nullglob; TOPS=("$WORK"/x/*); shopt -u nullglob
[ "${#TOPS[@]}" -eq 1 ] || { echo "expected one folder in the tarball" >&2; exit 1; }
SRC="${TOPS[0]}"

for f in wolfmail wolfmail.desktop uk.co.intelligentwolf.wolfmail.metainfo.xml LICENSE \
         icons/32x32.png icons/64x64.png icons/128x128.png icons/256x256.png icons/512x512.png icons/wolfmail.svg; do
    [ -e "$SRC/$f" ] || { echo "missing expected file in tarball: $f" >&2; exit 1; }
done

install -Dm755 "$SRC/wolfmail" "$WORK/root/usr/bin/wolfmail"
install -Dm644 "$SRC/wolfmail.desktop" "$WORK/root/usr/share/applications/wolfmail.desktop"
install -Dm644 "$SRC/icons/32x32.png" "$WORK/root/usr/share/icons/hicolor/32x32/apps/wolfmail.png"
install -Dm644 "$SRC/icons/64x64.png" "$WORK/root/usr/share/icons/hicolor/64x64/apps/wolfmail.png"
install -Dm644 "$SRC/icons/128x128.png" "$WORK/root/usr/share/icons/hicolor/128x128/apps/wolfmail.png"
install -Dm644 "$SRC/icons/256x256.png" "$WORK/root/usr/share/icons/hicolor/256x256/apps/wolfmail.png"
install -Dm644 "$SRC/icons/256x256.png" "$WORK/root/usr/share/icons/hicolor/256x256@2/apps/wolfmail.png"
install -Dm644 "$SRC/icons/512x512.png" "$WORK/root/usr/share/icons/hicolor/512x512/apps/wolfmail.png"
install -Dm644 "$SRC/icons/wolfmail.svg" "$WORK/root/usr/share/icons/hicolor/scalable/apps/wolfmail.svg"
install -Dm644 "$SRC/uk.co.intelligentwolf.wolfmail.metainfo.xml" "$WORK/root/usr/share/metainfo/uk.co.intelligentwolf.wolfmail.metainfo.xml"
install -Dm644 "$SRC/LICENSE" "$WORK/root/usr/share/doc/wolfmail/copyright"

install -Dm644 /dev/stdin "$WORK/root/usr/share/wolfmail/wolfmail-package" <<'EOF'
Installed from the WolfMail package repository. Your system's package manager
(apt, dnf, zypper or pacman) installs WolfMail updates.
EOF

ELF="$WORK/root/usr/bin/wolfmail"

POSTINST='if command -v update-desktop-database >/dev/null 2>&1; then update-desktop-database -q /usr/share/applications || true; fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true; fi'

DESC_SHORT="Fast, private desktop email, calendar and contacts client"
DESC_LONG="WolfMail puts Gmail, Google Workspace, Outlook, Microsoft 365 and any IMAP/SMTP mailbox in one fast native desktop app, keeping your mail on your own computer."

case "$KIND" in
deb)
    PKG="$WORK/root"
    mkdir -p "$PKG/DEBIAN" "$WORK/shlib/debian"
    printf 'Source: wolfmail\n\nPackage: wolfmail\nArchitecture: amd64\n' > "$WORK/shlib/debian/control"
    DEPENDS="$(cd "$WORK/shlib" && dpkg-shlibdeps -O --ignore-missing-info -e "$ELF" 2>"$WORK/shlibdeps.log" \
               | sed -n 's/^shlibs:Depends=//p')" || { cat "$WORK/shlibdeps.log" >&2; exit 1; }
    [ -n "$DEPENDS" ] || { echo "dpkg-shlibdeps produced no dependencies" >&2; exit 1; }
    SIZE_KB="$(du -sk --exclude=DEBIAN "$PKG" | cut -f1)"
    cat > "$PKG/DEBIAN/control" <<EOF
Package: wolfmail
Version: ${VERSION}
Architecture: amd64
Maintainer: IntelligentWolf Ltd <paul@wolf.uk.com>
Section: mail
Priority: optional
Homepage: https://intelligentwolf.com/wolfmail
Installed-Size: ${SIZE_KB}
Depends: ${DEPENDS}, libayatana-appindicator3-1
Provides: wolf-mail
Replaces: wolf-mail (<< 0.1.16~)
Conflicts: wolf-mail (<< 0.1.16~)
Description: ${DESC_SHORT}
 ${DESC_LONG}
EOF
    printf '#!/bin/sh\nset -e\n%s\nexit 0\n' "$POSTINST" > "$PKG/DEBIAN/postinst"
    printf '#!/bin/sh\nset -e\n%s\nexit 0\n' "$POSTINST" > "$PKG/DEBIAN/postrm"
    chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/postrm"
    dpkg-deb --root-owner-group -Zxz --build "$PKG" "$OUT/wolfmail_${VERSION}_amd64.deb"
    dpkg-deb --info "$OUT/wolfmail_${VERSION}_amd64.deb" | sed -n '/Depends/p'
    ;;
rpm)
    mkdir -p "$WORK/rpm/"{BUILD,RPMS,SOURCES,SPECS,SRPMS,BUILDROOT}
    cat > "$WORK/rpm/SPECS/wolfmail.spec" <<EOF
%global debug_package %{nil}
%global __os_install_post %{nil}
%global __brp_mangle_shebangs %{nil}
%global _build_id_links none

Name:           wolfmail
Version:        ${VERSION}
Release:        1
Summary:        ${DESC_SHORT}
License:        GPL-3.0-or-later
URL:            https://intelligentwolf.com/wolfmail
ExclusiveArch:  x86_64
Requires:       libayatana-appindicator3.so.1()(64bit)
Provides:       wolf-mail = %{version}-%{release}
Obsoletes:      wolf-mail < 0.1.16

%description
${DESC_LONG}

%install
cp -a "${WORK}/root/." "%{buildroot}/"

%post
${POSTINST}

%postun
${POSTINST}

%files
/usr/bin/wolfmail
/usr/share/applications/wolfmail.desktop
/usr/share/icons/hicolor/32x32/apps/wolfmail.png
/usr/share/icons/hicolor/64x64/apps/wolfmail.png
/usr/share/icons/hicolor/128x128/apps/wolfmail.png
/usr/share/icons/hicolor/256x256/apps/wolfmail.png
/usr/share/icons/hicolor/256x256@2/apps/wolfmail.png
/usr/share/icons/hicolor/512x512/apps/wolfmail.png
/usr/share/icons/hicolor/scalable/apps/wolfmail.svg
/usr/share/metainfo/uk.co.intelligentwolf.wolfmail.metainfo.xml
/usr/share/doc/wolfmail/copyright
/usr/share/wolfmail/wolfmail-package
EOF
    rpmbuild --define "_topdir $WORK/rpm" -bb "$WORK/rpm/SPECS/wolfmail.spec" >"$WORK/rpmbuild.log" 2>&1 \
        || { tail -40 "$WORK/rpmbuild.log" >&2; exit 1; }
    RPM="$(find "$WORK/rpm/RPMS" -name 'wolfmail-*.rpm' | sed -n 1p)"
    [ -n "$RPM" ] || { echo "rpmbuild made no package" >&2; exit 1; }
    cp "$RPM" "$OUT/"
    echo "Requires:"; rpm -qp --requires "$RPM" | grep -v '^rpmlib(' | sed -n 1,80p
    ;;
arch)
    declare -A NEED=()
    while read -r so; do
        [ -n "$so" ] && NEED["$so"]=1
    done < <(readelf -d "$ELF" 2>/dev/null | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
    declare -A PKGS=(); MISSING=()
    for so in "${!NEED[@]}"; do
        owner="$(pacman -Fq "usr/lib/$so" 2>/dev/null | sed -n 1p)"
        if [ -z "$owner" ]; then
            owner="$(pacman -Fq "$so" 2>/dev/null | sed -n 1p)"
        fi
        if [ -n "$owner" ]; then PKGS["${owner##*/}"]=1; else MISSING+=("$so"); fi
    done
    [ "${#MISSING[@]}" -eq 0 ] || { echo "no Arch package provides: ${MISSING[*]}" >&2; exit 1; }
    PKGS["libayatana-appindicator"]=1
    DEPS="$(printf "'%s' " $(printf '%s\n' "${!PKGS[@]}" | sort))"
    mkdir -p "$WORK/arch"
    cat > "$WORK/arch/PKGBUILD" <<EOF
pkgname=wolfmail
pkgver=${VERSION}
pkgrel=1
pkgdesc="${DESC_SHORT}"
arch=('x86_64')
url="https://intelligentwolf.com/wolfmail"
license=('GPL-3.0-or-later')
depends=(${DEPS})
provides=('wolf-mail')
replaces=('wolf-mail')
conflicts=('wolf-mail')
options=('!strip' '!debug' '!lto' '!emptydirs')
install=wolfmail.install
package() {
    cp -a "${WORK}/root/." "\$pkgdir/"
}
EOF
    printf 'post_install() {\n%s\n}\npost_upgrade() {\n  post_install\n}\npost_remove() {\n  post_install\n}\n' "$POSTINST" > "$WORK/arch/wolfmail.install"
    (cd "$WORK/arch" && PKGDEST="$OUT" makepkg --nodeps --noconfirm -f >"$WORK/makepkg.log" 2>&1) \
        || { tail -40 "$WORK/makepkg.log" >&2; exit 1; }
    echo "depends: ${DEPS}"
    ;;
*)
    echo "unknown kind $KIND" >&2; exit 1 ;;
esac
ls -la "$OUT"
