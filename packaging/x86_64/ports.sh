# ports.sh: one function per RenkuOSPorts recipe, sourced by build.sh. Each follows the
# recipe's PATCH, BUILD and INSTALL; INFO_* come from its PROVIDES, REQUIRES and the rest.

port_cups() {
	local v=2.4.21 r=1 d=$PORTS/net-print/cups
	fetch https://github.com/OpenPrinting/cups/releases/download/v$v/cups-$v-source.tar.gz \
		7ec48cf2a818266a31f8c38cb4c986c689f7776605de83b352a55e7281bea70f cups-$v-source.tar.gz
	unpack cups cups-$v-source.tar.gz cups-$v "$d/patches/cups-$v.patchset"
	sed -i '/IdleExitTimeout/d' conf/cupsd.conf.in
	sed -i 's/^#TrustLocalhost No$/TrustLocalhost Yes/' conf/cups-files.conf.in
	grep -q '^TrustLocalhost Yes$' conf/cups-files.conf.in

	LDFLAGS="$LDFLAGS -lnetwork -lbsd" runConfigure cups \
		--localedir=$P/data/locale \
		--with-docdir=$P/data/cups/doc-root \
		--with-icondir=$P/data/icons \
		--with-menudir=$P/data/applications \
		--with-pkgconfpath=$P/lib/pkgconfig \
		--with-rcdir=no --with-xinetd=no \
		--with-tls=openssl --with-dnssd=mdnsresponder \
		--enable-libusb --enable-webif \
		--disable-pam --disable-gssapi --disable-dbus --disable-libpaper \
		--with-cups-user=lp --with-cups-group=lp --with-system-groups=root
	make $JOBS

	local s; s=$(stage cups)
	make install DESTDIR="$s" CUPS_USER="$(id -un)" CUPS_GROUP="$(id -gn)"
	local root=$s$P
	rm -rf "$root/var" "$root/data/applications" "$root/data/icons"
	mkdir -p "$root/data/launch" "$root/boot/post-install"
	sed -e "s|@CUPSD_BIN@|$P/bin/cupsd|" "$d/additional-files/cups.launch.in" \
		> "$root/data/launch/cups.launch"
	install -m 0755 "$d/additional-files/cups-finish-setup.sh" "$root/boot/post-install/"
	sysroot_add "$s"
	devel_libs "$root" libcups libcupsimage
	mkdir -p "$root/data/licenses"
	cp "$d/licenses/CUPS Exceptions to the Apache 2.0 License" "$root/data/licenses/"

	local libs=$WORK/stage/cups_libs devel=$WORK/stage/cups_devel
	rm -rf "$libs" "$devel"
	move "$root" "$libs" $(cd "$root" && ls lib/libcups.so.* lib/libcupsimage.so.*)
	move "$root" "$devel" bin/cups-config develop documentation/man/man1/cups-config.1
	for x in "$libs" "$devel"; do mkdir -p "$x/data" && cp -a "$root/data/licenses" "$x/data/"; done

	INFO_SUMMARY="The standards-based, open source printing system"
	INFO_DESCRIPTION="CUPS is the standards-based, open source printing system developed by OpenPrinting. This package contains the print scheduler (cupsd) with its web interface on http://localhost:631, the lp/lpr/lpstat/lpadmin/cancel command line tools, the ipp, ipps, lpd, socket, dnssd and usb backends, the basic CUPS filters, and the ipptool, ippfind and ippeveprinter IPP tools."
	INFO_COPYRIGHT=$'1997-2007 Easy Software Products\n2007-2019 Apple Inc.\n2020-2025 OpenPrinting'
	INFO_LICENSE=$'Apache v2\nCUPS Exceptions to the Apache 2.0 License'
	INFO_URL=https://openprinting.github.io/cups/
	local cmds="cancel cupsaccept cupsctl cupsd cupsdisable cupsenable cupsfilter cupsreject
		cupstestppd ippeveprinter ippfind ipptool lp lpadmin lpc lpinfo lpmove lpoptions lpq lpr
		lprm lpstat ppdc ppdhtml ppdi ppdmerge ppdpo"
	INFO_PROVIDES=$(for c in $cmds; do echo "cmd:$c = $v"; done)
	INFO_REQUIRES=$'haiku\ncups_libs == '"$v-$r"$' base\nlib:libdns_sd\nlib:libiconv\nlib:libstdc++\nlib:libusb_1.0\nlib:libz'
	INFO_EXTRA='global-writable-files {
	"settings/cups/cupsd.conf" keep-old
	"settings/cups/cupsd.conf.default" keep-old
	"settings/cups/cups-files.conf" keep-old
	"settings/cups/cups-files.conf.default" keep-old
	"settings/cups/snmp.conf" keep-old
	"settings/cups/snmp.conf.default" keep-old
	"settings/cups/ppd" directory keep-old
	"settings/cups/ssl" directory keep-old
}
users {
	lp real-name "CUPS printing user" home "/var/empty" shell "/bin/true" groups "lp"
}
groups {
	lp
}
post-install-scripts {
	"boot/post-install/cups-finish-setup.sh"
}'
	hpkg cups $v-$r "$root"

	INFO_SUMMARY="The CUPS client libraries"
	INFO_DESCRIPTION="libcups, the library programs use to talk to CUPS print servers, and libcupsimage, the CUPS raster library."
	INFO_PROVIDES=$'lib:libcups = 2\nlib:libcupsimage = 2'
	INFO_REQUIRES=$'haiku\nlib:libcrypto\nlib:libdns_sd\nlib:libiconv\nlib:libssl\nlib:libz'
	hpkg cups_libs $v-$r "$libs"

	INFO_SUMMARY="The CUPS client libraries (development files)"
	INFO_PROVIDES=$'cmd:cups_config = '"$v"$'\ndevel:libcups = 2\ndevel:libcupsimage = 2'
	INFO_REQUIRES="cups_libs == $v-$r base"
	hpkg cups_devel $v-$r "$devel"
}

port_qpdf() {
	local v=12.4.3 r=1 lv=30.4.3
	fetch https://github.com/qpdf/qpdf/releases/download/v$v/qpdf-$v.tar.gz \
		c65364f01a47bdbbe3347288fcb47974138192b780827ef815fc677429733563 qpdf-$v.tar.gz
	unpack qpdf qpdf-$v.tar.gz qpdf-$v
	cmake -S. -Bbuild -DCMAKE_TOOLCHAIN_FILE="$WORK/haiku.cmake" \
		-DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$P \
		-DCMAKE_INSTALL_BINDIR=bin -DCMAKE_INSTALL_DATAROOTDIR=data \
		-DCMAKE_INSTALL_DOCDIR=documentation/packages/qpdf \
		-DCMAKE_INSTALL_INCLUDEDIR=develop/headers -DCMAKE_INSTALL_LIBDIR=lib \
		-DCMAKE_INSTALL_MANDIR=documentation/man \
		-DBUILD_STATIC_LIBS=OFF -DBUILD_DOC=OFF -DINSTALL_EXAMPLES=OFF \
		-DUSE_IMPLICIT_CRYPTO=OFF -DREQUIRE_CRYPTO_OPENSSL=ON -DDEFAULT_CRYPTO=openssl
	make -C build $JOBS
	local s; s=$(stage qpdf)
	DESTDIR="$s" make -C build install
	local root=$s$P
	sysroot_add "$s"
	devel_libs "$root" libqpdf
	local devel=$WORK/stage/qpdf_devel tools=$WORK/stage/qpdf_tools
	rm -rf "$devel" "$tools"
	move "$root" "$devel" develop lib/cmake
	move "$root" "$tools" bin documentation/man

	INFO_COPYRIGHT="2005-2025 Jay Berkenbilt"
	INFO_LICENSE=$'Apache v2\nArtistic v2.0'
	INFO_URL=https://qpdf.sourceforge.io/
	INFO_SUMMARY="A content-preserving PDF transformation library"
	INFO_DESCRIPTION="QPDF is a library and command-line tool that does structural, content-preserving transformations on PDF files."
	INFO_PROVIDES="lib:libqpdf = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'haiku\nlib:libcrypto\nlib:libjpeg\nlib:libssl\nlib:libstdc++\nlib:libz'
	hpkg qpdf $v-$r "$root"
	INFO_SUMMARY="A content-preserving PDF transformation library (development files)"
	INFO_PROVIDES="devel:libqpdf = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'qpdf == '"$v-$r"$' base\ndevel:libcrypto\ndevel:libjpeg\ndevel:libz'
	hpkg qpdf_devel $v-$r "$devel"
	INFO_SUMMARY="QPDF command line tools"
	INFO_PROVIDES=$'cmd:fix_qdf = '"$v"$'\ncmd:qpdf = '"$v"$'\ncmd:zlib_flate = '"$v"
	INFO_REQUIRES=$'qpdf == '"$v-$r"$' base\nhaiku\nlib:libstdc++'
	hpkg qpdf_tools $v-$r "$tools"
}

port_ghostscript_gpl() {
	local v=10.08.0 r=2 d=$PORTS/app-text/ghostscript_gpl
	fetch https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/gs${v//./}/ghostscript-$v.tar.xz \
		c20492bc8ebb96c87fa2e52a0926e1cda8cde95d66145e018ac713fed5da38cf ghostscript-$v.tar.xz
	unpack ghostscript_gpl ghostscript-$v.tar.xz ghostscript-$v "$d/patches/ghostscript_gpl-$v.patchset"
	local FONTPATH="" base sub
	for base in /boot/home/config/non-packaged/data/fonts /boot/home/config/data/fonts \
			/boot/system/non-packaged/data/fonts /boot/system/data/fonts; do
		for sub in otfonts psfonts ttfonts X11; do FONTPATH="$FONTPATH${FONTPATH:+:}$base/$sub"; done
	done
	rm -rf freetype jbig2dec jpeg lcms2mt libpng openjpeg tiff zlib leptonica tesseract
	autoconf
	# configure looks for some headers without asking pkg-config where they are
	CPPFLAGS="$(pkg-config --cflags freetype2 libtiff-4 libopenjp2 lcms2)" CCAUX=gcc runConfigure ghostscript_gpl --enable-cups --without-pdftoraster \
		--without-tesseract --with-fontpath="$FONTPATH"
	make $JOBS
	make so $JOBS
	local s; s=$(stage ghostscript_gpl)
	make install install-so DESTDIR="$s"
	local root=$s$P
	sysroot_add "$s"
	devel_libs "$root" libgs
	local devel=$WORK/stage/ghostscript_gpl_devel
	rm -rf "$devel"
	move "$root" "$devel" develop documentation/packages/ghostscript_gpl
	for x in "$root" "$devel"; do install -Dm644 "$d/licenses/AGPL-3.0" "$x/data/licenses/AGPL-3.0"; done

	INFO_COPYRIGHT="2001-2026 Artifex Software, Inc."
	INFO_LICENSE="AGPL-3.0"
	INFO_URL=https://www.ghostscript.com/
	INFO_SUMMARY="Interpreter for the PostScript language and PDF"
	INFO_DESCRIPTION="Ghostscript is an interpreter for PostScript and PDF. This build also has the CUPS raster output devices (cups, pwgraster, appleraster, urf) that the CUPS filters use."
	local cmds="dvipdf eps2eps gs gsc gsbj gsdj gsdj500 gslj gslp gsnd gsx lprsetup.sh pdf2dsc
		pdf2ps pf2afm pfbtopfa pphs printafm ps2ascii ps2epsi ps2pdf ps2pdf12 ps2pdf13 ps2pdf14
		ps2pdfwr ps2ps ps2ps2 unix_lpr.sh"
	INFO_PROVIDES=$(for c in $cmds; do echo "cmd:$c"; done; echo "lib:libgs = ${v%.*} compat >= ${v%%.*}")
	INFO_REQUIRES=$'haiku\npoppler_data\nlib:libcups\nlib:libfontconfig\nlib:libfreetype\nlib:libiconv\nlib:libidn\nlib:libjbig2dec\nlib:libjpeg\nlib:liblcms2\nlib:libopenjp2\nlib:libpaper\nlib:libpng16\nlib:libtiff\nlib:libz'
	hpkg ghostscript_gpl $v-$r "$root"
	INFO_SUMMARY="Interpreter for the PostScript language and PDF (development files)"
	INFO_PROVIDES="devel:libgs = ${v%.*} compat >= ${v%%.*}"
	INFO_REQUIRES="ghostscript_gpl == $v-$r base"
	hpkg ghostscript_gpl_devel $v-$r "$devel"
}

# libcupsfilters, libppd and cups_filters share the OpenPrinting layout
openprinting_lib() {
	local root=$1 lib=$2
	rm -f "$root/lib/$lib.la"
	devel_libs "$root" "$lib"
	mkdir -p "$root/data/licenses"
	cp "$PORTS/net-print/cups/licenses/CUPS Exceptions to the Apache 2.0 License" "$root/data/licenses/"
}

port_libcupsfilters() {
	local v=2.1.2 r=1 lv=2.0.0
	fetch https://github.com/OpenPrinting/libcupsfilters/releases/download/$v/libcupsfilters-$v.tar.xz \
		cd1f0003af7cc35beeb4e7b13cb4392b53b9885684bd8b60099036ef0587e54f libcupsfilters-$v.tar.xz
	unpack libcupsfilters libcupsfilters-$v.tar.xz libcupsfilters-$v
	LDFLAGS="$LDFLAGS -lnetwork" runConfigure libcupsfilters \
		--disable-static --disable-poppler --disable-mutool --disable-dbus --without-jpegxl \
		--enable-ghostscript --with-gs-path=$P/bin/gs --with-ippfind-path=$P/bin/ippfind \
		--with-test-font-path=$P/data/fonts/ttfonts/NotoSansMono-Regular.ttf
	# gen-lorem-text makes test data at build time: run a host build of it, not Haiku's
	make gen-lorem-text
	$CC_FOR_BUILD -o gen-lorem-text cupsfilters/gen-lorem-text.c
	make $JOBS
	local s; s=$(stage libcupsfilters)
	make install DESTDIR="$s" CUPS_DATADIR=$P/data/cups
	local root=$s$P
	sysroot_add "$s"
	openprinting_lib "$root" libcupsfilters
	local devel=$WORK/stage/libcupsfilters_devel
	rm -rf "$devel"
	move "$root" "$devel" develop
	mkdir -p "$devel/data" && cp -a "$root/data/licenses" "$devel/data/"

	INFO_COPYRIGHT=$'2007-2025 OpenPrinting\n1993-2007 Easy Software Products\n2007-2016 Apple Inc.'
	INFO_LICENSE=$'Apache v2\nCUPS Exceptions to the Apache 2.0 License'
	INFO_URL=https://github.com/OpenPrinting/libcupsfilters
	INFO_SUMMARY="Library for the CUPS filters"
	INFO_DESCRIPTION="libcupsfilters has the filter functions of the OpenPrinting CUPS filters, for driverless (IPP Everywhere) and other printers."
	INFO_PROVIDES="lib:libcupsfilters = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'haiku\ncmd:gs\ncmd:ippfind\nlib:libcups\nlib:libexif\nlib:libfontconfig\nlib:libfreetype\nlib:libjpeg\nlib:liblcms2\nlib:libpng16\nlib:libqpdf\nlib:libstdc++\nlib:libtiff'
	hpkg libcupsfilters $v-$r "$root"
	INFO_SUMMARY="Library for the CUPS filters (development files)"
	INFO_PROVIDES="devel:libcupsfilters = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'libcupsfilters == '"$v-$r"$' base\ndevel:libcups'
	hpkg libcupsfilters_devel $v-$r "$devel"
}

port_libppd() {
	local v=2.1.1 r=1 lv=2.0.0
	fetch https://github.com/OpenPrinting/libppd/releases/download/$v/libppd-$v.tar.xz \
		3fa341cc03964046d2bf6b161d80c1b4b2e20609f38d860bcaa11cb70c1285e4 libppd-$v.tar.xz
	unpack libppd libppd-$v.tar.xz libppd-$v
	LDFLAGS="$LDFLAGS -lnetwork" runConfigure libppd \
		--disable-static --disable-ppdc-utils --disable-testppdfile \
		--enable-ghostscript --with-gs-path=$P/bin/gs --with-ippfind-path=$P/bin/ippfind \
		--disable-pdftops --disable-pdftocairo --disable-acroread --disable-mutool
	make $JOBS
	local s; s=$(stage libppd)
	make install DESTDIR="$s"
	local root=$s$P
	sysroot_add "$s"
	openprinting_lib "$root" libppd
	local devel=$WORK/stage/libppd_devel
	rm -rf "$devel"
	move "$root" "$devel" develop
	mkdir -p "$devel/data" && cp -a "$root/data/licenses" "$devel/data/"

	INFO_COPYRIGHT=$'2007-2025 OpenPrinting\n1993-2007 Easy Software Products\n2007-2016 Apple Inc.'
	INFO_LICENSE=$'Apache v2\nCUPS Exceptions to the Apache 2.0 License'
	INFO_URL=https://github.com/OpenPrinting/libppd
	INFO_SUMMARY="Library for PPD files and PPD-based printer drivers"
	INFO_PROVIDES="lib:libppd = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'haiku\ncmd:gs\nlib:libcups\nlib:libcupsfilters\nlib:libstdc++\nlib:libz'
	hpkg libppd $v-$r "$root"
	INFO_SUMMARY="Library for PPD files (development files)"
	INFO_PROVIDES="devel:libppd = $lv compat >= ${lv%%.*}"
	INFO_REQUIRES=$'libppd == '"$v-$r"$' base\ndevel:libcupsfilters'
	hpkg libppd_devel $v-$r "$devel"
}

port_cups_filters() {
	local v=2.0.1 r=1 d=$PORTS/net-print/cups_filters
	fetch https://github.com/OpenPrinting/cups-filters/releases/download/$v/cups-filters-$v.tar.xz \
		39e71de3ce06762b342749f1dc7cba6817738f7bf4d322c1bb9ab10b8569ab80 cups-filters-$v.tar.xz
	unpack cups_filters cups-filters-$v.tar.xz cups-filters-$v "$d/patches/cups_filters-$v.patchset"
	LDFLAGS="$LDFLAGS -lnetwork" runConfigure cups_filters \
		--disable-poppler --disable-mutool --enable-ghostscript \
		--with-gs-path=$P/bin/gs --with-ippfind-path=$P/bin/ippfind \
		--enable-driverless --with-shell=/bin/sh
	make $JOBS
	local s; s=$(stage cups_filters)
	make install DESTDIR="$s" CUPS_SERVERBIN=$P/lib/cups CUPS_DATADIR=$P/data/cups \
		pkgppdcdir=$P/data/cups/ppdc ppddir=$P/data/cups/model/cupsfilters
	local root=$s$P
	mkdir -p "$root/data/licenses"
	cp "$PORTS/net-print/cups/licenses/CUPS Exceptions to the Apache 2.0 License" "$root/data/licenses/"

	INFO_COPYRIGHT=$'2007-2025 OpenPrinting\n1993-2007 Easy Software Products\n2007-2016 Apple Inc.'
	INFO_LICENSE=$'Apache v2\nCUPS Exceptions to the Apache 2.0 License'
	INFO_URL=https://github.com/OpenPrinting/cups-filters
	INFO_SUMMARY="OpenPrinting CUPS filters, backends and driverless printing"
	INFO_DESCRIPTION="The OpenPrinting CUPS filters: the filters CUPS uses to turn documents into what printers understand, foomatic-rip, driverless printing (IPP Everywhere, AirPrint) and the beh, parallel and serial backends."
	INFO_PROVIDES=$'cmd:driverless = '"$v"$'\ncmd:driverless_fax = '"$v"$'\ncmd:foomatic_rip = '"$v"
	INFO_REQUIRES=$'haiku\ncups\ncmd:gs\ncmd:ippfind\ncmd:sh\nlib:libcups\nlib:libcupsfilters\nlib:libppd'
	hpkg cups_filters $v-$r "$root"
}

port_gutenprint9() {
	local v=5.3.4 r=3 d=$PORTS/net-print/gutenprint
	fetch https://downloads.sourceforge.net/gimp-print/gutenprint-$v.tar.xz \
		db44a701d2b8e6a8931c83cec06c91226be266d23e5c189d20a39dd175f2023b gutenprint-$v.tar.xz
	unpack gutenprint9 gutenprint-$v.tar.xz gutenprint-$v "$d/patches/gutenprint9-$v.patchset"
	# --with-cups=PREFIX must exist on the build machine; without it, a cups-config on PATH
	# gives the same CUPS prefix ($P)
	runConfigure gutenprint9 \
		--disable-cups-ppds --enable-cups-1_2-enhancements \
		--disable-static-genppd --disable-dependency-tracking --disable-static \
		--disable-testpattern CFLAGS=-D_DIRENT_HAVE_D_RECLEN=1
	# the printer list is checked by running a Haiku program; it can't run on the build host
	sed -i 's|^\t$(AM_TESTS_ENVIRONMENT) ./check_duplicate_printers.test$|\t: not run when cross-building|' \
		src/xml/printers/Makefile
	grep -q 'not run when cross-building' src/xml/printers/Makefile
	# xmli18n-tmp.h (strings for translators, not compiled in) is made by running a Haiku
	# program too: use the copy the release tarball ships
	cp src/xml/xmli18n-tmp.h src/xml/xmli18n-shipped.h
	sed -i 's|^\t./extract-strings .* > $@.tmp$|\tcp xmli18n-shipped.h $@.tmp|' src/xml/Makefile
	grep -q 'cp xmli18n-shipped.h' src/xml/Makefile
	make $JOBS
	local s; s=$(stage gutenprint9)
	make install DESTDIR="$s" cups_conf_datadir=$P/data/cups \
		cups_conf_serverbin=$P/lib/cups cups_conf_serverroot=$P/settings/cups
	local root=$s$P
	mv "$root"/sbin/cups-genppd.* "$root/bin/"
	rm -rf "$root/sbin" "$root/documentation/man"
	find "$root/bin" -mindepth 1 ! -name 'cups-calibrate' ! -name 'cups-genppd.*' -delete
	mkdir -p "$root/data/cups/mime"
	mv "$root/settings/cups/command.types" "$root/data/cups/mime/gutenprint.types"
	rmdir "$root/settings/cups" "$root/settings"
	local cups=$WORK/stage/gutenprint9_cups devel=$WORK/stage/gutenprint9_devel
	rm -rf "$cups" "$devel"
	move "$root" "$cups" bin lib/cups data/cups
	rm -f "$root/lib/libgutenprint.la"
	devel_libs "$root" libgutenprint
	move "$root" "$devel" develop

	INFO_COPYRIGHT="1997-2026 Robert Krawitz and the Gutenprint developers"
	INFO_LICENSE="GNU GPL v2"
	INFO_URL=http://gimp-print.sourceforge.net/
	INFO_SUMMARY="High quality printer drivers"
	INFO_DESCRIPTION="Gutenprint is a suite of printer drivers for more than 3000 printers, among them Canon, Epson, HP, Lexmark and Sony inkjet, laser and dye sublimation printers."
	INFO_PROVIDES="lib:libgutenprint = 9.4.0 compat >= 9"
	INFO_REQUIRES=$'haiku\nlib:libintl'
	hpkg gutenprint9 $v-$r "$root"
	INFO_SUMMARY="High quality printer drivers (development files)"
	INFO_PROVIDES="devel:libgutenprint = 9.4.0 compat >= 9"
	INFO_REQUIRES="gutenprint9 == $v-$r base"
	hpkg gutenprint9_devel $v-$r "$devel"
	INFO_SUMMARY="CUPS printer driver for the Gutenprint printer drivers"
	INFO_DESCRIPTION="The Gutenprint driver for CUPS: it makes PPD files for the more than 3000 printers Gutenprint supports when a printer is added in CUPS (gutenprint.${v%.*} driver), with the rastertogutenprint, commandtoepson and commandtocanon filters and cups-calibrate."
	INFO_PROVIDES=$'cmd:cups_calibrate = '"$v"$'\ncmd:cups_genppd.'"${v%.*} = $v"
	INFO_REQUIRES=$'gutenprint9 == '"$v-$r"$' base\nhaiku\ncups\nlib:libcups\nlib:libiconv\nlib:libintl\nlib:libusb_1.0\nlib:libz'
	hpkg gutenprint9_cups $v-$r "$cups"
}

port_cups_transport() {
	local v=0.1 r=1
	fetch https://github.com/idumych/renku-cups-transport/archive/refs/tags/v$v.tar.gz \
		4de458dbd70f8a7766aea2ca419adb4e042b52e645d8e81f7f3e34f087d4ef17 renku-cups-transport-$v.tar.gz
	unpack cups_transport renku-cups-transport-$v.tar.gz renku-cups-transport-$v
	make $JOBS CXX="$CXX" CUPS_CFLAGS= CUPS_LIBS=-lcups LDFLAGS="$LDFLAGS"
	local s; s=$(stage cups_transport)
	make install DESTDIR="$s" ADDONSDIR=$P/add-ons
	local root=$s$P

	INFO_COPYRIGHT="2026 Ian Dumych"
	INFO_LICENSE="MIT"
	INFO_URL=https://github.com/idumych/renku-cups-transport
	INFO_SUMMARY="CUPS print transport: print from any app through CUPS"
	INFO_DESCRIPTION="A print transport add-on: in Printers, pick a driver (PS Compatible, PCL, ...), then Connected to: CUPS, then a queue. Hold Shift while printing to change the queue, document format or server."
	INFO_PROVIDES=""
	INFO_REQUIRES=$'haiku\nlib:libcups\nlib:libstdc++'
	hpkg cups_transport $v-$r "$root"
}
