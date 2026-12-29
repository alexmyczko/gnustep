include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = ScanStep
ScanStep_OBJC_FILES = main.m SSAppController.m SSUtil.m SSDialog.m \
	SSImage.m SSSane.m SSScanWindow.m SSOptionsPanel.m SSPage.m \
	SSDocument.m SSPageViews.m SSTask.m SSUnpaper.m SSFilterPanel.m \
	SSLanguages.m SSOCR.m SSOCRPanel.m SSExport.m SSIcons.m
ScanStep_HEADER_FILES = SSAppController.h SSUtil.h SSDialog.h SSImage.h \
	SSSane.h SSScanWindow.h SSOptionsPanel.h SSPage.h SSDocument.h \
	SSPageViews.h SSTask.h SSUnpaper.h SSFilterPanel.h SSLanguages.h \
	SSOCR.h SSOCRPanel.h SSExport.h SSIcons.h
ScanStep_MAIN_MODEL_FILE =
ScanStep_RESOURCE_FILES = $(wildcard ScanStep.tiff ScanStepDoc.tiff)
ScanStep_APPLICATION_ICON = $(if $(wildcard ScanStep.tiff),ScanStep.tiff)
ScanStep_GUI_LIBS = -lsane -ltesseract -lleptonica -lwebp -lz -lm
ADDITIONAL_INCLUDE_DIRS += -I/usr/include/x86_64-linux-gnu
ADDITIONAL_LDFLAGS += -rdynamic
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2

# "make selftest=yes" builds a scripted self-test (run with -SSSelfTest YES)
ifeq ($(selftest),yes)
ScanStep_OBJC_FILES += SSSelfTest.m
ADDITIONAL_OBJCFLAGS += -DSS_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make

# Re-draw the icons (they are drawn in code, see SSIcons.m):
#   make icons
icons: all
	./ScanStep.app/ScanStep -SSWriteIcons "$(CURDIR)"
