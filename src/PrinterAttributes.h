/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */
#ifndef PRINTER_ATTRIBUTES_H
#define PRINTER_ATTRIBUTES_H


// The print system's attribute names and values this transport reads. They
// are defined in the private header headers/private/print/pr_server.h of the
// Renku (Haiku) tree, which haiku_devel doesn't ship, so the few names used
// here are repeated. They are part of the on-disk format of printer folders
// and spool files, so they don't change.
#define PRINTER_ATTR_DRIVER_NAME		"Driver Name"
#define PRINTER_ATTR_TRANSPORT_ADDRESS	"transport_address"
#define SPOOL_ATTR_DESCRIPTION			"_spool/Description"
#define SPOOL_ATTR_STATUS				"_spool/Status"
#define SPOOL_STATUS_PROCESSING			"Processing"

// The PostScript driver's add-on name, which is its printers' driver name
#define POSTSCRIPT_DRIVER_NAME			"PS Compatible"

// The key the print system passes the printer folder's path in
#define TRANSPORT_PRINTER_FILE			"printer_file"

// This transport's own settings, kept as attributes of the printer folder
#define CUPS_ATTR_SERVER				"cups:server"
#define CUPS_ATTR_FORMAT				"cups:format"

#define SETTING_FORMAT_AUTOMATIC		"automatic"
#define SETTING_FORMAT_POSTSCRIPT		"postscript"
#define SETTING_FORMAT_RAW				"raw"


#endif	// PRINTER_ATTRIBUTES_H
