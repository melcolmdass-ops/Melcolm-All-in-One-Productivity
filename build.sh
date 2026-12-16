#!/bin/zsh
# Builds "Melcolm All-in-One.app" and (with --install) copies it to /Applications.
set -e
cd "$(dirname "$0")"
swift build -c release
APP="build/Melcolm All-in-One.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MelcolmAIO "$APP/Contents/MacOS/MelcolmAIO"
cp Info.plist "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/LICENSE-WhichSpace-MIT.txt"
cp THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/THIRD_PARTY_NOTICES.md"
# MediaRemote adapter (vendored, BSD-3): reads what's playing in any app. Built with clang,
# ad-hoc signed BEFORE the app's final codesign. If it fails we warn and carry on.
build_adapter() {
  local V=vendor/mediaremote-adapter B=build/MediaRemoteAdapter.framework
  rm -rf "$B"; mkdir -p "$B/Versions/A/Headers" "$B/Versions/A/Resources" || return 1
  local SRCS=($V/src/adapter/{env,get,globals,keys,now_playing,repeat,seek,send,shuffle,speed,stream,commands,test}.m $V/src/private/MediaRemote.m $V/src/utility/{Debounce,helpers}.m)
  local OUT="$B/Versions/A/MediaRemoteAdapter"
  local FLAGS=(-dynamiclib -fobjc-arc -fvisibility=default -I$V/include -I$V/src -framework Foundation -framework AppKit -framework UniformTypeIdentifiers -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter)
  clang -arch arm64 -arch x86_64 $FLAGS $SRCS -o "$OUT" 2>/dev/null || clang -arch arm64 $FLAGS $SRCS -o "$OUT" || return 1
  cp $V/include/MediaRemoteAdapter.h "$B/Versions/A/Headers/"
  cat > "$B/Versions/A/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>MediaRemoteAdapter</string><key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string><key>CFBundlePackageType</key><string>FMWK</string><key>CFBundleVersion</key><string>0.1.0</string><key>CFBundleShortVersionString</key><string>0.1</string></dict></plist>
PLIST
  (cd "$B/Versions" && ln -sfn A Current)
  (cd "$B" && ln -sfn Versions/Current/MediaRemoteAdapter MediaRemoteAdapter && ln -sfn Versions/Current/Headers Headers && ln -sfn Versions/Current/Resources Resources)
  codesign --force --deep --sign - "$B" || return 1
}
if build_adapter; then
  cp -R build/MediaRemoteAdapter.framework "$APP/Contents/Resources/MediaRemoteAdapter.framework"
  cp vendor/mediaremote-adapter/bin/mediaremote-adapter.pl "$APP/Contents/Resources/mediaremote-adapter.pl"
  cp vendor/mediaremote-adapter/LICENSE "$APP/Contents/Resources/mediaremote-adapter-LICENSE"
else
  echo "warning: MediaRemote adapter failed to build; the app will fall back without it" >&2
fi
# Sign with the local certificate if it exists (run ./make-cert.sh once), so macOS
# remembers permissions between builds. Falls back to ad-hoc signing.
ID=$(security find-identity -p codesigning | grep "Melcolm Local Signing" | head -1 | awk '{print $2}')
codesign --force --deep --sign "${ID:--}" "$APP"
echo "Built $APP"
if [[ "$1" == "--install" ]]; then
  pkill -x MelcolmAIO || true
  rm -rf "/Applications/Melcolm All-in-One.app"
  cp -R "$APP" /Applications/
  open "/Applications/Melcolm All-in-One.app"
  echo "Installed and opened"
fi
