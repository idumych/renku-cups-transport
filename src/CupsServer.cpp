/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */


#include "CupsServer.h"

#include <dlfcn.h>
#include <errno.h>
#include <string.h>


static const int kConnectTimeout = 5000;
	// milliseconds


void
PinLibCups()
{
	static bool sPinned = false;
	if (sPinned)
		return;

	// Loading it once more, and never unloading it, keeps it in memory
	// after this add-on is unloaded.
	if (dlopen("libcups.so.2", RTLD_LAZY) != NULL)
		sPinned = true;
}


BString
ServerDisplayName(const char* server)
{
	if (server == NULL || server[0] == '\0')
		return BString("this computer");
	return BString(server);
}


http_t*
ConnectToCups(const char* server, BString& error)
{
	PinLibCups();

	// NULL makes libcups use its default: the local scheduler's domain
	// socket when it exists, otherwise localhost:631.
	cupsSetServer(server != NULL && server[0] != '\0' ? server : NULL);

	http_t* http = httpConnect2(cupsServer(), ippPort(), NULL, AF_UNSPEC,
		cupsEncryption(), 1, kConnectTimeout, NULL);
	if (http != NULL)
		return http;

	int savedError = errno;
	error.SetToFormat("Can't reach the CUPS print server on %s (%s).\n\n",
		ServerDisplayName(server).String(),
		savedError != 0 ? strerror(savedError) : cupsLastErrorString());
	if (server == NULL || server[0] == '\0') {
		error << "Its scheduler, cupsd, may not be running. Start it in "
			"Terminal with:\n\nlaunch_roster start x-vnd.cups-cupsd";
	} else
		error << "Check that the server name is right and that it shares "
			"its printers.";
	return NULL;
}


int32
ListCupsQueues(http_t* http, BMessage& queues)
{
	cups_dest_t* dests = NULL;
	int count = cupsGetDests2(http, &dests);

	int32 added = 0;
	for (int pass = 0; pass < 2; pass++) {
		// The default queue goes first
		for (int i = 0; i < count; i++) {
			cups_dest_t& dest = dests[i];
			if (dest.instance != NULL || (pass == 0) != (dest.is_default != 0))
				continue;

			BString label(dest.name);
			const char* info = cupsGetOption("printer-info", dest.num_options,
				dest.options);
			if (info != NULL && info[0] != '\0' && strcmp(info, dest.name) != 0)
				label.SetToFormat("%s (%s)", info, dest.name);

			queues.AddString("name", dest.name);
			queues.AddString("label", label);
			added++;
		}
	}

	cupsFreeDests(count, dests);
	return added;
}
