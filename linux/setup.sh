#!/bin/bash
# WolfMail — add the IntelligentWolf Linux package repository and install WolfMail.
#
#   sudo bash -c "$(curl -fsSL https://intelligentwolf.github.io/wolfmail/linux/setup.sh)"
#
# Supported: Debian, Ubuntu, Linux Mint, Pop!_OS (apt with Acquire-By-Hash);
# Fedora, RHEL, CentOS, Rocky, Alma (dnf); openSUSE (zypper);
# Arch Linux, Manjaro, EndeavourOS, Omarchy (pacman). 64-bit x86 (x86_64) only.
# Signing key fingerprint: D77C96008E151FCFDB86C5EDC79D31C5C2B3E293
set -euo pipefail

BASE="https://intelligentwolf.github.io/wolfmail/linux"
FPR="D77C96008E151FCFDB86C5EDC79D31C5C2B3E293"

say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "Run this as root: sudo bash -c \"\$(curl -fsSL $BASE/setup.sh)\""
[ "$(uname -m)" = x86_64 ] || die "WolfMail binary packages require 64-bit x86 (x86_64); this machine is $(uname -m)."
command -v curl >/dev/null || die "curl is required."

. /etc/os-release
FAMILY=""
for id in ${ID:-} ${ID_LIKE:-}; do
    case "$id" in
        debian|ubuntu|linuxmint|pop)                 FAMILY=apt; break ;;
        fedora|rhel|centos|rocky|almalinux)          FAMILY=dnf; break ;;
        opensuse*|suse|sles)                         FAMILY=zypper; break ;;
        arch|archlinux|manjaro|endeavouros|omarchy)  FAMILY=pacman; break ;;
    esac
done
[ -n "$FAMILY" ] || die "No package repository for ${PRETTY_NAME:-this system}. Download a standalone package from https://github.com/intelligentwolf/wolfmail/releases/latest instead."
say "Setting up WolfMail repository for ${PRETTY_NAME:-$ID} ($FAMILY)"

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
curl -fsSL "$BASE/wolfmail-archive-key.asc" -o "$TMP/key.asc"
if command -v gpg >/dev/null; then
    got="$(gpg --batch --with-colons --show-keys "$TMP/key.asc" 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')" || true
    [ "$got" = "$FPR" ] || die "Downloaded signing key fingerprint '$got' does not match expected '$FPR'. Aborting."
fi

case "$FAMILY" in
apt)
    install -d -m 0755 /etc/apt/keyrings
    if command -v gpg >/dev/null; then
        gpg --batch --yes --dearmor -o /etc/apt/keyrings/wolfmail.gpg "$TMP/key.asc"
    else
        curl -fsSL "$BASE/wolfmail-archive-keyring.gpg" -o /etc/apt/keyrings/wolfmail.gpg
    fi
    chmod 0644 /etc/apt/keyrings/wolfmail.gpg
    cat > /etc/apt/sources.list.d/wolfmail.sources <<EOF
Types: deb
URIs: $BASE/apt
Suites: stable
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/wolfmail.gpg
EOF
    apt-get update
    apt-get install -y wolfmail
    ;;
dnf)
    curl -fsSL "$BASE/wolfmail.repo" -o /etc/yum.repos.d/wolfmail.repo
    rpm --import "$TMP/key.asc"
    dnf install -y wolfmail
    ;;
zypper)
    rpm --import "$TMP/key.asc"
    zypper --non-interactive removerepo wolfmail >/dev/null 2>&1 || true
    zypper --non-interactive addrepo --refresh --check "$BASE/rpm" wolfmail
    zypper --non-interactive --gpg-auto-import-keys refresh wolfmail
    zypper --non-interactive install wolfmail
    ;;
pacman)
    if [ ! -d /etc/pacman.d/gnupg ]; then
        pacman-key --init
    fi
    pacman-key --add "$TMP/key.asc"
    pacman-key --lsign-key "$FPR"
    if ! grep -q '^\[wolfmail\]' /etc/pacman.conf; then
        cat >> /etc/pacman.conf <<'EOF'

[wolfmail]
SigLevel = Required DatabaseRequired
Server = https://intelligentwolf.github.io/wolfmail/linux/arch/$arch
EOF
    fi
    pacman -Syu --noconfirm --needed wolfmail
    ;;
esac

say "WolfMail is installed. Launch WolfMail from your applications menu, or run: wolfmail"
