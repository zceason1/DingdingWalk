#!/bin/bash
# 将 DingdingWalk 加入开机自启动（通过 LaunchAgent）

APP_NAME="DingdingWalk"
APP_PATH="$(cd "$(dirname "$0")/build" && pwd)/$APP_NAME.app/Contents/MacOS/$APP_NAME"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$PLIST_DIR/com.user.dingding-walk.plist"

if [ ! -f "$APP_PATH" ]; then
    echo "❌ 找不到编译好的 App，请先运行 build.sh"
    exit 1
fi

mkdir -p "$PLIST_DIR"

cat > "$PLIST_PATH" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.user.dingding-walk</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_PATH</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
EOF

launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load "$PLIST_PATH"

echo "✅ 已设置开机自启动"
echo "   配置文件: $PLIST_PATH"
echo ""
echo "取消自启动: launchctl unload $PLIST_PATH && rm $PLIST_PATH"
