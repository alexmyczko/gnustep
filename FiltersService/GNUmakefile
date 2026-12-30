# Filters.service - the Debian "filters" in the GNUstep Services menu

ifeq ($(GNUSTEP_MAKEFILES),)
  GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
ifeq ($(GNUSTEP_MAKEFILES),)
  $(error GNUSTEP_MAKEFILES is not set; install gnustep-make)
endif

include $(GNUSTEP_MAKEFILES)/common.make

VERSION = 1.0
PACKAGE_NAME = gnustep-filters.services

SERVICE_NAME = Filters
Filters_OBJC_FILES = main.m FiltersProvider.m
Filters_GUI_LIBS = -lgnustep-gui
ADDITIONAL_OBJCFLAGS += -Wall

include $(GNUSTEP_MAKEFILES)/service.make

# Runs the filters through the same code path the service uses.
check:: all
	./Filters.service/Filters --self-test
