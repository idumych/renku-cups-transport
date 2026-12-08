/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */


#include "CupsTransport.h"

#include <Alert.h>
#include <Entry.h>
#include <Node.h>
#include <Path.h>

#include <stdio.h>
#include <string.h>

#include "CupsServer.h"
#include "PrinterAttributes.h"
#include "SetupWindow.h"


static void
show_error(const char* text)
{
	BAlert* alert = new BAlert("CUPS", text, "OK", NULL, NULL,
		B_WIDTH_AS_USUAL, B_STOP_ALERT);
	alert->SetFlags(alert->Flags() | B_CLOSE_ON_ESCAPE);
	alert->Go();
}


static BString
read_attribute(BNode* node, const char* name)
{
	BString value;
	if (node->ReadAttrString(name, &value) != B_OK)
		value = "";
	return value;
}


CupsTransport::CupsTransport(BDirectory* printer)
	:
	fInitStatus(B_NO_INIT),
	fHttp(NULL),
	fJobID(0),
	fDocumentStarted(false),
	fFailed(false)
{
	if (!_Connect(printer))
		return;

	_ReadJobTitle(printer);
	fInitStatus = B_OK;
}


CupsTransport::~CupsTransport()
{
	if (fHttp == NULL)
		return;

	if (fDocumentStarted && !fFailed) {
		if (cupsFinishDocument(fHttp, fQueue) != IPP_STATUS_OK) {
			fFailed = true;
			BString text;
			text.SetToFormat("CUPS didn't accept the job for the queue "
				"\"%s\": %s", fQueue.String(), cupsLastErrorString());
			show_error(text);
		}
	}

	if (fFailed && fJobID > 0)
		cupsCancelJob2(fHttp, fQueue, fJobID, 0);

	httpClose(fHttp);
}


ssize_t
CupsTransport::Read(void* buffer, size_t size)
{
	return 0;
}


ssize_t
CupsTransport::Write(const void* buffer, size_t size)
{
	if (fFailed || fHttp == NULL)
		return B_ERROR;

	if (!fDocumentStarted && _StartJob() != B_OK)
		return B_ERROR;

	if (cupsWriteRequestData(fHttp, (const char*)buffer, size)
			!= HTTP_STATUS_CONTINUE) {
		_Fail("sending the document failed");
		return B_ERROR;
	}

	return size;
}


bool
CupsTransport::_Connect(BDirectory* printer)
{
	BString printerName;
	BEntry entry;
	BPath path;
	if (printer->GetEntry(&entry) == B_OK && entry.GetPath(&path) == B_OK)
		printerName = path.Leaf();

	// When no queue is set, the queue is gone, or it can't take the
	// document format, ask for other settings and try again with them.
	for (int round = 0; round < 3; round++) {
		BString server = read_attribute(printer, CUPS_ATTR_SERVER);
		fQueue = read_attribute(printer, PRINTER_ATTR_TRANSPORT_ADDRESS);
		_ReadFormat(printer);

		BString error;
		fHttp = ConnectToCups(server, error);
		if (fHttp == NULL) {
			show_error(error);
			fInitStatus = B_ERROR;
			return false;
		}

		BString reason;
		if (fQueue.IsEmpty()) {
			reason.SetToFormat("Choose the CUPS queue that \"%s\" prints to.",
				printerName.String());
		} else {
			cups_dest_t* dest = cupsGetNamedDest(fHttp, fQueue, NULL);
			if (dest == NULL) {
				reason.SetToFormat("The CUPS queue \"%s\" that \"%s\" prints "
					"to isn't on the server any more. Choose another queue.",
					fQueue.String(), printerName.String());
			} else {
				bool supported = _IsFormatSupported(dest);
				cupsFreeDests(1, dest);
				if (supported)
					return true;

				BString text;
				text.SetToFormat("The CUPS queue \"%s\" can't take PostScript. "
					"CUPS converts PostScript only for PostScript printers, "
					"or when Ghostscript and cups-filters are installed.\n\n"
					"Choose a PostScript queue, or a printer type for this "
					"printer's own language with \"Raw\" as the document "
					"format.", fQueue.String());
				BAlert* alert = new BAlert("CUPS", text, "Cancel",
					"Settings" B_UTF8_ELLIPSIS, NULL, B_WIDTH_AS_USUAL,
					B_STOP_ALERT);
				alert->SetShortcut(0, B_ESCAPE);
				if (alert->Go() != 1) {
					httpClose(fHttp);
					fHttp = NULL;
					fInitStatus = B_CANCELED;
					return false;
				}
				reason.SetToFormat("Choose how \"%s\" prints through CUPS.",
					printerName.String());
			}
		}

		httpClose(fHttp);
		fHttp = NULL;

		if (round == 2)
			break;

		SetupWindow* window = new SetupWindow(printer, reason);
		if (window->Go() != B_OK) {
			fInitStatus = B_CANCELED;
			return false;
		}
	}

	fInitStatus = B_ERROR;
	return false;
}


bool
CupsTransport::_IsFormatSupported(cups_dest_t* dest)
{
	// Raw jobs go to the printer unchanged; CUPS only refuses them when
	// the queue is shared without raw printing, which it reports later.
	if (fFormat != CUPS_FORMAT_POSTSCRIPT)
		return true;

	cups_dinfo_t* info = cupsCopyDestInfo(fHttp, dest);
	if (info == NULL)
		return true;
			// let the job itself report what's wrong

	bool supported = cupsCheckDestSupported(fHttp, dest, info,
		"document-format", CUPS_FORMAT_POSTSCRIPT) != 0;
	cupsFreeDestInfo(info);
	return supported;
}


status_t
CupsTransport::_StartJob()
{
	fJobID = cupsCreateJob(fHttp, fQueue, fTitle, 0, NULL);
		// No options: the printer driver has already made the copies, so
		// asking CUPS for them would print them twice.
	if (fJobID <= 0) {
		fJobID = 0;
		_Fail("it couldn't create the job");
		return B_ERROR;
	}

	if (cupsStartDocument(fHttp, fQueue, fJobID, fTitle, fFormat, 1)
			!= HTTP_STATUS_CONTINUE) {
		_Fail("it didn't accept the document");
		return B_ERROR;
	}

	fDocumentStarted = true;
	return B_OK;
}


void
CupsTransport::_ReadFormat(BDirectory* printer)
{
	BString format = read_attribute(printer, CUPS_ATTR_FORMAT);
	if (format != SETTING_FORMAT_POSTSCRIPT && format != SETTING_FORMAT_RAW) {
		// Automatic: only the PostScript driver makes something CUPS can
		// convert. The others (PCL, Gutenprint, …) speak the printer's own
		// language, which CUPS must pass on unchanged.
		BString driver = read_attribute(printer, PRINTER_ATTR_DRIVER_NAME);
		format = driver == POSTSCRIPT_DRIVER_NAME
			? SETTING_FORMAT_POSTSCRIPT : SETTING_FORMAT_RAW;
	}

	fFormat = format == SETTING_FORMAT_POSTSCRIPT
		? CUPS_FORMAT_POSTSCRIPT : CUPS_FORMAT_RAW;
		// application/postscript, application/vnd.cups-raw
}


void
CupsTransport::_ReadJobTitle(BDirectory* printer)
{
	// The job being printed is the spool file in the printer folder that the
	// print server marked as processing; it's named after the document.
	fTitle = "Untitled";

	time_t newest = 0;
	BEntry entry;
	printer->Rewind();
	while (printer->GetNextEntry(&entry) == B_OK) {
		BNode node(&entry);
		if (node.InitCheck() != B_OK || !entry.IsFile())
			continue;

		if (read_attribute(&node, SPOOL_ATTR_STATUS)
				!= SPOOL_STATUS_PROCESSING)
			continue;

		time_t created = 0;
		node.GetCreationTime(&created);
		BString title = read_attribute(&node, SPOOL_ATTR_DESCRIPTION);
		if (!title.IsEmpty() && created >= newest) {
			newest = created;
			fTitle = title;
		}
	}
}


void
CupsTransport::_Fail(const char* what)
{
	if (fFailed)
		return;
	fFailed = true;

	BString text;
	text.SetToFormat("Couldn't print to the CUPS queue \"%s\": %s.\n\n%s",
		fQueue.String(), what, cupsLastErrorString());
	show_error(text);
}
