#!/bin/zsh
# Builds build/Kanten.app.
#   install   copies it to /Applications and starts it
#   package   builds a DMG for other MacBooks
set -euo pipefail
cd "${0:A:h}"
VERSION=$(<VERSION)
# "package" builds for Apple silicon and Intel and signs neutrally, without the name from the developer certificate.
if [[ "${1:-}" == package ]]; then
  ARCHS=(arm64 x86_64); HELPER=(-arch arm64 -arch arm64e -arch x86_64); APP=build/package/Kanten.app
else
  ARCHS=(arm64); HELPER=(-arch arm64 -arch arm64e); APP=build/Kanten.app
  [[ $(uname -m) == x86_64 ]] && { ARCHS=(x86_64); HELPER=(-arch x86_64) }
fi
rm -rf "$APP" build/Kanten.iconset
mkdir -p "$APP/Contents/"{MacOS,Frameworks,Resources} build/Kanten.iconset
PARTS=(); JOBS=()
for A in $ARCHS; do
  swift build -c release --product Kanten --triple $A-apple-macosx14.0 --scratch-path .build/$A > build/$A.log 2>&1 &
  JOBS+=($!); PARTS+=(.build/$A/release/Kanten)
done
for J in $JOBS; do wait $J || { grep -hE "error" build/*.log | sort -u; exit 1 }; done
grep -hE "warning:" build/*.log | sort -u || true
lipo -create $PARTS -output "$APP/Contents/MacOS/Kanten"
strip -S -x "$APP/Contents/MacOS/Kanten"
clang -dynamiclib -O2 -fobjc-arc $HELPER -mmacosx-version-min=14.0 -framework Foundation helper/media.m -install_name @rpath/libmedia.dylib -o "$APP/Contents/Frameworks/libmedia.dylib"
swift tools/icon.swift build/Kanten.iconset
iconutil -c icns build/Kanten.iconset -o "$APP/Contents/Resources/Kanten.icns"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>de.haris.kanten</string>
<key>CFBundleName</key><string>Kanten</string>
<key>CFBundleExecutable</key><string>Kanten</string>
<key>CFBundleIconFile</key><string>Kanten</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAudioCaptureUsageDescription</key><string>Kanten needs this to turn down the sound of a single app. Nothing is recorded or stored.</string>
</dict></plist>
P
mkdir -p "$APP/Contents/Resources/"{en,de}.lproj
echo '"NSAudioCaptureUsageDescription" = "Kanten needs this to turn down the sound of a single app. Nothing is recorded or stored.";' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
echo '"NSAudioCaptureUsageDescription" = "Damit macht Kanten ein einzelnes Programm leiser. Es wird nichts aufgenommen oder gespeichert.";' > "$APP/Contents/Resources/de.lproj/InfoPlist.strings"
IDENTITY=-
[[ "${1:-}" == package ]] || IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign -f -s "${IDENTITY:--}" "$APP/Contents/Frameworks/libmedia.dylib" 2>/dev/null
codesign -f -s "${IDENTITY:--}" "$APP" 2>/dev/null
codesign --verify --strict "$APP" && echo "done: $APP $VERSION"
if [[ "${1:-}" == package ]]; then
  CONTENT=build/package/content; DMG=build/package/Kanten-$VERSION.dmg
  rm -rf "$CONTENT" "$DMG"; mkdir -p "$CONTENT"
  ditto "$APP" "$CONTENT/Kanten.app"
  ln -s /Applications "$CONTENT/Applications"
  textutil -convert rtf -inputencoding UTF-8 -output "$CONTENT/Read me first.rtf" docs/read-me-first.html
  hdiutil create -quiet -volname Kanten -srcfolder "$CONTENT" -fs HFS+ -format UDZO "$DMG"
  echo "ready to share: $DMG"
fi
if [[ "${1:-}" == install ]]; then
  osascript -e 'tell application id "de.haris.kanten" to quit' 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Kanten.app
  ditto "$APP" /Applications/Kanten.app
  open /Applications/Kanten.app
  echo "installed and started"
fi
