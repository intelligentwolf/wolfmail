#!/usr/bin/env bash
# Publish signed, content-hashed WolfMail Linux package repositories (apt, rpm, pacman, aur)
# to GitHub Pages at https://intelligentwolf.github.io/wolfmail/linux/
#
# Modeled directly on WolfViewer's ~/wolfviewer-releases/{make_aur.sh,publish_linux_repos.sh}
# and WolfBasic's packaging/linux/publish-linux-repos.sh, with APT Acquire-By-Hash enabled:
#   - APT:    dists/stable/main/binary-amd64/by-hash/{MD5Sum,SHA1,SHA256,SHA512}/<digest>
#             + InRelease (clearsigned) + Release.gpg (detached) over Release
#   - RPM:    every .rpm rpmsign'd + createrepo_c --checksum sha256 + repomd.xml.asc + repomd.xml.key
#   - Pacman: every .pkg.tar.zst .sig + signed database (repo-add --sign, SigLevel = Required DatabaseRequired)
#   - AUR:    aur/wolfmail-bin/{PKGBUILD,.SRCINFO,wolfmail.install} -> aur/wolfmail-bin.tar.gz + .sig
#   - Root:   SHA256SUMS + SHA256SUMS.asc over every file in linux/
#   - Deploy: verified locally against SHA256SUMS, pushed atomically as an orphan gh-pages commit
#
# Usage:
#   ./packaging/linux/publish-linux-repos.sh <version, e.g. 0.1.16> [release-dir, default ~/wolfmail-releases]
set -euo pipefail

VERSION="${1:?version (e.g. 0.1.16)}"
REL_HOME="${2:-$HOME/wolfmail-releases}"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "Error: invalid version '$VERSION'" >&2; exit 1; }

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/setup.sh" && -f "$SCRIPT_DIR/wolfmail.repo" ]]; then
    LINUX_SRC="$SCRIPT_DIR"
else
    LINUX_SRC="/home/paulc/NetBeansProjects/alex/wolfmail/packaging/linux"
fi

HERE="$(cd "$REL_HOME" && pwd)"
export TMPDIR="$HERE/.tmp"
mkdir -p "$TMPDIR"
export GNUPGHOME="$HERE/keys/gnupg"
FPR="$(tr -d '[:space:]' < "$HERE/keys/linux-repo-key.fpr")"
PKGDIR="$HERE/packages/$VERSION"
STAGE="$HERE/linux-repo-staging"
PAGES_STAGE="$HERE/gh-pages-stage"
AUR_ROOT="$HERE/aur"
AURSRC="$AUR_ROOT/wolfmail-bin"
URLBASE="https://intelligentwolf.github.io/wolfmail/linux"
GH_REPO="intelligentwolf/wolfmail"

DEB_NAME="wolfmail_${VERSION}_amd64.deb"
RPM_NAME="wolfmail-${VERSION}-1.x86_64.rpm"
ARCH_NAME="wolfmail-${VERSION}-1-x86_64.pkg.tar.zst"
TGZ_NAME="wolfmail-${VERSION}-linux-x86_64.tar.gz"

mkdir -p "$PKGDIR"
echo "== Downloading v${VERSION} Linux release assets from GitHub ($GH_REPO)"
gh release download "v${VERSION}" --repo "$GH_REPO" \
  --dir "$PKGDIR" --clobber \
  -p "$DEB_NAME" -p "$RPM_NAME" -p "$ARCH_NAME" -p "$TGZ_NAME"

DEB="$PKGDIR/$DEB_NAME"
RPM="$PKGDIR/$RPM_NAME"
ARCHPKG="$PKGDIR/$ARCH_NAME"
TGZ="$PKGDIR/$TGZ_NAME"
for f in "$DEB" "$RPM" "$ARCHPKG" "$TGZ"; do
    [[ -s "$f" ]] || { echo "MISSING $f" >&2; exit 1; }
done

rm -rf "$STAGE" "$PAGES_STAGE" "$AURSRC"
mkdir -p "$STAGE"/{apt/pool/main,apt/dists/stable/main/binary-amd64,rpm,arch/x86_64,aur} "$AURSRC"

echo "== Exporting GPG public keys & staging setup files (key $FPR)"
gpg --batch --yes --export --armor "$FPR" > "$STAGE/wolfmail-archive-key.asc"
gpg --batch --yes --export "$FPR" > "$STAGE/wolfmail-archive-keyring.gpg"
cp "$STAGE/wolfmail-archive-key.asc" "$HERE/keys/wolfmail-archive-key.asc"
cp "$STAGE/wolfmail-archive-keyring.gpg" "$HERE/keys/wolfmail-archive-keyring.gpg"
cp "$LINUX_SRC/setup.sh" "$STAGE/setup.sh"
cp "$LINUX_SRC/wolfmail.repo" "$STAGE/wolfmail.repo"
chmod 755 "$STAGE/setup.sh"
chmod 644 "$STAGE/wolfmail.repo" "$STAGE/"*.asc "$STAGE/"*.gpg

echo "== Building & signing hashed APT repository (Acquire-By-Hash + InRelease + Release.gpg)"
cp "$DEB" "$STAGE/apt/pool/main/"
UID_GID="$(id -u):$(id -g)"
docker run --rm -v "$STAGE/apt:/repo" ubuntu:22.04 bash -c "set -euo pipefail
  export DEBIAN_FRONTEND=noninteractive
  apt-get update >/dev/null
  apt-get install -y --no-install-recommends apt-utils gzip >/dev/null
  cd /repo
  BIN=dists/stable/main/binary-amd64
  LC_ALL=C apt-ftparchive packages pool > \"\$BIN/Packages\"
  gzip -9kf \"\$BIN/Packages\"
  for spec in MD5Sum:md5sum SHA1:sha1sum SHA256:sha256sum SHA512:sha512sum; do
    dir=\"\${spec%%:*}\"
    cmd=\"\${spec##*:}\"
    mkdir -p \"\$BIN/by-hash/\$dir\"
    for f in Packages Packages.gz; do
      h=\"\$(\$cmd \"\$BIN/\$f\" | awk '{print \$1}')\"
      cp \"\$BIN/\$f\" \"\$BIN/by-hash/\$dir/\$h\"
    done
  done
  LC_ALL=C apt-ftparchive \
    -o APT::FTPArchive::Release::Origin='IntelligentWolf Ltd' \
    -o APT::FTPArchive::Release::Label='WolfMail' \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures=amd64 \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Acquire-By-Hash=yes \
    -o APT::FTPArchive::Release::Description='WolfMail desktop email client' \
    release dists/stable > dists/stable/Release
  chown -R $UID_GID /repo"
gpg --batch --yes --local-user "$FPR" --clearsign -o "$STAGE/apt/dists/stable/InRelease" "$STAGE/apt/dists/stable/Release"
gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/apt/dists/stable/Release.gpg" "$STAGE/apt/dists/stable/Release"
gpg --batch --verify "$STAGE/apt/dists/stable/InRelease" 2>/dev/null
gpg --batch --verify "$STAGE/apt/dists/stable/Release.gpg" "$STAGE/apt/dists/stable/Release" 2>/dev/null

echo "== Signing RPM package (rpmsign) & building SHA-256 hashed createrepo_c metadata"
cp "$RPM" "$STAGE/rpm/"
GNUPG_TMP="$(mktemp -d -p "$TMPDIR")"
cp -a "$GNUPGHOME/." "$GNUPG_TMP/"
rm -f "$GNUPG_TMP"/S.* "$GNUPG_TMP"/.#lk*
cp "$STAGE/wolfmail-archive-key.asc" "$GNUPG_TMP/wolfmail-archive-key.asc"
chmod -R a+rX "$GNUPG_TMP"
docker run --rm -v "$STAGE/rpm:/rpm" -v "$GNUPG_TMP:/gnupg-src:ro" fedora:latest bash -c "set -euo pipefail
  dnf -y -q install rpm-sign createrepo_c >/dev/null
  cp -a /gnupg-src /tmp/gnupg
  chmod 700 /tmp/gnupg
  export GNUPGHOME=/tmp/gnupg
  rpmsign --define '_gpg_name $FPR' --define '__gpg /usr/bin/gpg' --addsign /rpm/$RPM_NAME
  rpm --import /tmp/gnupg/wolfmail-archive-key.asc
  rpm -K /rpm/$RPM_NAME
  createrepo_c --checksum sha256 -q /rpm
  chown -R $UID_GID /rpm"
rm -rf "$GNUPG_TMP"
gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/rpm/repodata/repomd.xml.asc" "$STAGE/rpm/repodata/repomd.xml"
cp "$STAGE/wolfmail-archive-key.asc" "$STAGE/rpm/repodata/repomd.xml.key"
gpg --batch --verify "$STAGE/rpm/repodata/repomd.xml.asc" "$STAGE/rpm/repodata/repomd.xml" 2>/dev/null

echo "== Building & signing Pacman repository (package .sig + repo-add --sign)"
cp "$ARCHPKG" "$STAGE/arch/x86_64/"
gpg --batch --yes --local-user "$FPR" --detach-sign -o "$STAGE/arch/x86_64/${ARCH_NAME}.sig" "$STAGE/arch/x86_64/$ARCH_NAME"
(cd "$STAGE/arch/x86_64" && repo-add --quiet --sign --key "$FPR" wolfmail.db.tar.gz "$ARCH_NAME")
(cd "$STAGE/arch/x86_64" && for l in wolfmail.db wolfmail.db.sig wolfmail.files wolfmail.files.sig; do
    [[ -L "$l" ]] && cp --remove-destination "$(readlink "$l")" "$l"
done)
gpg --batch --verify "$STAGE/arch/x86_64/${ARCH_NAME}.sig" "$STAGE/arch/x86_64/$ARCH_NAME" 2>/dev/null
gpg --batch --verify "$STAGE/arch/x86_64/wolfmail.db.sig" "$STAGE/arch/x86_64/wolfmail.db" 2>/dev/null
gpg --batch --verify "$STAGE/arch/x86_64/wolfmail.files.sig" "$STAGE/arch/x86_64/wolfmail.files" 2>/dev/null

echo "== Building & signing AUR makepkg bundle (wolfmail-bin.tar.gz + .sig)"
TGZ_SHA256="$(sha256sum "$TGZ" | awk '{print $1}')"
ARCH_DEPS="$(tar --zstd -xOf "$ARCHPKG" .PKGINFO | sed -n 's/^depend = //p' | sort -u | sed "s/.*/'&'/" | paste -sd' ')"
[[ -n "$ARCH_DEPS" ]] || { echo "Error: could not extract depends=() from $ARCHPKG" >&2; exit 1; }

cat > "$AURSRC/PKGBUILD" <<EOF
# Maintainer: IntelligentWolf Ltd <paul@wolf.uk.com>
pkgname=wolfmail-bin
pkgver=${VERSION}
pkgrel=1
pkgdesc="Fast, private desktop email, calendar and contacts client"
arch=('x86_64')
url="https://intelligentwolf.com/wolfmail"
license=('GPL-3.0-or-later')
depends=(${ARCH_DEPS})
provides=('wolfmail' 'wolf-mail')
conflicts=('wolfmail' 'wolf-mail')
replaces=('wolf-mail')
options=('!strip' '!debug' '!lto' '!emptydirs')
install=wolfmail.install
source=("wolfmail-\${pkgver}-linux-x86_64.tar.gz::https://github.com/${GH_REPO}/releases/download/v\${pkgver}/${TGZ_NAME}")
sha256sums=('${TGZ_SHA256}')

package() {
  local top
  top="\$(find "\$srcdir" -mindepth 1 -maxdepth 1 -type d | head -1)"
  install -Dm755 "\$top/wolfmail" "\$pkgdir/usr/bin/wolfmail"
  install -Dm644 "\$top/wolfmail.desktop" "\$pkgdir/usr/share/applications/wolfmail.desktop"
  install -Dm644 "\$top/icons/32x32.png" "\$pkgdir/usr/share/icons/hicolor/32x32/apps/wolfmail.png"
  install -Dm644 "\$top/icons/64x64.png" "\$pkgdir/usr/share/icons/hicolor/64x64/apps/wolfmail.png"
  install -Dm644 "\$top/icons/128x128.png" "\$pkgdir/usr/share/icons/hicolor/128x128/apps/wolfmail.png"
  install -Dm644 "\$top/icons/256x256.png" "\$pkgdir/usr/share/icons/hicolor/256x256/apps/wolfmail.png"
  install -Dm644 "\$top/icons/256x256.png" "\$pkgdir/usr/share/icons/hicolor/256x256@2/apps/wolfmail.png"
  install -Dm644 "\$top/icons/512x512.png" "\$pkgdir/usr/share/icons/hicolor/512x512/apps/wolfmail.png"
  install -Dm644 "\$top/icons/wolfmail.svg" "\$pkgdir/usr/share/icons/hicolor/scalable/apps/wolfmail.svg"
  install -Dm644 "\$top/uk.co.intelligentwolf.wolfmail.metainfo.xml" "\$pkgdir/usr/share/metainfo/uk.co.intelligentwolf.wolfmail.metainfo.xml"
  install -Dm644 "\$top/LICENSE" "\$pkgdir/usr/share/doc/wolfmail/copyright"
  printf 'Installed with makepkg from wolfmail-bin (wolfmail AUR bundle). Update it the same way.\n' \
    | install -Dm644 /dev/stdin "\$pkgdir/usr/share/wolfmail/wolfmail-package"
}
EOF

cat > "$AURSRC/wolfmail.install" <<'EOF'
post_install() {
  update-desktop-database -q /usr/share/applications 2>/dev/null || true
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
}
post_upgrade() { post_install; }
post_remove() { post_install; }
EOF

(cd "$AURSRC" && makepkg --printsrcinfo > .SRCINFO)
cp "$AURSRC/PKGBUILD" "$STAGE/aur/PKGBUILD"
tar -C "$AUR_ROOT" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@0" \
    -czf "$STAGE/aur/wolfmail-bin.tar.gz" wolfmail-bin/PKGBUILD wolfmail-bin/.SRCINFO wolfmail-bin/wolfmail.install
gpg --batch --yes --local-user "$FPR" --detach-sign -o "$STAGE/aur/wolfmail-bin.tar.gz.sig" "$STAGE/aur/wolfmail-bin.tar.gz"
gpg --batch --verify "$STAGE/aur/wolfmail-bin.tar.gz.sig" "$STAGE/aur/wolfmail-bin.tar.gz" 2>/dev/null

echo "== Computing signed repository SHA-256 manifest"
(cd "$STAGE" && find . -type f ! -name 'SHA256SUMS*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "$STAGE/SHA256SUMS"
cp "$STAGE/SHA256SUMS" "$HERE/linux-repo.sha256"
gpg --batch --yes --local-user "$FPR" --armor --detach-sign -o "$STAGE/SHA256SUMS.asc" "$STAGE/SHA256SUMS"
gpg --batch --verify "$STAGE/SHA256SUMS.asc" "$STAGE/SHA256SUMS" 2>/dev/null

echo "== Uploading signed RPM & Arch .sig back to GitHub Release v${VERSION}"
gh release upload "v${VERSION}" \
  "$STAGE/rpm/$RPM_NAME" \
  "$STAGE/arch/x86_64/${ARCH_NAME}.sig" \
  --repo "$GH_REPO" --clobber

echo "== Dispatching release.yml verify_only_tag=v${VERSION} to re-attest & cosign-sign"
gh workflow run release.yml --repo "$GH_REPO" -f verify_only_tag="v${VERSION}"

echo "== Staging GitHub Pages tree for atomic orphan gh-pages push"
mkdir -p "$PAGES_STAGE/linux"
touch "$PAGES_STAGE/.nojekyll"
cp -a "$STAGE/." "$PAGES_STAGE/linux/"

cat > "$PAGES_STAGE/index.html" <<EOF
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>WolfMail Linux Package Repositories</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; max-width: 760px; margin: 48px auto; padding: 0 20px; line-height: 1.6; color: #18181b; background: #fafafa; }
    h1 { margin-bottom: 0.25rem; }
    pre { background: #18181b; color: #f4f4f5; padding: 14px 16px; border-radius: 8px; overflow-x: auto; }
    code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.92em; }
    a { color: #b91c1c; }
    ul { padding-left: 1.25rem; }
    @media (prefers-color-scheme: dark) {
      body { color: #f4f4f5; background: #111113; }
      pre { background: #27272a; }
      a { color: #f87171; }
    }
  </style>
</head>
<body>
  <h1>WolfMail Linux Package Repositories</h1>
  <p>Signed, content-hashed package repositories for <strong>WolfMail v${VERSION}</strong> (x86_64), maintained by IntelligentWolf Ltd.</p>
  <h2>One-line install</h2>
  <pre><code>sudo bash -c "\$(curl -fsSL ${URLBASE}/setup.sh)"</code></pre>
  <h2>Repository verification</h2>
  <p>GPG signing key fingerprint: <code>${FPR}</code></p>
  <ul>
    <li><a href="linux/wolfmail-archive-key.asc">wolfmail-archive-key.asc</a> (armored public key)</li>
    <li><a href="linux/wolfmail-archive-keyring.gpg">wolfmail-archive-keyring.gpg</a> (binary keyring)</li>
    <li><a href="linux/SHA256SUMS">SHA256SUMS</a> &amp; <a href="linux/SHA256SUMS.asc">SHA256SUMS.asc</a></li>
    <li>APT (<code>Acquire-By-Hash</code>): <code>${URLBASE}/apt</code></li>
    <li>RPM (SHA-256 <code>createrepo_c</code> + <code>rpmsign</code>): <code>${URLBASE}/rpm</code></li>
    <li>Pacman (<code>SigLevel = Required DatabaseRequired</code>): <code>${URLBASE}/arch/\$arch</code></li>
    <li>AUR makepkg bundle: <a href="linux/aur/PKGBUILD">PKGBUILD</a>, <a href="linux/aur/wolfmail-bin.tar.gz">wolfmail-bin.tar.gz</a>, <a href="linux/aur/wolfmail-bin.tar.gz.sig">.sig</a></li>
  </ul>
  <p><a href="https://intelligentwolf.com/wolfmail">Download WolfMail for Windows, macOS &amp; Linux</a> · <a href="https://github.com/${GH_REPO}/releases/latest">GitHub Releases</a></p>
</body>
</html>
EOF

(cd "$PAGES_STAGE/linux" && find . -type f ! -name 'SHA256SUMS*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) | diff -q - "$HERE/linux-repo.sha256" >/dev/null \
  || { echo "ERROR: staged gh-pages linux/ tree does not match linux-repo.sha256" >&2; exit 1; }

echo "== Pushing orphan gh-pages branch to https://github.com/${GH_REPO}.git"
gh auth setup-git >/dev/null 2>&1 || true
(
  cd "$PAGES_STAGE"
  git init -b gh-pages >/dev/null
  git config user.name "IntelligentWolf Release"
  git config user.email "paul@wolf.uk.com"
  git add -A
  git commit -q -m "Publish WolfMail Linux repositories v${VERSION}"
  git push --force "https://github.com/${GH_REPO}.git" gh-pages:gh-pages
)

echo "== Ensuring GitHub Pages is enabled on ${GH_REPO} (gh-pages /)"
if ! gh api "repos/${GH_REPO}/pages" >/dev/null 2>&1; then
  gh api -X POST "repos/${GH_REPO}/pages" -f build_type=legacy -f 'source[branch]=gh-pages' -f 'source[path]=/' >/dev/null
  echo "  GitHub Pages enabled."
else
  echo "  GitHub Pages already enabled."
fi

echo "== Waiting for live CDN (${URLBASE}/SHA256SUMS) to match published manifest..."
LOCAL_SUM_SHA="$(sha256sum "$HERE/linux-repo.sha256" | awk '{print $1}')"
matched=0
for attempt in $(seq 1 36); do
  if curl -fsSL -H "Cache-Control: no-cache" "${URLBASE}/SHA256SUMS?t=$(date +%s)" -o "$TMPDIR/live-SHA256SUMS" 2>/dev/null; then
    LIVE_SUM_SHA="$(sha256sum "$TMPDIR/live-SHA256SUMS" | awk '{print $1}')"
    if [[ "$LIVE_SUM_SHA" == "$LOCAL_SUM_SHA" ]]; then
      echo "  Live SHA256SUMS matched on attempt ${attempt}."
      matched=1
      break
    fi
  fi
  sleep 5
done
[[ "$matched" == "1" ]] || { echo "ERROR: GitHub Pages did not serve updated SHA256SUMS within 180s" >&2; exit 1; }

echo "== Verifying live HTTPS endpoints, GPG signatures & APT by-hash index"
VERIFY_TMP="$(mktemp -d -p "$TMPDIR")"
trap 'rm -rf "$VERIFY_TMP"' EXIT

curl -fsSL "$URLBASE/apt/dists/stable/InRelease" | gpg --batch --verify 2>/dev/null && echo "  [OK] APT InRelease clearsignature verified"
curl -fsSL "$URLBASE/apt/dists/stable/Release" -o "$VERIFY_TMP/Release"
curl -fsSL "$URLBASE/apt/dists/stable/Release.gpg" | gpg --batch --verify - "$VERIFY_TMP/Release" 2>/dev/null && echo "  [OK] APT Release.gpg detached signature verified"

PKG_GZ_SHA="$(sha256sum "$STAGE/apt/dists/stable/main/binary-amd64/Packages.gz" | awk '{print $1}')"
curl -fsSL "$URLBASE/apt/dists/stable/main/binary-amd64/by-hash/SHA256/${PKG_GZ_SHA}" -o "$VERIFY_TMP/byhash-Packages.gz"
GOT_BYHASH_SHA="$(sha256sum "$VERIFY_TMP/byhash-Packages.gz" | awk '{print $1}')"
[[ "$GOT_BYHASH_SHA" == "$PKG_GZ_SHA" ]] || { echo "ERROR: APT by-hash SHA256 mismatch ($GOT_BYHASH_SHA != $PKG_GZ_SHA)" >&2; exit 1; }
echo "  [OK] APT by-hash/SHA256/${PKG_GZ_SHA} verified"

curl -fsSL "$URLBASE/rpm/repodata/repomd.xml" -o "$VERIFY_TMP/repomd.xml"
curl -fsSL "$URLBASE/rpm/repodata/repomd.xml.asc" | gpg --batch --verify - "$VERIFY_TMP/repomd.xml" 2>/dev/null && echo "  [OK] RPM repomd.xml.asc signature verified"

curl -fsSL "$URLBASE/arch/x86_64/wolfmail.db" -o "$VERIFY_TMP/wolfmail.db"
curl -fsSL "$URLBASE/arch/x86_64/wolfmail.db.sig" | gpg --batch --verify - "$VERIFY_TMP/wolfmail.db" 2>/dev/null && echo "  [OK] Pacman wolfmail.db.sig database signature verified"

curl -fsSL "$URLBASE/aur/wolfmail-bin.tar.gz" -o "$VERIFY_TMP/wolfmail-bin.tar.gz"
curl -fsSL "$URLBASE/aur/wolfmail-bin.tar.gz.sig" | gpg --batch --verify - "$VERIFY_TMP/wolfmail-bin.tar.gz" 2>/dev/null && echo "  [OK] AUR wolfmail-bin.tar.gz.sig bundle signature verified"

curl -fsSL "$URLBASE/SHA256SUMS" -o "$VERIFY_TMP/SHA256SUMS"
curl -fsSL "$URLBASE/SHA256SUMS.asc" | gpg --batch --verify - "$VERIFY_TMP/SHA256SUMS" 2>/dev/null && echo "  [OK] Repository SHA256SUMS.asc signature verified"

for u in setup.sh wolfmail.repo wolfmail-archive-key.asc wolfmail-archive-keyring.gpg \
         SHA256SUMS SHA256SUMS.asc \
         "apt/pool/main/$DEB_NAME" "apt/dists/stable/main/binary-amd64/by-hash/SHA256/$PKG_GZ_SHA" \
         "rpm/$RPM_NAME" "rpm/repodata/repomd.xml.key" \
         "arch/x86_64/$ARCH_NAME" "arch/x86_64/${ARCH_NAME}.sig" "arch/x86_64/wolfmail.db" \
         aur/PKGBUILD aur/wolfmail-bin.tar.gz aur/wolfmail-bin.tar.gz.sig; do
    code="$(curl -sI -o /dev/null -w '%{http_code}' "$URLBASE/$u")"
    printf '  %-72s HTTP %s\n' "$u" "$code"
    [[ "$code" == "200" ]] || { echo "Expected HTTP 200 for $URLBASE/$u" >&2; exit 1; }
done

echo "LINUX REPOSITORIES PUBLISHED & VERIFIED: $VERSION"
