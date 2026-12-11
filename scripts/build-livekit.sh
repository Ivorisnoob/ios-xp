#!/bin/sh
# Builds the LiveKit voice bridge and its dependencies into packages/livekit/:
#   AALiveKit.framework, LiveKitWebRTC.framework, RustLiveKitFFI.framework
# Copy all three into the IPA's Payload/<App>.app/Frameworks/ next to aa-xp.dylib.
# Without them, aa-xp leaves voice chats on Agora.
set -eu
cd "$(dirname "$0")/../livekit"
# IPHONEOS_DEPLOYMENT_TARGET pins every built target to iOS 13 regardless of the host SDK/Xcode.
# Binary deps (LiveKitWebRTC, RustLiveKitFFI) also ship with minos 13.0.
xcodebuild -scheme AALiveKit -destination 'generic/platform=iOS' -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=13.0 build
PRODUCTS=build/Build/Products/Release-iphoneos
OUT=../packages/livekit
rm -rf "$OUT"; mkdir -p "$OUT"
for fw in "$PRODUCTS/PackageFrameworks/AALiveKit.framework" "$PRODUCTS/LiveKitWebRTC.framework" "$PRODUCTS/RustLiveKitFFI.framework"; do
  cp -R "$fw" "$OUT/"
  rm -rf "$OUT/$(basename "$fw")/Headers" "$OUT/$(basename "$fw")/Modules"
done
install_name_tool -add_rpath @executable_path/Frameworks "$OUT/AALiveKit.framework/AALiveKit"
echo "built $OUT"
