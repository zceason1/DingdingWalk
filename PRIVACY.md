# Privacy Policy

English | [简体中文](PRIVACY.zh-CN.md)

DingdingWalk is a local macOS menu bar app. It is designed to work without user accounts, analytics, or a backend service.

## Data Stored Locally

DingdingWalk stores app settings using macOS `UserDefaults`.

Daily statistics are stored locally in:

```text
~/Library/Application Support/DingdingWalk/stats.json
```

Holiday data refreshed from remote public sources is cached locally in:

```text
~/Library/Application Support/DingdingWalk/Holidays/
```

## Idle Detection

DingdingWalk uses macOS CoreGraphics APIs to read the elapsed time since recent system input events, such as mouse movement, mouse clicks, keyboard events, and scroll wheel events.

The app uses this only to estimate whether you have been away from the computer long enough to count a break. It does not read typed text, key contents, mouse coordinates, documents, browser history, screenshots, or application contents.

## Network Access

DingdingWalk may access the network when refreshing China holiday and makeup-workday data.

Current public data sources:

```text
https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/
https://fastly.jsdelivr.net/gh/NateScarlet/holiday-cn@master/
https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/
```

If the refresh fails, DingdingWalk continues using built-in or previously cached holiday data when available.

## Phone Push (ntfy, optional, off by default)

DingdingWalk offers an optional "Phone Push" feature built on the open-source push service [ntfy](https://ntfy.sh). This feature is **off by default**; while it is off, no related network requests are sent.

When enabled:

- The app generates a random, hard-to-guess channel name (topic) for you and connects to the official `https://ntfy.sh` server by default. You can switch to a self-hosted server in advanced settings.
- Each time a reminder fires, the app sends an HTTP request to `{server}/{your-topic}`. **The reminder text is relayed through that server** and pushed to any phone subscribed to your topic.
- The topic name acts as the access credential — do not share it publicly.

If you would rather your reminder text not pass through a third-party server, keep this feature off or point it at your own self-hosted ntfy server in advanced settings.

## Notifications

DingdingWalk requests macOS notification permission so it can show break reminders.

Notification actions may include rest and snooze choices. These choices are processed locally by the app.

## Data Sharing

DingdingWalk does not send local statistics, settings, notification actions, or idle status to the project owner.

No analytics SDK is included.

## Removing Local Data

To remove locally stored statistics and cached holiday data:

```bash
rm -rf ~/Library/Application\ Support/DingdingWalk
```

To remove the optional LaunchAgent used for start at login:

```bash
launchctl unload ~/Library/LaunchAgents/com.user.dingding-walk.plist 2>/dev/null || true
rm -f ~/Library/LaunchAgents/com.user.dingding-walk.plist
```

## Medical Disclaimer

DingdingWalk is not a medical device or medical service. It only provides reminders intended to help reduce long uninterrupted sitting sessions.
