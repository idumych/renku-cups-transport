/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */


#include "SetupWindow.h"

#include <Button.h>
#include <LayoutBuilder.h>
#include <MenuField.h>
#include <MenuItem.h>
#include <PopUpMenu.h>
#include <Screen.h>
#include <StringView.h>
#include <TextControl.h>
#include <TextView.h>

#include <math.h>

#include "CupsServer.h"
#include "PrinterAttributes.h"


enum {
	kMsgQueueSelected	= 'cqsl',
	kMsgFormatSelected	= 'cfsl',
	kMsgRefresh			= 'crfr',
	kMsgOK				= 'cok ',
	kMsgCancel			= 'ccnl'
};


static BString
read_attribute(BDirectory* directory, const char* name)
{
	BString value;
	if (directory->ReadAttrString(name, &value) != B_OK)
		value = "";
	return value;
}


SetupWindow::SetupWindow(BDirectory* printer, const char* reason)
	:
	BWindow(BRect(0, 0, 100, 100), "CUPS printer", B_TITLED_WINDOW_LOOK,
		B_MODAL_APP_WINDOW_FEEL, B_NOT_RESIZABLE | B_NOT_ZOOMABLE
			| B_NOT_MINIMIZABLE | B_ASYNCHRONOUS_CONTROLS
			| B_AUTO_UPDATE_SIZE_LIMITS | B_CLOSE_ON_ESCAPE),
	fPrinter(printer),
	fResultPointer(NULL)
{
	fCurrentQueue = read_attribute(printer, PRINTER_ATTR_TRANSPORT_ADDRESS);

	BTextView* intro = new BTextView("intro");
	intro->SetText(reason);
	intro->MakeEditable(false);
	intro->MakeSelectable(false);
	intro->SetViewUIColor(B_PANEL_BACKGROUND_COLOR);
	intro->SetExplicitMinSize(BSize(be_plain_font->StringWidth("m") * 32,
		B_SIZE_UNSET));

	fQueueMenu = new BPopUpMenu("<pick one>");
	fQueueField = new BMenuField("queue", "Queue:", fQueueMenu);

	fFormatMenu = new BPopUpMenu("format");
	struct {
		const char* label;
		const char* format;
	} formats[] = {
		{ "Automatic", SETTING_FORMAT_AUTOMATIC },
		{ "PostScript, converted by CUPS", SETTING_FORMAT_POSTSCRIPT },
		{ "Raw, in the printer's own language", SETTING_FORMAT_RAW }
	};
	BString format = read_attribute(printer, CUPS_ATTR_FORMAT);
	for (size_t i = 0; i < sizeof(formats) / sizeof(formats[0]); i++) {
		BMessage* message = new BMessage(kMsgFormatSelected);
		message->AddString("format", formats[i].format);
		BMenuItem* item = new BMenuItem(formats[i].label, message);
		fFormatMenu->AddItem(item);
		if (format == formats[i].format || (i == 0 && format.IsEmpty()))
			item->SetMarked(true);
	}
	if (fFormatMenu->FindMarked() == NULL)
		fFormatMenu->ItemAt(0)->SetMarked(true);
	BMenuField* formatField = new BMenuField("format", "Document format:",
		fFormatMenu);

	fServer = new BTextControl("server", "Server:",
		read_attribute(printer, CUPS_ATTR_SERVER), new BMessage(kMsgRefresh));
	BButton* refresh = new BButton("refresh", "Refresh",
		new BMessage(kMsgRefresh));

	BStringView* serverHint = new BStringView("hint",
		"Leave it empty for this computer's CUPS server.");
	BFont small(be_plain_font);
	small.SetSize(be_plain_font->Size() * 0.9);
	serverHint->SetFont(&small);

	fStatus = new BTextView("status");
	fStatus->MakeEditable(false);
	fStatus->MakeSelectable(true);
	fStatus->SetViewUIColor(B_PANEL_BACKGROUND_COLOR);
	font_height fontHeight;
	be_plain_font->GetHeight(&fontHeight);
	fStatus->SetExplicitMinSize(BSize(B_SIZE_UNSET, 5 * ceilf(
		fontHeight.ascent + fontHeight.descent + fontHeight.leading)));

	BButton* cancel = new BButton("cancel", "Cancel",
		new BMessage(kMsgCancel));
	fOK = new BButton("ok", "OK", new BMessage(kMsgOK));

	BLayoutBuilder::Group<>(this, B_VERTICAL)
		.SetInsets(B_USE_WINDOW_SPACING)
		.Add(intro)
		.AddGrid()
			.AddMenuField(fQueueField, 0, 0)
			.AddMenuField(formatField, 0, 1)
			.AddTextControl(fServer, 0, 2)
			.Add(refresh, 2, 2)
			.Add(serverHint, 1, 3, 2)
		.End()
		.Add(fStatus)
		.AddGroup(B_HORIZONTAL)
			.AddGlue()
			.Add(cancel)
			.Add(fOK)
		.End();

	// Keep the window's width when the queue list changes
	fQueueField->CreateMenuBarLayoutItem()->SetExplicitMinSize(
		BSize(be_plain_font->StringWidth("m") * 20, B_SIZE_UNSET));

	fOK->MakeDefault(true);
	_ListQueues();
	CenterOnScreen();
}


SetupWindow::~SetupWindow()
{
}


status_t
SetupWindow::Go()
{
	// The window deletes itself when it quits, so the answer is passed out
	// through a variable of the caller's. Waiting for the window's thread to
	// end, not just for the window to quit, makes sure none of this add-on's
	// code still runs when the print system unloads it.
	status_t answer = B_CANCELED;
	fResultPointer = &answer;

	Show();
	thread_id thread = Thread();
	status_t exitValue;
	while (wait_for_thread(thread, &exitValue) == B_INTERRUPTED)
		;
	return answer;
}


void
SetupWindow::MessageReceived(BMessage* message)
{
	switch (message->what) {
		case kMsgQueueSelected:
		{
			const char* name;
			if (message->FindString("name", &name) == B_OK)
				fCurrentQueue = name;
			_UpdateOK();
			break;
		}

		case kMsgFormatSelected:
			break;

		case kMsgRefresh:
			_ListQueues();
			break;

		case kMsgOK:
			if (fQueueMenu->FindMarked() == NULL)
				break;
			_Store();
			if (fResultPointer != NULL)
				*fResultPointer = B_OK;
			Quit();
			break;

		case kMsgCancel:
			Quit();
			break;

		default:
			BWindow::MessageReceived(message);
	}
}


bool
SetupWindow::QuitRequested()
{
	return true;
}


void
SetupWindow::_ListQueues()
{
	while (BMenuItem* item = fQueueMenu->RemoveItem((int32)0))
		delete item;

	BString error;
	http_t* http = ConnectToCups(fServer->Text(), error);
	if (http == NULL) {
		error.ReplaceAll("\n\n", " ");
		error.ReplaceAll("\n", " ");
		fStatus->SetText(error);
		_UpdateOK();
		return;
	}

	BMessage queues;
	int32 count = ListCupsQueues(http, queues);
	httpClose(http);

	BString wanted = fCurrentQueue;
	fCurrentQueue = "";
	const char* name;
	const char* label;
	for (int32 i = 0; queues.FindString("name", i, &name) == B_OK
		&& queues.FindString("label", i, &label) == B_OK; i++) {
		BMessage* message = new BMessage(kMsgQueueSelected);
		message->AddString("name", name);
		BMenuItem* item = new BMenuItem(label, message);
		fQueueMenu->AddItem(item);
		if (wanted == name || (wanted.IsEmpty() && i == 0)) {
			item->SetMarked(true);
			fCurrentQueue = name;
		}
	}

	BString status;
	if (count == 0) {
		status.SetToFormat("The CUPS server on %s has no printer queues. "
			"Add one with its web interface (http://localhost:631) or "
			"lpadmin.", ServerDisplayName(fServer->Text()).String());
	} else if (fCurrentQueue.IsEmpty()) {
		status.SetToFormat("The queue \"%s\" isn't on the CUPS server on %s "
			"any more. Choose another.", wanted.String(),
			ServerDisplayName(fServer->Text()).String());
	}
	fStatus->SetText(status);
	_UpdateOK();
}


void
SetupWindow::_Store()
{
	fPrinter->WriteAttrString(PRINTER_ATTR_TRANSPORT_ADDRESS, &fCurrentQueue);

	BString server(fServer->Text());
	server.Trim();
	fPrinter->WriteAttrString(CUPS_ATTR_SERVER, &server);

	BString format(SETTING_FORMAT_AUTOMATIC);
	BMenuItem* item = fFormatMenu->FindMarked();
	if (item != NULL && item->Message() != NULL)
		item->Message()->FindString("format", &format);
	fPrinter->WriteAttrString(CUPS_ATTR_FORMAT, &format);
}


void
SetupWindow::_UpdateOK()
{
	fOK->SetEnabled(fQueueMenu->FindMarked() != NULL);
	fQueueField->SetEnabled(fQueueMenu->CountItems() > 0);
	if (fQueueMenu->FindMarked() == NULL)
		fQueueField->MenuItem()->SetLabel("<pick one>");
}
