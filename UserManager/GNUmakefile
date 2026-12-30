include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = UserManager
UserManager_OBJC_FILES = main.m UMAppController.m UMModel.m UMTask.m \
	UMPrivilege.m UMCrypt.m UMFiles.m UMCommands.m UMSessions.m UMUI.m \
	UMUserPanel.m UMGroupPanel.m UMFilesView.m UMIcon.m
UserManager_HEADER_FILES = UMAppController.h UMModel.h UMTask.h \
	UMPrivilege.h UMCrypt.h UMFiles.h UMCommands.h UMSessions.h UMUI.h \
	UMUserPanel.h UMGroupPanel.h UMFilesView.h UMIcon.h
UserManager_MAIN_MODEL_FILE =
UserManager_RESOURCE_FILES = $(wildcard UserManager.tiff) helper/obj/um-helper
UserManager_APPLICATION_ICON = $(if $(wildcard UserManager.tiff),UserManager.tiff)
UserManager_GUI_LIBS = -lcrypt
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2
ADDITIONAL_LDFLAGS += -rdynamic

# "make selftest=yes" builds a scripted self-test (run with -UMSelfTest YES)
ifeq ($(selftest),yes)
UserManager_OBJC_FILES += UMSelfTest.m
ADDITIONAL_OBJCFLAGS += -DUM_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make

before-all:: helper/obj/um-helper

helper/obj/um-helper: helper/um-helper.c
	@mkdir -p helper/obj
	$(CC) -O2 -Wall -Wextra -Wno-unused-parameter $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ $<

after-clean::
	rm -rf helper/obj

# Re-draw the icon (drawn in code, see UMIcon.m):  make icons
icons: all
	./UserManager.app/UserManager -UMWriteIcon "$(CURDIR)/UserManager.tiff"
