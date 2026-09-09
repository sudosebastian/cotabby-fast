# Tabfast — local Developer ID build sharing and Sparkle deployment.

APP_NAME := Tabfast
SCHEME := Cotabby
PROJECT := Cotabby.xcodeproj
CONFIG := Release

BUILDS_DIR := /Volumes/site06-vault/builds/$(APP_NAME)
DERIVED_DATA := build/DerivedData
ARCHIVE_PATH := build/distribution/$(APP_NAME).xcarchive
EXPORT_PATH := build/distribution/export
EXPORT_OPTIONS := Config/ExportOptions-DeveloperID.plist
MACDEPLOY := $(HOME)/.macdeploy/venv/bin/python $(HOME)/.macdeploy/bin/macdeploy.py

.PHONY: generate archive export share verify-share deploy-sparkle open clean

generate:
	xcodegen generate

archive: generate
	rm -rf "$(ARCHIVE_PATH)" "$(EXPORT_PATH)"
	mkdir -p "$(dir $(ARCHIVE_PATH))"
	xcodebuild -project "$(PROJECT)" -scheme "$(SCHEME)" -configuration "$(CONFIG)" \
		-destination 'platform=macOS' -derivedDataPath "$(DERIVED_DATA)" \
		-archivePath "$(ARCHIVE_PATH)" \
		DEVELOPMENT_TEAM=8A4G7KXRPM CODE_SIGN_STYLE=Automatic \
		-allowProvisioningUpdates archive

export: archive
	xcodebuild -exportArchive \
		-archivePath "$(ARCHIVE_PATH)" \
		-exportPath "$(EXPORT_PATH)" \
		-exportOptionsPlist "$(EXPORT_OPTIONS)" \
		-allowProvisioningUpdates

# A stable shared copy for local installation and handoff, matching the other macOS projects.
share: export
	@bash scripts/share_release.sh "$(APP_NAME)" "$(BUILDS_DIR)" "$(EXPORT_PATH)/$(APP_NAME).app"

verify-share:
	@bash scripts/verify_shared_release.sh "$(BUILDS_DIR)/$(APP_NAME).app"

deploy-sparkle:
	$(MACDEPLOY) deploy $(APP_NAME) --channel stable

open: share
	open "$(BUILDS_DIR)/$(APP_NAME).app"

clean:
	rm -rf "$(ARCHIVE_PATH)" "$(EXPORT_PATH)"
