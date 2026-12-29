include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Painter
Painter_OBJC_FILES = main.m PTAppController.m PTDocument.m PTCanvasView.m \
	PTImage.m PTPaint.m PTFilters.m PTFormats.m PTState.m PTPanels.m \
	PTDialog.m PTFilterInspector.m
Painter_HEADER_FILES = PTAppController.h PTDocument.h PTCanvasView.h \
	PTImage.h PTPaint.h PTFilters.h PTFormats.h PTState.h PTPanels.h \
	PTDialog.h PTFilterInspector.h
Painter_MAIN_MODEL_FILE =
Painter_RESOURCE_FILES = Painter.tiff PainterDoc.tiff
Painter_APPLICATION_ICON = Painter.tiff
Painter_GUI_LIBS = -lwebp -lheif
ADDITIONAL_INCLUDE_DIRS += -I/usr/include/x86_64-linux-gnu
ADDITIONAL_LDFLAGS += -rdynamic
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2

# "make selftest=yes" builds a scripted self-test (run with -PTSelfTest YES)
ifeq ($(selftest),yes)
Painter_OBJC_FILES += PTSelfTest.m
ADDITIONAL_OBJCFLAGS += -DPT_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make
