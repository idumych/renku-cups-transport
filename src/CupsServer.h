/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */
#ifndef CUPS_SERVER_H
#define CUPS_SERVER_H


#include <Message.h>
#include <String.h>

#include <cups/cups.h>


// Keeps libcups loaded for the rest of the process. The print system
// unloads transport add-ons after use, but libcups keeps per-thread data
// whose destructor would then point into unloaded code.
void		PinLibCups();

// Connects to the CUPS server named by "server" (a host, "host:port" or the
// path of a domain socket), or to the local one when it's empty. On failure
// it returns NULL and sets "error" to a message for the user.
http_t*		ConnectToCups(const char* server, BString& error);

// The name to show for a server setting
BString		ServerDisplayName(const char* server);

// Adds the server's queues to "queues" as "name" and "label" strings, the
// default queue first. Returns the number of queues.
int32		ListCupsQueues(http_t* http, BMessage& queues);


#endif	// CUPS_SERVER_H
