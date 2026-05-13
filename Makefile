APP_NAME := WorkspaceManager
EXECUTABLE := WorkspaceMenuBar
HELPER := WorkspaceSwitcherHelper
CONFIGURATION := release
BUILD_ROOT := build
APP_BUNDLE := $(BUILD_ROOT)/$(APP_NAME).app
CONTENTS := $(APP_BUNDLE)/Contents
MACOS := $(CONTENTS)/MacOS
RESOURCES := $(CONTENTS)/Resources
SWIFT_BUILD_DIR := .build/$(CONFIGURATION)
SIGN_IDENTITY ?= Workspace Manager Local Code Signing

.PHONY: build run install clean test

build:
	swift build -c $(CONFIGURATION) --product $(EXECUTABLE)
	swift build -c $(CONFIGURATION) --product $(HELPER)
	chmod +x Scripts/ensure-local-codesign-identity.sh
	Scripts/ensure-local-codesign-identity.sh >/dev/null
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(MACOS)" "$(RESOURCES)"
	cp "$(SWIFT_BUILD_DIR)/$(EXECUTABLE)" "$(MACOS)/$(APP_NAME)"
	cp "$(SWIFT_BUILD_DIR)/$(HELPER)" "$(MACOS)/$(HELPER)"
	cp "Resources/Info.plist" "$(CONTENTS)/Info.plist"
	chmod +x "$(MACOS)/$(APP_NAME)"
	chmod +x "$(MACOS)/$(HELPER)"
	codesign --force --deep --sign "$(SIGN_IDENTITY)" "$(APP_BUNDLE)"

run: build
	open "$(APP_BUNDLE)"

install: build
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(APP_BUNDLE)" "/Applications/$(APP_NAME).app"

test:
	swift run WorkspaceCoreUnitTests

clean:
	swift package clean
	rm -rf "$(BUILD_ROOT)"
