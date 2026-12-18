makefile
ARCHS = armv7
TARGET = iphone:clang:6.1:6.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = iOS26Clock
iOS26Clock_FILES = Tweak.xm
iOS26Clock_FRAMEWORKS = UIKit CoreGraphics
iOS26Clock_CFLAGS = -isysroot $(THEOS)/sdks/iPhoneOS6.1.sdk
iOS26Clock_LDFLAGS = -isysroot $(THEOS)/sdks/iPhoneOS6.1.sdk

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
