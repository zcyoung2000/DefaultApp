#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/build/Default App.app"
bin="$app/Contents/MacOS/DefaultApp"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

swift build -c release --package-path "$root" >/dev/null
cp "$root/.build/release/DefaultApp" "$bin"
rm -rf "$app/Contents/Resources/DefaultApp_DefaultApp.bundle"
rm -f "$app/Contents/Helpers/duti"

# --- Info.plist ---
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>默认应用</string>
    <key>CFBundleDisplayName</key>
    <string>默认应用</string>
    <key>CFBundleIdentifier</key>
    <string>local.henry.DefaultApp</string>
    <key>CFBundleVersion</key>
    <string>4</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.2</string>
    <key>CFBundleExecutable</key>
    <string>DefaultApp</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

# --- 图标：PNG -> iconset -> icns ---
iconset="$root/build/AppIcon.iconset"
rm -rf "$iconset"
mkdir -p "$iconset"

for spec in \
  "16 16" "16 32" "32 32" "32 64" "128 128" "128 256" "256 256" "256 512" "512 512" "512 1024"
do
  size="${spec%% *}"
  pixels="${spec##* }"
  if [ "$size" = "$pixels" ]; then
    name="icon_${size}x${size}.png"
  else
    name="icon_${size}x${size}@2x.png"
  fi
  sips -s format png -z "$pixels" "$pixels" "$root/Resources/AppIcon.png" \
    --out "$iconset/$name" >/dev/null
done

iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"

codesign --force --sign "${CODESIGN_IDENTITY:--}" "$app"
codesign --verify --deep --strict "$app"
echo "Built: $app"
