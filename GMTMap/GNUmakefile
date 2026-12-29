include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = GMTMap
GMTMap_OBJC_FILES = main.m AppController.m AppController+Inspector.m \
	MapScript.m GMTRunner.m UIUtil.m
GMTMap_HEADER_FILES = AppController.h MapScript.h GMTRunner.h UIUtil.h
GMTMap_RESOURCE_FILES = GMTMap.tiff
GMTMap_APPLICATION_ICON = GMTMap.tiff
GMTMap_LANGUAGES = English
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import

include $(GNUSTEP_MAKEFILES)/application.make
