include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = DisplayConfig
DisplayConfig_OBJC_FILES = main.m DCAppController.m DCOutput.m DCBackend.m \
	DCTask.m DCColor.m DCLayoutView.m DCIcon.m
DisplayConfig_C_FILES = DCXGamma.c
DisplayConfig_HEADER_FILES = DCAppController.h DCOutput.h DCBackend.h \
	DCTask.h DCColor.h DCLayoutView.h DCXGamma.h DCIcon.h
DisplayConfig_MAIN_MODEL_FILE =
DisplayConfig_RESOURCE_FILES = $(wildcard DisplayConfig.tiff) helper/obj/dc-gamma
DisplayConfig_APPLICATION_ICON = $(if $(wildcard DisplayConfig.tiff),DisplayConfig.tiff)
DisplayConfig_GUI_LIBS = -lXrandr -lX11 -lm
ADDITIONAL_OBJCFLAGS += -std=gnu99 -Wall -Wno-import -O2
ADDITIONAL_CFLAGS += -Wall -O2
ADDITIONAL_LDFLAGS += -rdynamic

# "make selftest=yes" builds a scripted self-test (run with -DCSelfTest YES)
ifeq ($(selftest),yes)
DisplayConfig_OBJC_FILES += DCSelfTest.m
ADDITIONAL_OBJCFLAGS += -DDC_SELFTEST
endif

include $(GNUSTEP_MAKEFILES)/application.make

# ---- dc-gamma: the Wayland colour helper (plain C, wayland-client) ----
HYPR_CTM_XML ?= $(firstword $(wildcard \
	/usr/share/hyprland-protocols/protocols/hyprland-ctm-control-v1.xml \
	/usr/local/share/hyprland-protocols/protocols/hyprland-ctm-control-v1.xml))
HELPER_SRC = helper/dc-gamma.c helper/obj/wlr-gamma-control-unstable-v1-protocol.c
HELPER_DEPS = helper/obj/wlr-gamma-control-unstable-v1-client-protocol.h
ifneq ($(HYPR_CTM_XML),)
HELPER_SRC += helper/obj/hyprland-ctm-control-v1-protocol.c
HELPER_DEPS += helper/obj/hyprland-ctm-control-v1-client-protocol.h
HELPER_DEFS = -DHAVE_HYPRLAND_CTM
endif

before-all:: helper/obj/dc-gamma

helper/obj/wlr-gamma-control-unstable-v1-client-protocol.h: helper/wlr-gamma-control-unstable-v1.xml
	@mkdir -p helper/obj
	wayland-scanner client-header $< $@
helper/obj/wlr-gamma-control-unstable-v1-protocol.c: helper/wlr-gamma-control-unstable-v1.xml
	@mkdir -p helper/obj
	wayland-scanner private-code $< $@
# some hyprland-protocols releases have a <description> without summary,
# which wayland-scanner rejects: patch a copy
helper/obj/hyprland-ctm-control-v1.xml: $(HYPR_CTM_XML)
	@mkdir -p helper/obj
	sed 's/<description>$$/<description summary="">/' $< > $@
helper/obj/hyprland-ctm-control-v1-client-protocol.h: helper/obj/hyprland-ctm-control-v1.xml
	wayland-scanner client-header $< $@ 2>/dev/null
helper/obj/hyprland-ctm-control-v1-protocol.c: helper/obj/hyprland-ctm-control-v1.xml
	wayland-scanner private-code $< $@ 2>/dev/null

helper/obj/dc-gamma: $(HELPER_SRC) $(HELPER_DEPS)
	$(CC) -O2 -Wall $(HELPER_DEFS) -Ihelper/obj -o $@ $(HELPER_SRC) -lwayland-client -lm

after-clean::
	rm -rf helper/obj

# Re-draw the icon (drawn in code, see DCIcon.m):  make icons
icons: all
	./DisplayConfig.app/DisplayConfig -DCWriteIcon "$(CURDIR)/DisplayConfig.tiff"
