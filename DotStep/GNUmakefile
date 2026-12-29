include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = DotStep
DotStep_OBJC_FILES = main.m AppController.m GVDocument.m GVGraph.m \
	GVGraphView.m GVRenderer.m GVSyntax.m GVAttributes.m GVPanels.m
DotStep_HEADER_FILES = AppController.h GVDocument.h GVGraph.h GVGraphView.h \
	GVRenderer.h GVSyntax.h GVAttributes.h GVPanels.h
DotStep_RESOURCE_FILES = DotStep.tiff Resources/Help.txt Resources/Examples
DotStep_APPLICATION_ICON = DotStep.tiff
DotStep_MAIN_MODEL_FILE =

ADDITIONAL_OBJCFLAGS += -Wall -Wno-import
ADDITIONAL_GUI_LIBS += -lm

include $(GNUSTEP_MAKEFILES)/application.make
