# language: Makefile, file: Makefile, target: Theos
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = Discord

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DiscordTweak
DiscordTweak_FILES = Tweak.xm Process.mm MusicMenu.m
DiscordTweak_CFLAGS = -fobjc-arc -std=c++17 -Wno-deprecated-declarations -I$(THEOS_PROJECT_DIR)
DiscordTweak_FRAMEWORKS = Foundation UIKit AudioToolbox
DiscordTweak_LDFLAGS = -L$(THEOS_PROJECT_DIR)/libs -lsubstrate

include $(THEOS_MAKE_PATH)/tweak.mk
