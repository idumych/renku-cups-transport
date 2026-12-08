/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */


// The entry points the print system looks up in a transport add-on: the
// print_server lists ports with list_transport_ports() for the "Add printer"
// window, and printer drivers get their output stream from init_transport()
// and close it with exit_transport().


#include <DataIO.h>
#include <Directory.h>
#include <File.h>
#include <Message.h>

#include <new>

#include "CupsServer.h"
#include "CupsTransport.h"
#include "PrinterAttributes.h"


static BDataIO* sTransport = NULL;


extern "C" _EXPORT void
exit_transport()
{
	delete sTransport;
	sTransport = NULL;
}


extern "C" _EXPORT BDataIO*
init_transport(BMessage* message)
{
	if (message == NULL || sTransport != NULL)
		return NULL;

	const char* printerPath = message->FindString(TRANSPORT_PRINTER_FILE);
	if (printerPath == NULL || printerPath[0] == '\0')
		return NULL;

	BDirectory printer(printerPath);
	if (printer.InitCheck() != B_OK)
		return NULL;

	CupsTransport* transport = new(std::nothrow) CupsTransport(&printer);
	if (transport == NULL)
		return NULL;

	status_t status = transport->InitCheck();
	if (status == B_OK) {
		sTransport = transport;
		message->what = 'okok';
		return sTransport;
	}

	delete transport;
	if (status == B_CANCELED) {
		// The user closed the setup window: an uninitialized BFile makes the
		// driver drop the job quietly, as when a "Print to file" save panel
		// is cancelled.
		sTransport = new(std::nothrow) BFile();
		return sTransport;
	}

	// The reason has been shown already: 'canc' tells libprint not to add
	// its generic "init_transport failed." alert (RenkuOS/Source#1101;
	// older libprint ignores it and shows that alert as before)
	message->what = 'canc';
	return NULL;
}


// Lists the queues of the local CUPS server, so that the "Add printer"
// window offers them under "CUPS". With no server or no queues it fails,
// and the window offers plain "CUPS": the queue is then asked for on the
// first print.
extern "C" _EXPORT status_t
list_transport_ports(BMessage* message)
{
	BString error;
	http_t* http = ConnectToCups(NULL, error);
	if (http == NULL)
		return B_ERROR;

	BMessage queues;
	int32 count = ListCupsQueues(http, queues);
	httpClose(http);
	if (count == 0)
		return B_ERROR;

	const char* name;
	const char* label;
	for (int32 i = 0; queues.FindString("name", i, &name) == B_OK
		&& queues.FindString("label", i, &label) == B_OK; i++) {
		message->AddString("port_id", name);
		message->AddString("port_name", label);
	}
	return B_OK;
}
