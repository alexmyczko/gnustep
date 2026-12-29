# Steptone - an open, named colour standard (2000 colours)
# Upstream build: needs python3 (stdlib only); GNUstep .clr also needs
# gnustep-make + gnustep-gui headers. Set WITH_GNUSTEP=no to skip it.

PACKAGE      = gnustep-steptone
VERSION      = 1.0
PYTHON      ?= python3
PREFIX      ?= /usr/local
DATADIR     ?= $(PREFIX)/share
DOCDIR      ?= $(DATADIR)/doc/gnustep-steptone
PALETTEDIR  ?= $(DATADIR)/steptone
WITH_GNUSTEP ?= $(if $(shell command -v gnustep-config 2>/dev/null),yes,no)

ifeq ($(WITH_GNUSTEP),yes)
GNUSTEP_MAKEFILES ?= $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
# Default: the GNUstep LOCAL domain for /usr/local, SYSTEM domain otherwise.
# Distributions may override GNUSTEP_COLORS_DIR (Debian: /usr/share/GNUstep/Colors).
ifeq ($(PREFIX),/usr/local)
GNUSTEP_COLORS_DIR ?= $(shell gnustep-config --variable=GNUSTEP_LOCAL_LIBRARY)/Colors
else
GNUSTEP_COLORS_DIR ?= $(shell gnustep-config --variable=GNUSTEP_SYSTEM_LIBRARY)/Colors
endif
endif

EXPORTS = steptone.gpl steptone.soc steptone.css steptone.json steptone.txt
BUILT   = $(addprefix build/,$(EXPORTS))

all: $(BUILT) $(if $(filter yes,$(WITH_GNUSTEP)),build/Steptone.clr)

$(BUILT): data/steptone.csv scripts/export.py
	$(PYTHON) scripts/export.py data/steptone.csv build $(VERSION)

gnustep/obj/steptone-mkclr: gnustep/mkclr.m gnustep/GNUmakefile
	$(MAKE) -C gnustep GNUSTEP_MAKEFILES=$(GNUSTEP_MAKEFILES) messages=yes

# GNUstep tools want a writable defaults dir; keep the build hermetic.
build/Steptone.clr: data/steptone.csv gnustep/obj/steptone-mkclr
	@mkdir -p build/gsdefaults
	sed 's|^GNUSTEP_USER_DEFAULTS_DIR=.*||' $${GNUSTEP_CONFIG_FILE:-/etc/GNUstep/GNUstep.conf} \
	  > build/gnustep.conf 2>/dev/null || true
	echo "GNUSTEP_USER_DEFAULTS_DIR=$(CURDIR)/build/gsdefaults" >> build/gnustep.conf
	chmod 644 build/gnustep.conf
	GNUSTEP_CONFIG_FILE=$(CURDIR)/build/gnustep.conf \
	  gnustep/obj/steptone-mkclr data/steptone.csv $@

check: all
	$(PYTHON) scripts/check.py data/steptone.csv

install: all
	install -d $(DESTDIR)$(PALETTEDIR) $(DESTDIR)$(DOCDIR)
	install -m 644 data/steptone.csv $(BUILT) $(DESTDIR)$(PALETTEDIR)/
	install -m 644 README.md $(DESTDIR)$(DOCDIR)/
	# palette search paths of common apps -> symlinks to the canonical copy
	for d in inkscape/palettes gimp/2.0/palettes gimp/3.0/palettes krita/palettes; do \
	  install -d $(DESTDIR)$(DATADIR)/$$d; \
	  ln -sf $$(echo $$d | sed 's|[^/]*|..|g')/steptone/steptone.gpl \
	    $(DESTDIR)$(DATADIR)/$$d/steptone.gpl; \
	done
ifeq ($(WITH_GNUSTEP),yes)
	install -d $(DESTDIR)$(GNUSTEP_COLORS_DIR)
	install -m 644 build/Steptone.clr $(DESTDIR)$(GNUSTEP_COLORS_DIR)/
endif

uninstall:
	rm -rf $(DESTDIR)$(PALETTEDIR) $(DESTDIR)$(DOCDIR)
	rm -f $(foreach d,inkscape/palettes gimp/2.0/palettes gimp/3.0/palettes krita/palettes,$(DESTDIR)$(DATADIR)/$(d)/steptone.gpl)
ifeq ($(WITH_GNUSTEP),yes)
	rm -f $(DESTDIR)$(GNUSTEP_COLORS_DIR)/Steptone.clr
endif

dist:
	rm -rf $(PACKAGE)-$(VERSION)
	mkdir $(PACKAGE)-$(VERSION)
	cp -r Makefile README.md LICENSE data scripts gnustep $(PACKAGE)-$(VERSION)/
	rm -rf $(PACKAGE)-$(VERSION)/gnustep/obj
	tar -cJf $(PACKAGE)-$(VERSION).tar.xz $(PACKAGE)-$(VERSION)
	rm -rf $(PACKAGE)-$(VERSION)

clean:
	rm -rf build
	-$(MAKE) -C gnustep GNUSTEP_MAKEFILES=$(GNUSTEP_MAKEFILES) clean >/dev/null 2>&1
	rm -rf gnustep/obj

.PHONY: all check install uninstall dist clean
