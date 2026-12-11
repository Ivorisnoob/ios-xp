#!/bin/sh
# Builds the LiveKit voice bridge and its dependencies into packages/livekit/:
#   AALiveKit.framework, LiveKitWebRTC.framework, RustLiveKitFFI.framework
# Copy all three into the IPA's Payload/<App>.app/Frameworks/ next to aa-xp.dylib.
# Without them, aa-xp leaves voice chats on Agora.
set -eu
cd "$(dirname "$0")/../livekit"
xcodebuild -scheme AALiveKit -destination 'generic/platform=iOS' -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
PRODUCTS=build/Build/Products/Release-iphoneos
OUT=../packages/livekit
rm -rf "$OUT"; mkdir -p "$OUT"
for fw in "$PRODUCTS/PackageFrameworks/AALiveKit.framework" "$PRODUCTS/LiveKitWebRTC.framework" "$PRODUCTS/RustLiveKitFFI.framework"; do
  cp -R "$fw" "$OUT/"
  rm -rf "$OUT/$(basename "$fw")/Headers" "$OUT/$(basename "$fw")/Modules"
done
install_name_tool -add_rpath @executable_path/Frameworks "$OUT/AALiveKit.framework/AALiveKit"
echo "built $OUT"
