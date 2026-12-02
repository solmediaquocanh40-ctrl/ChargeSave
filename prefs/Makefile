TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = ChargeGuardPrefs

ChargeGuardPrefs_FILES = CGRootListController.m CGSliderNumbers.m
ChargeGuardPrefs_FRAMEWORKS = UIKit UniformTypeIdentifiers
ChargeGuardPrefs_INSTALL_PATH = /Library/PreferenceBundles
ChargeGuardPrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-error
ChargeGuardPrefs_LDFLAGS = -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk

# Đóng gói entry PreferenceLoader HAI LỚP (bài học AGENTS #42/#44): lớp 1 là file
# layout/Library/PreferenceLoader/Preferences/ChargeGuard.plist ở gốc dự án,
# lớp 2 chép từ entry.plist của chính prefs vào staging — prefs là phần chắc chắn
# tới được repo. Lỗi chép chỉ in cảnh báo, không làm chết build.
after-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/ChargeGuard.plist" && echo "ChargeGuardPrefs: da chep entry PreferenceLoader (lop 2)" || echo "ChargeGuardPrefs: CANH BAO khong chep duoc entry PreferenceLoader"$(ECHO_END)
