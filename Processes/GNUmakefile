include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Processes
Processes_OBJC_FILES = main.m PRSystem.m PRViews.m PRController.m
Processes_C_FILES = PRX11.c
Processes_HEADER_FILES = PRSystem.h PRViews.h PRController.h PRX11.h
Processes_MAIN_MODEL_FILE =
Processes_RESOURCE_FILES = $(wildcard Processes.tiff)
Processes_APPLICATION_ICON = $(if $(wildcard Processes.tiff),Processes.tiff)
Processes_GUI_LIBS = -lX11 -ldl
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2
ADDITIONAL_CFLAGS += -Wall -O2

include $(GNUSTEP_MAKEFILES)/application.make

# The icon is drawn in code (PRViews.m); regenerate with "make icon"
icon: all
	./Processes.app/Processes -PRWriteIcon "$(CURDIR)/Processes.tiff"
