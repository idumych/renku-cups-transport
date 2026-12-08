<!--
Copyright 2026, Ian Dumych, idumych@gmail.com.
SPDX-License-Identifier: MIT
-->

# CUPS print transport for Renku OS

A print transport add-on for [Renku OS](https://github.com/RenkuOS) (and
Haiku) that sends print jobs to [CUPS](https://openprinting.github.io/cups/).
With it every app that prints through the native print system can print to
any printer CUPS knows: driverless IPP Everywhere printers, network printers
and printers with CUPS drivers.

The print system splits a printer into a *driver*, which turns pages into
the printer's language (PostScript, PCL, Gutenprint), and a *transport*,
which delivers that output. This add-on is the transport: it hands the
driver's output to a CUPS queue as a print job.

## Requirements

- the `cups` package, with its scheduler (`cupsd`) running. The package
  starts it at boot (so restart once after installing it); to start it by
  hand: `launch_roster start x-vnd.cups-cupsd`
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

They are kept as attributes of the printer's folder in
`~/config/settings/printers`: `transport_address` (the queue),
`cups:format` and `cups:server`.

## Building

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
- The settings window only appears when it's needed. To change them later,
  remove the printer's `transport_address` attribute (for example with
  `rmattr transport_address ~/config/settings/printers/<name>`); the next
  print asks again.
- When the transport can't start a job (CUPS not running, for example), it
  explains why, and the job stays in Printers as failed, so it can be
  restarted. Systems whose print driver library predates RenkuOS/Source#1101
  add their own short "init_transport failed." alert after it.

## Licence

MIT, see [LICENSE](LICENSE). CUPS itself is under the Apache License 2.0;
this add-on only links to its library.
