include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Login
Login_OBJC_FILES = main.m LGGreetd.m LGSessions.m LGConfig.m LGLoginController.m
Login_HEADER_FILES = LGGreetd.h LGSessions.h LGConfig.h LGLoginController.h
Login_MAIN_MODEL_FILE =
Login_RESOURCE_FILES = $(wildcard Login.tiff)
Login_APPLICATION_ICON = $(if $(wildcard Login.tiff),Login.tiff)
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2 -D_FORTIFY_SOURCE=2 \
	-fstack-protector-strong
ADDITIONAL_LDFLAGS += -Wl,-z,relro,-z,now

# "make selftest=yes" builds the scripted self-test (see tools/selftest.sh)
ifeq ($(selftest),yes)
Login_OBJC_FILES += LGSelfTest.m
ADDITIONAL_OBJCFLAGS += -DLG_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make

# Greeter launcher, X11 session helpers and the default configuration.
# (These live outside the GNUstep domains; PREFIX is /usr for Debian.)
PREFIX ?= /usr
LIBEXEC = $(PREFIX)/libexec/gnustep-login
# where Login.app ends up on the target system (GNUSTEP_APPS includes DESTDIR)
APPS_RUNTIME = $(abspath $(if $(DESTDIR),$(patsubst $(DESTDIR)%,/%,$(GNUSTEP_APPS)),$(GNUSTEP_APPS)))

after-install::
	install -d $(DESTDIR)$(PREFIX)/bin $(DESTDIR)$(LIBEXEC) \
		$(DESTDIR)/etc/GNUstep $(DESTDIR)$(PREFIX)/share/man/man8 \
		$(DESTDIR)$(PREFIX)/share/gnustep-login
	sed 's|@LOGIN_APP@|$(APPS_RUNTIME)/Login.app/Login|' \
		scripts/gnustep-login-greeter.in > $(DESTDIR)$(PREFIX)/bin/gnustep-login-greeter
	chmod 755 $(DESTDIR)$(PREFIX)/bin/gnustep-login-greeter
	sed 's|/usr/libexec/gnustep-login|$(LIBEXEC)|' scripts/x11-session \
		> $(DESTDIR)$(LIBEXEC)/x11-session
	chmod 755 $(DESTDIR)$(LIBEXEC)/x11-session
	install -m 755 scripts/x11-client $(DESTDIR)$(LIBEXEC)/x11-client
	install -m 644 data/Login.plist $(DESTDIR)/etc/GNUstep/Login.plist
	install -m 644 data/config.toml $(DESTDIR)$(PREFIX)/share/gnustep-login/config.toml
	install -m 644 data/gnustep-login-greeter.8 $(DESTDIR)$(PREFIX)/share/man/man8/

check::
	tools/selftest.sh
