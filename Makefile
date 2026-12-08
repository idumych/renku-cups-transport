# Copyright 2026, Ian Dumych, idumych@gmail.com.
# SPDX-License-Identifier: MIT
#
# Builds the "CUPS" print transport add-on.
#
#   make                       build objects/CUPS
#   make install               install into the user's non-packaged add-ons
#   make install DESTDIR=… ADDONSDIR=…   (used by the package recipe)
#
# Needs a C++ compiler, the system headers (haiku_devel) and libcups with its
# headers (cups_devel). CUPS_CFLAGS/CUPS_LIBS point at another libcups.

NAME := CUPS

CXX ?= g++
CUPS_CONFIG ?= cups-config
CUPS_CFLAGS ?= $(shell $(CUPS_CONFIG) --cflags 2>/dev/null)
CUPS_LIBS ?= $(shell $(CUPS_CONFIG) --libs 2>/dev/null || echo -lcups)

CXXFLAGS ?= -O2
CXXFLAGS += -Wall -Wno-multichar $(CUPS_CFLAGS)
LDFLAGS += -shared
LIBS := $(CUPS_LIBS) -lbe

ADDONSDIR ?= $(shell finddir B_USER_NONPACKAGED_ADDONS_DIRECTORY 2>/dev/null)
TRANSPORTDIR := $(DESTDIR)$(ADDONSDIR)/Print/transport

SOURCES := \
	src/CupsServer.cpp \
	src/CupsTransport.cpp \
	src/SetupWindow.cpp \
	src/TransportAddOn.cpp

OBJECTS := $(SOURCES:src/%.cpp=objects/%.o)

all: objects/$(NAME)

objects/$(NAME): $(OBJECTS)
	$(CXX) $(LDFLAGS) -o $@ $(OBJECTS) $(LIBS)

objects/%.o: src/%.cpp src/*.h
	@mkdir -p objects
	$(CXX) $(CXXFLAGS) -fPIC -c -o $@ $<

# The old file is removed first: copying over an add-on that a running print
# job has loaded would change its code under it.
install: objects/$(NAME)
	mkdir -p "$(TRANSPORTDIR)"
	rm -f "$(TRANSPORTDIR)/$(NAME)"
	cp objects/$(NAME) "$(TRANSPORTDIR)/$(NAME)"

clean:
	rm -rf objects

.PHONY: all install clean
