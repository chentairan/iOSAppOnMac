#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="iOSAppOnMac"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ICONSET_DIR="/tmp/iosapponmac-AppIcon.iconset"
MODULE_CACHE="/tmp/iosapponmac-module-cache"
mkdir -p "$MODULE_CACHE"
export CLANG_MODULE_CACHE_PATH="$MODULE_CACHE"
export TMPDIR="/tmp"

rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$ICONSET_DIR"

echo "==> Generating app icon..."
cat > "$BUILD_DIR/make_icon.swift" << 'EOF'
import AppKit
import Foundation

let outIcns = CommandLine.arguments[1]

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.08
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = s * 0.22
    let path = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.96, alpha: 1.0),
        NSColor(calibratedRed: 0.36, green: 0.22, blue: 0.88, alpha: 1.0)
    ])!
    gradient.draw(in: path, angle: -55)

    NSColor.white.withAlphaComponent(0.22).setStroke()
    path.lineWidth = max(1.0, s * 0.015)
    path.stroke()

    if let symbol = NSImage(systemSymbolName: "ipad.and.iphone", accessibilityDescription: nil) {
        let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.42, weight: .medium)
        let configured = symbol.withSymbolConfiguration(cfg) ?? symbol
        let tinted = NSImage(size: configured.size, flipped: false) { drawRect in
            configured.draw(in: drawRect)
            NSColor.white.set()
            drawRect.fill(using: .sourceAtop)
            return true
        }
        let imgSize = tinted.size
        let targetW = s * 0.54
        let scale = targetW / max(imgSize.width, 1)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = NSRect(x: (s - drawW) / 2, y: (s - drawH) / 2, width: drawW, height: drawH)
        tinted.draw(in: drawRect)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func appendBE32(_ data: inout Data, _ value: UInt32) {
    var v = value.bigEndian
    withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
}

let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512)
]

var body = Data()
for (tag, px) in chunks {
    let png = renderIcon(size: px)
    body.append(tag.data(using: .ascii)!)
    appendBE32(&body, UInt32(png.count + 8))
    body.append(png)
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
appendBE32(&icns, UInt32(body.count + 8))
icns.append(body)
try icns.write(to: URL(fileURLWithPath: outIcns))
EOF

swift -module-cache-path "$MODULE_CACHE" "$BUILD_DIR/make_icon.swift" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR" "$BUILD_DIR/make_icon.swift"

echo "==> Compiling Swift sources..."
swiftc \
  -O \
  -parse-as-library \
  -module-cache-path "$MODULE_CACHE" \
  -target arm64-apple-macosx13.0 \
  -framework SwiftUI \
  -framework AppKit \
  -framework UniformTypeIdentifiers \
  -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
  "$ROOT_DIR/Sources/"*.swift

cp "$ROOT_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "==> Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Build succeeded: $APP_BUNDLE"
