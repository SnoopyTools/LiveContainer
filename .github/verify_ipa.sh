#!/bin/bash
# Enhanced Edition: verifies the structure of the produced IPAs.
# Usage: verify_ipa.sh <ipa> [--sidestore]
set -u
IPA="$1"; SIDESTORE="${2:-}"
fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "::error::$IPA: missing $1"; fail=1; fi; }

echo "Verifying $IPA"
[ -f "$IPA" ] || { echo "::error::$IPA not found"; exit 1; }
T=$(mktemp -d); unzip -q "$IPA" -d "$T"
APP="$T/Payload/LiveContainer.app"

check "Payload/LiveContainer.app"                 "[ -d '$APP' ]"
check "main executable"                           "[ -f '$APP/LiveContainer' ]"
check "Info.plist"                                "[ -f '$APP/Info.plist' ]"
check "Frameworks/LiveContainerSwiftUI.framework" "[ -d '$APP/Frameworks/LiveContainerSwiftUI.framework' ]"
check "Frameworks/LiveContainerShared.framework"  "[ -d '$APP/Frameworks/LiveContainerShared.framework' ]"
check "Frameworks/TweakLoader.dylib"              "[ -f '$APP/Frameworks/TweakLoader.dylib' ]"
check "PlugIns/LiveProcess.appex"                 "[ -d '$APP/PlugIns/LiveProcess.appex' ]"
check "PlugIns/LaunchAppExtension.appex"          "[ -d '$APP/PlugIns/LaunchAppExtension.appex' ]"
check "PlugIns/ShareExtension.appex"              "[ -d '$APP/PlugIns/ShareExtension.appex' ]"
# Enhanced Edition code is really in the binaries
SWIFTUI_BIN="$APP/Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI"
check "folder + switching code in LiveContainerSwiftUI" "strings -a '$SWIFTUI_BIN' | grep -c 'LCAppSwitchManager' >/dev/null && strings -a '$SWIFTUI_BIN' | grep -c 'LCAppFolderLayout' >/dev/null"
check "standard-mode return code in TweakLoader"        "strings -a '$APP/Frameworks/TweakLoader.dylib' | grep -c 'LCGuestReturnController' >/dev/null"

if [ "$SIDESTORE" = "--sidestore" ]; then
  check "Frameworks/SideStoreSupport.framework"   "[ -d '$APP/Frameworks/SideStoreSupport.framework' ]"
  check "Frameworks/SideStoreApp.framework"       "[ -d '$APP/Frameworks/SideStoreApp.framework' ]"
  check "SideStore dylib"                         "[ -f '$APP/Frameworks/SideStoreApp.framework/SideStore' ]"
  check "PlugIns/LiveWidgetExtension.appex"       "[ -d '$APP/PlugIns/LiveWidgetExtension.appex' ]"
  check "ALTAppGroups in Info.plist"              "/usr/libexec/PlistBuddy -c 'Print :ALTAppGroups:0' '$APP/Info.plist' >/dev/null 2>&1"
  check "sidestore URL scheme"                    "/usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes' '$APP/Info.plist' | grep -q 'sidestore'"
  check "SideStore intents metadata"              "[ -d '$APP/Metadata.appintents' ]"
else
  check "SideStoreSupport.framework excluded from plain IPA" "[ ! -d '$APP/Frameworks/SideStoreSupport.framework' ]"
fi

echo "Bundle id: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
echo "Version:   $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist") ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist"))"
du -sh "$IPA"
rm -rf "$T"
exit $fail
