include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Resound
Resound_OBJC_FILES = main.m AppController.m SoundDocument.m SoundView.m \
	SoundEngine.m SoundFile.m UIUtil.m ConsolePanel.m InspectorPanel.m \
	PrefsPanel.m RecordFormatPanel.m
Resound_C_FILES =
Resound_HEADER_FILES = AppController.h SoundDocument.h SoundView.h \
	SoundEngine.h SoundFile.h UIUtil.h ConsolePanel.h InspectorPanel.h \
	PrefsPanel.h RecordFormatPanel.h
Resound_MAIN_MODEL_FILE =
Resound_RESOURCE_FILES = Resound.tiff
Resound_APPLICATION_ICON = Resound.tiff
ADDITIONAL_OBJCFLAGS += -Wall -Wno-import
ADDITIONAL_GUI_LIBS += -lasound -lm

include $(GNUSTEP_MAKEFILES)/application.make
