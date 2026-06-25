#!/bin/bash
set -e

APP_NAME="DingdingWalk"
BUILD_DIR="$(dirname "$0")/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
ICON_SCRIPT="$(dirname "$0")/scripts/generate_app_icon.py"
ICON_FILE="$(dirname "$0")/assets/icons/AppIcon.icns"
MODULE_CACHE="$BUILD_DIR/ModuleCache"
ARCH_BUILD_DIR="$BUILD_DIR/arch"
MACOS_DEPLOYMENT_TARGET="12.0"

echo "🔨 正在编译 $APP_NAME..."

rm -rf "$APP_BUNDLE"
mkdir -p "$CONTENTS/MacOS"
mkdir -p "$CONTENTS/Resources"
mkdir -p "$MODULE_CACHE"
mkdir -p "$ARCH_BUILD_DIR"

echo "🎨 正在生成应用图标..."
python3 "$ICON_SCRIPT"

SRC="$(dirname "$0")/Sources"
SOURCES=(
    "$SRC/ChinaWorkdayCalendar.swift"
    "$SRC/ChinaHolidayDataStore.swift"
    "$SRC/NtfyPusher.swift"
    "$SRC/UITheme.swift"
    "$SRC/SettingsManager.swift"
    "$SRC/StatsManager.swift"
    "$SRC/BreakCycle.swift"
    "$SRC/IdleDetector.swift"
    "$SRC/MenuSettingsShortcut.swift"
    "$SRC/MenuStatusPresentation.swift"
    "$SRC/MenuRestActionPolicy.swift"
    "$SRC/TimerProgressPolicy.swift"
    "$SRC/HolidayRefreshPolicy.swift"
    "$SRC/DeveloperMenuPolicy.swift"
    "$SRC/ScreenLockBehavior.swift"
    "$SRC/ScreenLockResetPolicy.swift"
    "$SRC/BreakWindowPresentation.swift"
    "$SRC/SettingsChangePolicy.swift"
    "$SRC/SettingsExpansionPolicy.swift"
    "$SRC/TimerRhythmPreset.swift"
    "$SRC/WorkSchedule.swift"
    "$SRC/OnboardingSettingsDraft.swift"
    "$SRC/OnboardingWeekdaySelection.swift"
    "$SRC/ReminderLayout.swift"
    "$SRC/TimePopoverButton.swift"
    "$SRC/ReminderWindowController.swift"
    "$SRC/WorkRuleEditorWindowController.swift"
    "$SRC/SpecialDateOverrideEditorWindowController.swift"
    "$SRC/SettingsWindowController.swift"
    "$SRC/WelcomeWindowController.swift"
    "$SRC/StatsWindowController.swift"
    "$SRC/main.swift"
)

for arch in arm64 x86_64; do
    echo "🧱 正在编译 $arch..."
    swiftc \
        -module-cache-path "$MODULE_CACHE/$arch" \
        "${SOURCES[@]}" \
        -swift-version 5 \
        -o "$ARCH_BUILD_DIR/$APP_NAME-$arch" \
        -framework Cocoa \
        -framework UserNotifications \
        -framework CoreGraphics \
        -framework CoreImage \
        -target "$arch-apple-macosx$MACOS_DEPLOYMENT_TARGET"
done

lipo -create \
    "$ARCH_BUILD_DIR/$APP_NAME-arm64" \
    "$ARCH_BUILD_DIR/$APP_NAME-x86_64" \
    -output "$CONTENTS/MacOS/$APP_NAME"

cp "$(dirname "$0")/Info.plist" "$CONTENTS/Info.plist"
cp "$ICON_FILE" "$CONTENTS/Resources/AppIcon.icns"

# PkgInfo 让 Finder 正确识别为可执行 App
printf 'APPL????' > "$CONTENTS/PkgInfo"

# Ad-hoc 签名（绑定 Info.plist，否则 Gatekeeper 会拦截双击启动）
codesign --force --deep --sign - "$APP_BUNDLE" > /dev/null 2>&1
echo "🔏 签名完成"

echo "✅ 编译完成: $APP_BUNDLE"
echo ""
echo "运行方式："
echo "  open \"$APP_BUNDLE\""
echo ""
read -p "是否立即运行？[Y/n] " yn
if [[ "$yn" != "n" && "$yn" != "N" ]]; then
    # 结束旧进程
    pkill -f "$APP_NAME" 2>/dev/null || true
    sleep 0.5
    open "$APP_BUNDLE"
    echo "🚀 已启动，查看菜单栏右上角的 🚶 图标"
fi
