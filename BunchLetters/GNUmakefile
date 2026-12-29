include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = BunchLetters
BunchLetters_OBJC_FILES = main.m BLAppController.m BLDocument.m BLPagesView.m \
	BLStyles.m BLToolBox.m BLInspector.m BLPreferences.m \
	BLPanels.m BLFields.m BLFormats.m
BunchLetters_HEADER_FILES = BLAppController.h BLDocument.h BLPagesView.h \
	BLStyles.h BLToolBox.h BLInspector.h BLPreferences.h \
	BLPanels.h BLFields.h BLFormats.h
BunchLetters_MAIN_MODEL_FILE =
BunchLetters_RESOURCE_FILES = BunchLetters.tiff BunchLettersDoc.tiff
BunchLetters_APPLICATION_ICON = BunchLetters.tiff
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import

# "make selftest=yes" builds a scripted self-test (run with -BLSelfTest YES)
ifeq ($(selftest),yes)
BunchLetters_OBJC_FILES += BLSelfTest.m
ADDITIONAL_OBJCFLAGS += -DBL_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make
