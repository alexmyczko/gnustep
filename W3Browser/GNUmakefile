include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Tentacle
Tentacle_OBJC_FILES = main.m W3Controller.m W3Document.m
Tentacle_C_FILES = WebHost.c
Tentacle_HEADER_FILES = W3Controller.h W3Document.h WebHost.h
Tentacle_RESOURCE_FILES = Resources/Welcome.html Resources/Help.html Tentacle.tiff
Tentacle_APPLICATION_ICON = Tentacle.tiff
Tentacle_MAIN_MODEL_FILE =

WEBKIT_PKGS = webkit2gtk-4.1 gtk+-3.0 x11
ADDITIONAL_CFLAGS += -Wall $(shell pkg-config --cflags $(WEBKIT_PKGS))
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import
ADDITIONAL_GUI_LIBS += $(shell pkg-config --libs $(WEBKIT_PKGS))

include $(GNUSTEP_MAKEFILES)/application.make
