#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/build/Default App.app"
bin="$app/Contents/MacOS/DefaultApp"

duti="${DUTI_BINARY:-$(command -v duti || true)}"
if [[ ! -x "$duti" ]]; then
  echo '打包离线安装组件需要 duti，请先运行 brew install duti 或指定 DUTI_BINARY。' >&2
  exit 1
fi
duti="$(/usr/bin/readlink -f "$duti")"
"$duti" -V >/dev/null
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers"

swift build -c release --package-path "$root" >/dev/null
cp "$root/.build/release/DefaultApp" "$bin"
install -m 755 "$duti" "$app/Contents/Helpers/duti"
codesign --force --sign - "$app/Contents/Helpers/duti"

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
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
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

if [[ "$duti" == */Cellar/duti/*/bin/duti ]]; then
  version="$(basename "$(dirname "$(dirname "$duti")")")"
  plutil -insert DutiVersion -string "$version" "$app/Contents/Info.plist"
fi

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

codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/Helpers/duti" -V >/dev/null

echo "Built: $app"
