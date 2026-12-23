#!/bin/bash
# build.sh: cross-build the CUPS stack for Renku OS x86_64 on Linux, from the RenkuOSPorts
# recipes (RenkuOS/RenkuOSPorts#52), and package it as .hpkg files.
#
#   WORK=~/.cache/powerprint-x86_64 CROSS=<cross-tools>/bin PORTS=<RenkuOSPorts checkout> \
#       bash packaging/x86_64/build.sh [port...]
#
# Needs the sysroot from sysroot.sh. Each port follows its recipe's BUILD and INSTALL, with
# /boot/system as the prefix (haikuporter's /packages/<name>/.self resolves to the same
# place on Renku). Packages land in $WORK/out.
set -euo pipefail

WORK=${WORK:-$HOME/.cache/powerprint-x86_64}
CROSS=${CROSS:?set CROSS to the x86_64-unknown-haiku cross-tools bin directory}
PORTS=${PORTS:?set PORTS to a RenkuOSPorts checkout}
HERE=$(cd "$(dirname "$0")" && pwd)
SR=$WORK/sr SYS=$WORK/sysroot OUT=$WORK/out
P=/boot/system
HOST=x86_64-unknown-haiku
JOBS=-j$(nproc)
mkdir -p "$WORK/src" "$WORK/stage" "$WORK/log" "$OUT"

export PATH="$CROSS:$WORK/bin:$PATH"
export CC="$HOST-gcc --sysroot=$SR" CXX="$HOST-g++ --sysroot=$SR"
export AR=$HOST-ar RANLIB=$HOST-ranlib STRIP=$HOST-strip NM=$HOST-nm LD=$HOST-ld
export CC_FOR_BUILD=gcc CXX_FOR_BUILD=g++
export LDFLAGS="-Wl,-rpath-link=$SYS/lib"
export PKG_CONFIG_SYSROOT_DIR=$SR
export PKG_CONFIG_LIBDIR=$SYS/develop/lib/pkgconfig:$SYS/lib/pkgconfig
unset PKG_CONFIG_PATH

# cups-config from the sysroot: compile and link flags point into the sysroot, while the
# CUPS directories it reports (server bin, data) stay the /boot/system ones
cat > "$WORK/bin/cups-config" <<EOF
#!/bin/sh
sh "$SYS/bin/cups-config" "\$@" | sed -e "s|-L$P|-L$SR$P|g" -e "s|-I$P|-I$SR$P|g"
EOF
chmod +x "$WORK/bin/cups-config"
ln -sf cups-config "$WORK/bin/$HOST-cups-config"
# some configure scripts only use pkg-config under the host-prefixed name when cross-building
ln -sf "$(command -v pkg-config)" "$WORK/bin/$HOST-pkg-config"

# CMake toolchain file for qpdf
cat > "$WORK/haiku.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Haiku)
set(CMAKE_SYSTEM_PROCESSOR x86_64)
set(CMAKE_C_COMPILER $CROSS/$HOST-gcc)
set(CMAKE_CXX_COMPILER $CROSS/$HOST-g++)
set(CMAKE_SYSROOT $SR)
set(CMAKE_FIND_ROOT_PATH $SR $SYS)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF

say() { printf '\n== %s\n' "$*"; }

# fetch URL SHA256 FILE: download into $WORK/src once and check the recipe's checksum
fetch() {
	local f=$WORK/src/$3
	[ -s "$f" ] || curl -fsSL -o "$f" "$1"
	echo "$2  $f" | sha256sum -c --quiet
}

# unpack PORT ARCHIVE DIR [PATCHSET]: a fresh source tree with the recipe's patches applied
unpack() {
	local d=$WORK/build/$1
	rm -rf "$d"; mkdir -p "$d"
	tar -xf "$WORK/src/$2" -C "$d"
	cd "$d/$3"
	if [ -n "${4:-}" ]; then patch -p1 -s < "$4"; fi
}

# autotools configure with haikuporter's directories for PORT
runConfigure() {
	local port=$1; shift
	./configure --host=$HOST --build=x86_64-pc-linux-gnu --with-sysroot="$SR" \
		--prefix=$P --exec-prefix=$P --bindir=$P/bin --sbindir=$P/bin --libdir=$P/lib \
		--includedir=$P/develop/headers --datadir=$P/data --datarootdir=$P/data \
		--sysconfdir=$P/settings --localstatedir=$P/var --mandir=$P/documentation/man \
		--infodir=$P/documentation/info --docdir=$P/documentation/packages/$port "$@"
}

# stage PORT: DESTDIR for make install
stage() { local s=$WORK/stage/$1; rm -rf "$s"; mkdir -p "$s"; echo "$s"; }

# sysroot_add STAGE: make an installed port visible to the ports built after it
sysroot_add() {
	cp -a --remove-destination "$1$P/." "$SYS/"
	find "$SYS/lib" -maxdepth 1 -name '*.la' -delete
	# the compiler searches develop/lib, where devel packages put their link names
	for l in "$1$P"/lib/*.so; do
		[ -e "$l" ] && ln -sfn "../../lib/$(basename "$l")" "$SYS/develop/lib/$(basename "$l")"
	done
}

# devel_libs ROOT LIB...: haikuporter's prepareInstalledDevelLibs and fixPkgconfig
devel_libs() {
	local root=$1; shift
	mkdir -p "$root/develop/lib"
	for l in "$@"; do
		rm -f "$root/lib/$l.la"
		[ -f "$root/lib/$l.a" ] && mv "$root/lib/$l.a" "$root/develop/lib/"
		if [ -L "$root/lib/$l.so" ]; then
			local soname
			soname=$($HOST-readelf -d "$root/lib/$l.so" | sed -n 's/.*SONAME.*\[\(.*\)\]/\1/p')
			rm "$root/lib/$l.so"
			ln -s "../../lib/$soname" "$root/develop/lib/$l.so"
		fi
	done
	if [ -d "$root/lib/pkgconfig" ]; then
		mkdir -p "$root/develop/lib"
		mv "$root/lib/pkgconfig" "$root/develop/lib/"
		sed -i -e "s|^libdir=.*|libdir=$P/develop/lib|" \
			-e "s|^includedir=.*|includedir=$P/develop/headers|" "$root"/develop/lib/pkgconfig/*.pc
	fi
}

# move ROOT DEST PATH...: haikuporter's packageEntries (PATH relative to ROOT)
move() {
	local root=$1 dest=$2; shift 2
	for e in "$@"; do
		mkdir -p "$dest/$(dirname "$e")"
		mv "$root/$e" "$dest/$e"
	done
}

# hpkg NAME VERSION-REVISION ROOT: write .PackageInfo from the INFO_* variables and create
# the package. INFO_PROVIDES and INFO_REQUIRES are one entry per line, as in the recipe.
hpkg() {
	local name=$1 ver=$2 root=$3
	{
		echo "name $name"
		echo "version $ver"
		echo "architecture x86_64"
		printf 'summary "%s"\n' "$INFO_SUMMARY"
		printf 'description "%s"\n' "${INFO_DESCRIPTION:-$INFO_SUMMARY}"
		echo 'packager "PowerPrint cross build <idumych@gmail.com>"'
		echo 'vendor "Haiku Project"'
		echo "copyrights {"; while IFS= read -r l; do [ -n "$l" ] && printf '\t"%s"\n' "$l"; done <<< "$INFO_COPYRIGHT"; echo "}"
		echo "licenses {"; while IFS= read -r l; do [ -n "$l" ] && printf '\t"%s"\n' "$l"; done <<< "$INFO_LICENSE"; echo "}"
		echo "urls { \"$INFO_URL\" }"
		echo "provides {"; while IFS= read -r l; do l=$(echo "$l" | xargs); [ -n "$l" ] && printf '\t%s\n' "$l"; done <<< "$name = ${ver%-*}"$'\n'"$INFO_PROVIDES"; echo "}"
		echo "requires {"; while IFS= read -r l; do l=$(echo "$l" | xargs); [ -n "$l" ] && printf '\t%s\n' "${l/#haiku/haiku >= r1~beta6}"; done <<< "$INFO_REQUIRES"; echo "}"
		[ -n "${INFO_EXTRA:-}" ] && echo "$INFO_EXTRA"
	} > "$root/.PackageInfo"
	# haiku_devel and friends would otherwise be matched by the haiku rule above
	sed -i -E 's/^\thaiku >= r1~beta6(_[a-z]+)/\thaiku\1/' "$root/.PackageInfo"
	rm -f "$OUT/$name-$ver-x86_64.hpkg"
	package create -q -C "$root" "$OUT/$name-$ver-x86_64.hpkg"
	# package create reports some .PackageInfo errors but still exits 0
	[ -s "$OUT/$name-$ver-x86_64.hpkg" ] || { echo "hpkg: $name wasn't created" >&2; exit 1; }
	echo "  $name-$ver-x86_64.hpkg"
	unset INFO_PROVIDES INFO_REQUIRES INFO_EXTRA INFO_DESCRIPTION
}

# shellcheck source=ports.sh
. "$HERE/ports.sh"

ALL="cups qpdf ghostscript_gpl libcupsfilters libppd cups_filters gutenprint9 cups_transport"
for port in ${@:-$ALL}; do
	say "$port"
	# not "|| ...": bash ignores set -e in a command that is part of an || list
	set +e
	( set -e; "port_$port" ) > "$WORK/log/$port.log" 2>&1
	rc=$?
	set -e
	[ $rc = 0 ] || { tail -30 "$WORK/log/$port.log"; exit 1; }
	grep '^  .*\.hpkg$' "$WORK/log/$port.log" || true
done
