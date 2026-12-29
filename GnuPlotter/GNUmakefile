include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = GnuPlotter
GnuPlotter_OBJC_FILES = main.m AppController.m GPDocument.m GPEngine.m \
	GPModel.m GPPlotView.m GPUtil.m GPSelfTest.m
GnuPlotter_HEADER_FILES = AppController.h GPDocument.h GPEngine.h \
	GPModel.h GPPlotView.h GPUtil.h
GnuPlotter_RESOURCE_FILES = GnuPlotter.tiff
GnuPlotter_APPLICATION_ICON = GnuPlotter.tiff
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import
ADDITIONAL_GUI_LIBS += -lm
ifeq ($(SELFTEST),1)
ADDITIONAL_OBJCFLAGS += -DGP_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make
