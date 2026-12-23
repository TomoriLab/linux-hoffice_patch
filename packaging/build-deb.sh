#!/bin/bash
# Build the linux-hoffice-patch .deb from a source checkout.
# Usage: packaging/build-deb.sh [-o output.deb] [-v version]
set -euo pipefail

root=$(dirname "$(readlink -f -- "$0")")/..
root=$(readlink -f -- "$root")
version="1.0.0"
output=""

while [ $# -gt 0 ]; do
    case "$1" in
        -o|--output) output=$2; shift 2 ;;
        -v|--version) version=$2; shift 2 ;;
        *) echo "unknown argument: $1" >&2; exit 1 ;;
    esac
done

package="linux-hoffice-patch"
arch="amd64"
dest="${output:-$root/${package}_${version}_${arch}.deb}"

python3 "$root/tools/test_patch.py"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage="$work/stage"
mkdir -p "$stage/DEBIAN" "$stage/usr/bin" "$stage/usr/share/$package"

# Install the patch tool tree. patch.sh resolves its own directory through
# readlink, so the /usr/bin symlink below keeps relative paths working.
cp -a "$root/patch.sh" "$root/tools" "$root/runtime" "$root/README.md" "$stage/usr/share/$package/"
ln -s "../share/$package/patch.sh" "$stage/usr/bin/hoffice-patch"

installed_size=$(du -sk --apparent-size "$stage/usr" | cut -f1)
mkdir -p "$stage/usr/share/doc/$package"
cp "$root/README.md" "$stage/usr/share/doc/$package/README.md"
cat > "$stage/usr/share/doc/$package/changelog" <<EOF
$package ($version) unstable; urgency=medium

  * Initial release of the compatibility patch tool as a .deb package.

 -- Euiseo Cha <escha@zeroday0619.dev>  $(date -R)
EOF
gzip -9n "$stage/usr/share/doc/$package/changelog"
cat > "$stage/usr/share/doc/$package/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: linux-hoffice_patch
Upstream-Contact: https://github.com/INMD1/linux-hoffice_patch
Source: https://github.com/INMD1/linux-hoffice_patch

Files: *
Copyright: See the upstream repository. No license file was present in the
 original source tree.
License: see upstream repository
EOF
find "$stage" -type d -exec chmod 755 {} +
find "$stage" -type f -perm /111 -exec chmod 755 {} +
find "$stage" -type f ! -perm /111 -exec chmod 644 {} +
cat > "$stage/DEBIAN/control" <<EOF
Package: $package
Version: $version
Section: utils
Priority: optional
Architecture: $arch
Maintainer: Euiseo Cha <escha@zeroday0619.dev>
Depends: python3 (>= 3.9), gcc, binutils, dpkg-dev, libasound2t64 | libasound2
Homepage: https://github.com/INMD1/linux-hoffice_patch
Installed-Size: $installed_size
Description: Compatibility patch tool for Hancom Office 2022 Beta on Linux
 Patches a user-supplied Hancom Office 2022 Beta amd64 .deb and writes a
 locally installable patched package. The original package is opened
 read-only and is never downloaded or installed by this tool.
EOF

( cd "$stage" && find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums )

dpkg-deb --root-owner-group -Zxz -z6 --threads-max=2 --build "$stage" "$dest"
echo "built $dest"
