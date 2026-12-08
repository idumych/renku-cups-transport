/*
 * Copyright 2026, Ian Dumych, idumych@gmail.com.
 * SPDX-License-Identifier: MIT
 */
#ifndef SETUP_WINDOW_H
#define SETUP_WINDOW_H


#include <Directory.h>
#include <OS.h>
#include <String.h>
#include <Window.h>


class BButton;
class BMenuField;
class BPopUpMenu;
class BTextView;
class BTextControl;


// Asks which CUPS queue a printer prints to, and how. The answer is stored
// as attributes of the printer folder.
class SetupWindow : public BWindow {
public:
								SetupWindow(BDirectory* printer,
									const char* reason);
	virtual						~SetupWindow();

	virtual	void				MessageReceived(BMessage* message);
	virtual	bool				QuitRequested();

			// Shows the window and waits until it's closed. Returns B_OK
			// when the settings were stored, B_CANCELED otherwise.
			status_t			Go();

private:
			void				_ListQueues();
			void				_Store();
			void				_UpdateOK();

			BDirectory*			fPrinter;
			BPopUpMenu*			fQueueMenu;
			BMenuField*			fQueueField;
			BPopUpMenu*			fFormatMenu;
			BTextControl*		fServer;
			BTextView*			fStatus;
			BButton*			fOK;
			BString				fCurrentQueue;
			sem_id				fDone;
			status_t*			fResultPointer;
};


#endif	// SETUP_WINDOW_H
