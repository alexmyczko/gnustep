include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Maps
Maps_OBJC_FILES = main.m MPGeo.m MPNet.m MPTiles.m MPUI.m MPGlyphs.m \
	MPPlace.m MPServices.m MPRoute.m MPStore.m MPMapView.m MPControls.m \
	MPListView.m MPSidebar.m MPAppController.m MPVector.m
Maps_HEADER_FILES = MPGeo.h MPNet.h MPTiles.h MPUI.h MPGlyphs.h \
	MPPlace.h MPServices.h MPRoute.h MPStore.h MPMapView.h MPControls.h \
	MPListView.h MPSidebar.h MPAppController.h MPVector.h
Maps_MAIN_MODEL_FILE =
Maps_RESOURCE_FILES = $(wildcard Maps.tiff)
Maps_APPLICATION_ICON = $(if $(wildcard Maps.tiff),Maps.tiff)
Maps_GUI_LIBS = -lcurl -lcairo -lm
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2
ADDITIONAL_LDFLAGS += -rdynamic

ifeq ($(selftest),yes)
Maps_OBJC_FILES += MPSelfTest.m
ADDITIONAL_OBJCFLAGS += -DMP_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make

# Redraw the application icon (drawn in code, see MPGlyphs.m)
icons: all
	./Maps.app/Maps -MPWriteIcon "$(CURDIR)/Maps.tiff"
