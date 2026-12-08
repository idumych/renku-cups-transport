/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */
#ifndef CUPS_TRANSPORT_H
#define CUPS_TRANSPORT_H


#include <DataIO.h>
#include <Directory.h>
#include <Entry.h>
#include <String.h>

#include <cups/cups.h>


// Sends what a printer driver writes to a CUPS queue as one job. The job is
// created on the first write and finished when the transport is deleted.
class CupsTransport : public BDataIO {
public:
								CupsTransport(BDirectory* printer);
	virtual						~CupsTransport();

			status_t			InitCheck() const { return fInitStatus; }

	virtual	ssize_t				Read(void* buffer, size_t size);
	virtual	ssize_t				Write(const void* buffer, size_t size);

private:
			bool				_Connect(BDirectory* printer);
			bool				_IsFormatSupported(cups_dest_t* dest);
			status_t			_StartJob();
			void				_ReadJob(BDirectory* printer);
			void				_ReadSettings(const BEntry* spoolFile);
			void				_ReadFormat(BDirectory* printer);
			void				_Fail(const char* what);

			status_t			fInitStatus;
			http_t*				fHttp;
			BString				fQueue;
			BString				fFormat;
			BString				fTitle;
			BString				fJobMedia;
			BString				fJobColorMode;
			BString				fMedia;
			BString				fColorMode;
			int					fJobID;
			bool				fDocumentStarted;
			bool				fFailed;
};


#endif	// CUPS_TRANSPORT_H
