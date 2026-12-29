include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = OSInstaller
OSInstaller_OBJC_FILES = main.m AppController.m
OSInstaller_HEADER_FILES = AppController.h
OSInstaller_RESOURCE_FILES = OSInstaller.tiff osinstaller-backend.sh
OSInstaller_APPLICATION_ICON = OSInstaller.tiff
OSInstaller_LANGUAGES = English
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import

include $(GNUSTEP_MAKEFILES)/application.make

after-all::
	chmod 755 $(APP_NAME).app/Resources/osinstaller-backend.sh
