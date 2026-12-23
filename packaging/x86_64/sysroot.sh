#!/bin/bash
# sysroot.sh: a Renku OS x86_64 sysroot on Linux for cross-building the CUPS stack.
# haiku, haiku_devel and gcc_syslibs come from Renku's system repository (gcc_syslibs 13.3
# matches the gcc 13.3 cross compiler); the libraries the ports link against come from
# HaikuPorts, which Renku x86_64 uses for ports.
#
#   WORK=~/.cache/powerprint-x86_64 TOOLS=<haiku generated tree> bash packaging/x86_64/sysroot.sh
#
# TOOLS is a RenkuOS/Source generated.x86_64 directory with the host tools built
# (jam '<build>package' '<build>package_repo'); CROSS is the cross-tools bin directory.
set -euo pipefail

WORK=${WORK:-$HOME/.cache/powerprint-x86_64}
TOOLS=${TOOLS:?set TOOLS to a generated.x86_64 directory with the host tools}
CROSS=${CROSS:?set CROSS to the x86_64-unknown-haiku cross-tools bin directory}
RENKU=https://renkuos.freemyip.com/repo/x86_64
HP=https://haikuports-repository.cdn.haiku-os.org/master/x86_64/current

mkdir -p "$WORK/bin" "$WORK/pkgs"
T=$(find "$TOOLS/objects" -type d -path '*/release/tools' | head -1)
L=$(dirname "$(find "$TOOLS/objects" -name libbe_build.so | head -1)")
for t in package package_repo; do
	printf '#!/bin/sh\nLD_LIBRARY_PATH=%s exec %s "$@"\n' "$L" "$T/$t/$t" > "$WORK/bin/$t"
	chmod +x "$WORK/bin/$t"
done
PKG="$WORK/bin/package"

get() { [ -s "$WORK/pkgs/$2" ] || curl -fsSL -o "$WORK/pkgs/$2" "$1/packages/$2"; echo "$2"; }

# Renku's system packages
LIST=$(curl -fsSL "$RENKU/" | grep -oE 'packages/[^"]+\.hpkg' | sed 's|packages/||' | sort -u)
FILES=""
for name in haiku haiku_devel gcc_syslibs; do
	f=$(echo "$LIST" | grep -E "^$name-[0-9r][^-]*-[0-9]+-x86_64\.hpkg$" | sort -V | tail -1)
	[ -n "$f" ] || { echo "sysroot: no $name in $RENKU" >&2; exit 1; }
	FILES="$FILES $(get "$RENKU" "$f")"
done

# HaikuPorts: name -> version from its repository index
curl -fsSL -o "$WORK/haikuports.repo" "$HP/repo"
"$WORK/bin/package_repo" list -v "$WORK/haikuports.repo" | awk '
	/^\tname: /{n=$2} /^\tarchitecture: /{a=$2} /^\tversion: /{print n, $2, a}' > "$WORK/haikuports.ver"
PORTS="zlib openssl3 mdnsresponder libusb libjpeg_turbo libpng16 tiff lcms libexif libiconv
	libidn jbig2dec openjpeg libpaper2 gettext_libintl fontconfig freetype expat bzip2 brotli
	xz_utils zstd libdeflate libwebp libxml2 icu74"
for name in $PORTS; do
	for p in $name ${name}_devel; do
		line=$(awk -v n="$p" '$1 == n' "$WORK/haikuports.ver" | head -1)
		if [ -z "$line" ]; then
			[ "$p" = "$name" ] && { echo "sysroot: no $p in HaikuPorts" >&2; exit 1; }
			continue
		fi
		set -- $line
		FILES="$FILES $(get "$HP" "$1-$2-$3.hpkg")"
	done
done

# Extract everything as it would be under /boot/system. HaikuPorts' pkg-config files and
# libtool archives name /packages/<package>/.self paths; point those at the sysroot.
rm -rf "$WORK/sysroot"
mkdir -p "$WORK/sysroot/packages"
for f in $FILES; do
	"$PKG" extract -C "$WORK/sysroot" "$WORK/pkgs/$f"
	mkdir -p "$WORK/sysroot/packages/${f%-x86_64.hpkg}"
	ln -sfn ../.. "$WORK/sysroot/packages/${f%-x86_64.hpkg}/.self"
done
# gcc_syslibs_devel isn't in Renku's repository: link against gcc_syslibs 13.3 itself
for l in libstdc++.so libsupc++.so libgcc_s.so; do ln -sfn ../../lib/$l "$WORK/sysroot/develop/lib/$l"; done

# The cross gcc looks for headers and libraries under <sysroot>/boot/system, as on Renku
mkdir -p "$WORK/sr/boot"
ln -sfn ../../sysroot "$WORK/sr/boot/system"
ln -sfn ../sysroot/packages "$WORK/sr/packages"
echo "sysroot ready: $WORK/sysroot ($(echo $FILES | wc -w) packages)"
