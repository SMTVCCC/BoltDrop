#!/bin/zsh
# 构建 BoltDrop.app
#   ./build.sh             只构建到 build/BoltDrop.app
#   ./build.sh --install   构建并安装到 /Applications，然后启动
#   ./build.sh --zip       构建并打包 build/BoltDrop.zip（用于 GitHub Release）
#   ./build.sh --docs      构建并重新生成 docs/ 里 README 用的示意图和动画
# 可选环境变量：UNIVERSAL=1 同时编译 arm64 + x86_64
set -e
cd "$(dirname "$0")"
NAME=BoltDrop
APP="build/$NAME.app"
VERSION=1.1.0
MIN_OS=13.0
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 某些 Command Line Tools 的 SDK 缺少 CarbonCore/MacErrors.h，导致无法 import AppKit。
# 遇到这种情况就克隆一份 SDK（APFS 克隆，几乎不占空间）并补上该头文件。
SYS_SDK="$(xcrun --show-sdk-path)"
HDR=System/Library/Frameworks/CoreServices.framework/Frameworks/CarbonCore.framework/Headers
if [[ -f "$SYS_SDK/$HDR/MacErrors.h" ]]; then
  SDK="$SYS_SDK"
else
  echo "注意：系统 SDK 缺少 MacErrors.h，使用打过补丁的 SDK 副本"
  SDK="$PWD/.sdk/$(basename "$(readlink -f "$SYS_SDK")")"
  if [[ ! -d "$SDK" ]]; then
    mkdir -p .sdk && cp -Rc "$(readlink -f "$SYS_SDK")" "$SDK"
    cp Tools/MacErrors.h "$SDK/$HDR/MacErrors.h"
  fi
fi
SWIFTC=(swiftc -sdk "$SDK" -module-cache-path "$PWD/.modcache" -O -swift-version 5)

# 应用图标（与菜单栏图标共用 Sources/Glyph.swift）
ICONSET=build/AppIcon.iconset
mkdir -p $ICONSET
"${SWIFTC[@]}" Tools/IconTool/main.swift Sources/Glyph.swift -o build/IconTool
for sz in 16 32 128 256 512; do
  build/IconTool $ICONSET/icon_${sz}x${sz}.png $sz
  build/IconTool $ICONSET/icon_${sz}x${sz}@2x.png $((sz * 2))
done
iconutil -c icns $ICONSET -o "$APP/Contents/Resources/AppIcon.icns"

# 程序
SRCS=(Sources/main.swift Sources/Glyph.swift)
if [[ "$UNIVERSAL" == "1" ]]; then
  "${SWIFTC[@]}" -target arm64-apple-macos$MIN_OS $SRCS -o build/$NAME-arm64
  "${SWIFTC[@]}" -target x86_64-apple-macos$MIN_OS $SRCS -o build/$NAME-x86_64
  lipo -create build/$NAME-arm64 build/$NAME-x86_64 -output "$APP/Contents/MacOS/$NAME"
else
  "${SWIFTC[@]}" -target $(uname -m)-apple-macos$MIN_OS $SRCS -o "$APP/Contents/MacOS/$NAME"
fi

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>app.boltdrop.BoltDrop</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
EOF

codesign --force --deep --sign - "$APP"
echo "已构建 $APP"

case "$1" in
  --install)
    pkill -x $NAME 2>/dev/null || true
    rm -rf "/Applications/$NAME.app"
    cp -R "$APP" /Applications/
    open "/Applications/$NAME.app"
    echo "已安装并启动 /Applications/$NAME.app"
    ;;
  --zip)
    ditto -c -k --keepParent "$APP" "build/$NAME.zip"
    echo "已打包 build/$NAME.zip"
    ;;
  --docs)
    "${SWIFTC[@]}" Tools/DocsTool/main.swift Sources/Glyph.swift -o build/DocsTool
    build/DocsTool docs
    ;;
esac
