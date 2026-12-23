<!--
Copyright 2026, Ian Dumych, idumych@gmail.com.
SPDX-License-Identifier: MIT
-->

# PowerPrint

**Print from any app on [Renku OS](https://github.com/RenkuOS) through
[CUPS](https://openprinting.github.io/cups/).**

PowerPrint is a print transport add-on that sends print jobs to CUPS, plus a
ready-built CUPS stack for Renku OS x86_64. With it every app that prints
through the native print system can print to any printer CUPS knows:
driverless IPP Everywhere printers, network printers and the 3000+ printers
Gutenprint drives.

The print system splits a printer into a *driver*, which turns pages into
the printer's language (PostScript, PCL, Gutenprint), and a *transport*,
which delivers that output. This add-on is the transport: it hands the
driver's output to a CUPS queue as a print job.

> **[Download PowerPrint 0.1](https://github.com/idumych/renku-cups-transport/releases/tag/v0.1-renku-x86_64)**
> for Renku OS x86_64: download the ten `.hpkg` files into one folder and run
> `pkgman install ./*.hpkg` there. The post-install script starts `cupsd`, so
> there's no reboot. Its other dependencies come from HaikuPorts (see
> [Status](#status)). Then add a queue in CUPS and a printer in **Printers**
> (below).

## Screenshots

Taken on Renku OS x86_64 (hrev60072_3596) in a VM.

| | |
|---|---|
| ![Printers with a CUPS printer](docs/screenshots/printers.png) | ![Adding a printer connected to CUPS](docs/screenshots/add-printer.png) |
| **A printer connected to the CUPS queue "RenkuIPP"** | **Connected to: CUPS lists the CUPS queues** |

## What the release contains

The transport needs CUPS, which no Renku x86_64 repository has yet, so the
release ships the whole stack from the RenkuOSPorts recipes
([RenkuOS/RenkuOSPorts#52](https://github.com/RenkuOS/RenkuOSPorts/pull/52)):

| Package | What it is |
|---|---|
| `cups_transport` 0.1 | this add-on: **Connected to: CUPS** in Printers |
| `cups`, `cups_libs` 2.4.21 | the CUPS scheduler, its web interface (<http://localhost:631>), the lp tools and libcups |
| `cups_filters` 2.0.1, `libcupsfilters` 2.1.2, `libppd` 2.1.1 | OpenPrinting's filters and driverless (IPP Everywhere) printing |
| `qpdf` 12.4.3 | the PDF library libcupsfilters uses |
| `ghostscript_gpl` 10.08.0-2 | Ghostscript with the CUPS raster devices (replaces HaikuPorts' 10.08.0-1) |
| `gutenprint9`, `gutenprint9_cups` 5.3.4-3 | Gutenprint with its CUPS driver (replaces the system's 5.3.4-2) |

## Status

Tested on Renku OS x86_64 nightly hrev60072_3596 (QEMU/KVM, 20 GB disk), with
the exact files of the release:

| Part | State |
|---|---|
| Installing | `pkgman install ./*.hpkg` installs all ten and upgrades the system's gutenprint9; the post-install script starts `cupsd` |
| CUPS | `lpstat -r`: running; `lpinfo -m` lists 3608 drivers, among them IPP Everywhere and the Gutenprint ones |
| IPP Everywhere | a PDF, a PostScript and a text file printed to `ippeveprinter` through a `-m everywhere` queue; all three arrived as PDFs with the right page |
| Gutenprint | a PDF printed to an HP LaserJet 4 queue (`gutenprint.5.3://pcl-4/expert`) arrived as PCL 5 at 300 dpi |
| The transport | Printers lists the CUPS queues under **Connected to: CUPS**; StyledEdit printed through a PS Compatible printer on it, and the job arrived as a one-page A4 PDF |

**Known limits**

- **Dependencies come from HaikuPorts:** mdnsresponder, libusb, libexif,
  poppler_data, jbig2dec, libpaper2 and libidn. On the tested nightly,
  `pkgman refresh` of HaikuPorts failed ("Operation would block"), so pkgman
  couldn't find them. Downloading those packages from HaikuPorts and
  installing them together with these ten worked.
- **Finding printers on the network** (driverless, `ippfind`) needs `mdnsd`
  running. HaikuPorts' mdnsresponder doesn't start it at boot (RenkuOSPorts#53
  does): run `/boot/system/bin/mdnsd &`. Printers given by address work
  without it.
- **Not tested:** a real printer, the transport's Shift settings window, and
  any architecture but x86_64.

## Platforms

| Platform | State |
|---|---|
| Renku OS x86_64 | this release |
| Renku OS arm64 | not yet: the arm64 ports repository has no CUPS |
| VitruvianOS, Linux (Hokku) | not applicable: they print through their own CUPS, without Haiku's print system |

## Requirements

- the `cups` package, with its scheduler (`cupsd`) running. The package
  starts it when it's installed and at every boot; to start it by hand:
  `launch_roster start x-vnd.cups-cupsd`
- at least one CUPS queue, made with CUPS's web interface
  (<http://localhost:631>) or `lpadmin`, for example for a driverless
  printer:
  `lpadmin -p MyPrinter -E -v ipp://printer.local/ipp/print -m everywhere`

## Setting up a printer

1. Open **Printers** and click **Add…**.
2. Pick a **Printer type** (the driver):
   - **PS Compatible** (the PostScript driver) for PostScript printers.
     The job goes to CUPS as `application/postscript`, and CUPS converts
     it for the printer.
     CUPS on its own converts PostScript only for PostScript queues; for
     other printers (IPP Everywhere ones too) it needs Ghostscript and
     cups-filters.
   - **PCL5**, **PCL6**, **Gutenprint** and the others for printers that
     speak that language. The job goes to CUPS as raw data
     (`application/vnd.cups-raw`), which CUPS passes on unchanged.
3. Under **Connected to**, open **CUPS** and pick the queue. When CUPS isn't
   running or has no queues, **CUPS** has no submenu: pick it anyway, and
   the queue is asked for when you first print.

Copies are made by the driver, so CUPS is asked for one copy only. The job
is named after the document. A PostScript job also asks CUPS for the paper
size and the color setting chosen in the driver's page and job setup, when
the queue has them; otherwise CUPS would put the pages on the queue's
default paper (often Letter) and cut off what doesn't fit.

### Settings

The first print asks for the settings when the printer has no queue yet, or
when its queue has gone, or when the queue can't take PostScript:

- **Queue**: the CUPS queue.
- **Document format**: *Automatic* (PostScript for the PostScript driver,
  raw for every other driver), *PostScript, converted by CUPS*, or *Raw,
  in the printer's own language*.
- **Server**: empty for the CUPS server on this computer (its domain socket
  or localhost:631), or another server as `host`, `host:port` or a socket
  path.

To change them later, hold **Shift** while the job starts printing (from
clicking **Print** until the settings window appears). **Cancel** there
drops that job; **OK** prints it with the new settings.

They are kept as attributes of the printer's folder in
`~/config/settings/printers`: `transport_address` (the queue),
`cups:format` and `cups:server`.

## Building

### The release packages

`packaging/x86_64/` cross-builds the whole stack for Renku OS x86_64 on
Linux from the RenkuOSPorts recipes (gcc 13.3, so the packages work with the
system's gcc_syslibs):

    WORK=~/.cache/powerprint-x86_64 TOOLS=<RenkuOS/Source generated.x86_64> \
        CROSS=<cross-tools-x86_64/bin> bash packaging/x86_64/sysroot.sh
    WORK=~/.cache/powerprint-x86_64 CROSS=<cross-tools-x86_64/bin> \
        PORTS=<RenkuOSPorts checkout> bash packaging/x86_64/build.sh

`TOOLS` is a RenkuOS/Source build directory with the `package` and
`package_repo` host tools built; the packages land in `$WORK/out`.

### The add-on on Renku OS


Needs gcc, the system headers (`haiku_devel`) and `cups_devel`:

    make
    make install    # into ~/config/non-packaged/add-ons/Print/transport

The print server looks for transports when it starts, so quit it
(`hey print_server quit`) after installing; Printers starts it again.

The few print-system names the add-on uses (printer folder and spool file
attributes) come from private Renku headers that `haiku_devel` doesn't
ship, so `src/PrinterAttributes.h` repeats them.

## Limitations

- Paper size, duplex and the other page options come from the printer
  driver's own settings; the CUPS queue's options (its PPD or IPP
  attributes) aren't offered yet.
- When the transport can't start a job (CUPS not running, for example), it
  explains why, and the job stays in Printers as failed, so it can be
  restarted. Systems whose print driver library predates RenkuOS/Source#1101
  add their own short "init_transport failed." alert after it.

## Licence

The add-on is MIT, see [LICENSE](LICENSE); copyright 2026 Ian Dumych. CUPS
itself is under the Apache License 2.0; this add-on only links to its
library. The other packages in the release keep their own licences: CUPS,
cups-filters, libcupsfilters and libppd Apache 2.0 (with the CUPS
exceptions), qpdf Apache 2.0 or Artistic 2.0, Ghostscript AGPL 3.0 and
Gutenprint GPL 2. Their sources are the release tarballs named in the
RenkuOSPorts recipes, with the recipes' patches.
