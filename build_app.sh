#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Veil"
APP_DIR="${ROOT_DIR}/build/${APP_NAME}.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RES_DIR="${APP_DIR}/Contents/Resources"
BIN_PATH="${MACOS_DIR}/${APP_NAME}"
PLIST_PATH="${APP_DIR}/Contents/Info.plist"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

swiftc \
	-O \
	-target x86_64-apple-macosx12.0 \
	-framework SwiftUI \
	-framework AppKit \
	-framework CoreGraphics \
	-framework ApplicationServices \
	-framework ImageIO \
	"${ROOT_DIR}/Sources/VeilL10n.swift" \
	"${ROOT_DIR}/Sources/TransparentBarController.swift" \
	"${ROOT_DIR}/Sources/MenuBarHider.swift" \
	"${ROOT_DIR}/Sources/main.swift" \
	-o "${BIN_PATH}"

# Package macOS 27 Liquid Glass HIG-padded AppIcon.icns from assets/icon-macos.png (824x824 centered inside 1024x1024 + soft shadow)
TMP_WORK="$(mktemp -d)"
ICON_SRC="${ROOT_DIR}/assets/icon-macos.png"
if [ ! -f "${ICON_SRC}" ]; then
	ICON_SRC="${ROOT_DIR}/assets/icon-1024.png"
fi
ICON_1024="${TMP_WORK}/icon-padded-1024.png"
swift - "${ICON_SRC}" "${ICON_1024}" <<'SWIFT'
import AppKit
let src = CommandLine.arguments[1]
let dst = CommandLine.arguments[2]
guard let img = NSImage(contentsOfFile: src),
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
      ) else { exit(1) }
rep.size = NSSize(width: 1024, height: 1024)
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
ctx.cgContext.setShadow(offset: CGSize(width: 0, height: -12), blur: 20, color: NSColor.black.withAlphaComponent(0.30).cgColor)
img.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), from: .zero, operation: .sourceOver, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
if let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: dst))
}
SWIFT

ICONSET="${TMP_WORK}/AppIcon.iconset"
mkdir -p "${ICONSET}"
for sz in 16 32 128 256 512; do
	sips -z "${sz}" "${sz}" "${ICON_1024}" --out "${ICONSET}/icon_${sz}x${sz}.png" >/dev/null
	dbl=$((sz * 2))
	sips -z "${dbl}" "${dbl}" "${ICON_1024}" --out "${ICONSET}/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "${ICONSET}" -o "${RES_DIR}/AppIcon.icns"
cp "${RES_DIR}/AppIcon.icns" "${ROOT_DIR}/assets/AppIcon.icns"
rm -rf "${TMP_WORK}"

cat > "${PLIST_PATH}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>io.github.conradzn.veil</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.1.0</string>
	<key>CFBundleVersion</key>
	<string>2</string>
	<key>LSMinimumSystemVersion</key>
	<string>12.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSAppSleepDisabled</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "${PLIST_PATH}" >/dev/null
codesign --force --deep --sign - --identifier "io.github.conradzn.veil" "${APP_DIR}" >/dev/null 2>&1 || true

# Export release ZIP & DMG
rm -f "${ROOT_DIR}/build/Veil-v1.1.zip" "${ROOT_DIR}/build/Veil-v1.1.dmg"
ditto -c -k --sequesterRsrc --keepParent "${APP_DIR}" "${ROOT_DIR}/build/Veil-v1.1.zip"
DMG_STAGING="$(mktemp -d)"
cp -R "${APP_DIR}" "${DMG_STAGING}/Veil.app"
ln -s /Applications "${DMG_STAGING}/Applications"
hdiutil create -volname "Veil" -srcfolder "${DMG_STAGING}" -ov -format UDZO "${ROOT_DIR}/build/Veil-v1.1.dmg" >/dev/null
rm -rf "${DMG_STAGING}"

ls -lh "${BIN_PATH}" "${ROOT_DIR}/build/Veil-v1.1.dmg" "${ROOT_DIR}/build/Veil-v1.1.zip"
printf '[build-app] Built %s\n' "${APP_DIR}"
