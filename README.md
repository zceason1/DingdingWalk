# DingdingWalk

English | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="assets/icons/AppIcon-1024.png" alt="DingdingWalk icon" width="128" height="128">
</p>

<p align="center">
  <strong>A quiet macOS menu bar break reminder.</strong><br>
  Long-sitting reminder · Real break confirmation · Workday-aware scheduling
</p>

<p align="center">
  <a href="https://github.com/zceason1/DingdingWalk/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/zceason1/DingdingWalk?include_prereleases&label=release"></a>
  <img alt="macOS" src="https://img.shields.io/badge/macOS-12%2B-blue">
  <img alt="Architecture" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-supported-brightgreen">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-GPLv3-blue"></a>
</p>

<p align="center">
  <a href="https://github.com/zceason1/DingdingWalk/releases">Download Latest Version</a>
  ·
  <a href="PRIVACY.md">Privacy</a>
  ·
  <a href="https://github.com/zceason1/DingdingWalk/issues">Feedback</a>
</p>

> For end users: download the `.dmg` installer from [Releases](https://github.com/zceason1/DingdingWalk/releases). Do not use GitHub's auto-generated `Source code` archives unless you want to build from source.

---

## Features

| Feature | Description |
| --- | --- |
| Menu bar countdown | Shows the next reminder quietly in the macOS menu bar. |
| Break reminder | Displays a reminder window when it is time to move. |
| Snooze support | Lets you delay a reminder when you are in the middle of something. |
| Real break confirmation | Uses local idle time to help confirm that you actually left the computer. |
| Workday rules | Supports workdays, work hours, lunch breaks, quiet hours, holidays, and makeup workdays. |
| China holiday data | Can refresh public holiday data and cache it locally. |
| Multi-display support | Lets reminders follow the active display or use a fixed display. |
| Local statistics | Tracks reminders, completed breaks, stand duration, and response rate locally. |
| Phone push (optional) | Optionally mirrors reminders to your phone via [ntfy](https://ntfy.sh); off by default, editable channel, QR pairing. |
| Universal build | Supports both Apple Silicon and Intel Mac. |

## Install

### Option 1: Download

Go to the [Releases](https://github.com/zceason1/DingdingWalk/releases) page and download the `.dmg` file that matches your Mac.

Choose the file for your Mac:

| File | Device |
| --- | --- |
| `DingdingWalk-v1.2.1-arm64.dmg` | Apple Silicon Mac, such as M1/M2/M3/M4 |
| `DingdingWalk-v1.2.1-x86_64.dmg` | Intel Mac |

Open the `.dmg`, then move `DingdingWalk.app` to Applications or open it directly.

> The current public build uses ad-hoc signing. On first launch, macOS may show an "unidentified developer" warning. Open System Settings -> Privacy & Security and choose to allow the app.

### Option 2: Build From Source

Requirements:

- macOS 12.0 or later.
- Xcode Command Line Tools.
- Python 3 with Pillow for generating the app icon.

Install build dependencies:

```bash
python3 -m pip install Pillow
```

Build:

```bash
git clone git@github.com:zceason1/DingdingWalk.git
cd DingdingWalk
./build.sh
```

The build script creates:

```text
build/DingdingWalk.app
```

Run:

```bash
open build/DingdingWalk.app
```

## System Requirements

- macOS 12.0 or later.
- Apple Silicon and Intel Mac are both supported.

## Start At Login

After building or downloading the app, you can register it as a LaunchAgent:

```bash
./install_autostart.sh
```

This writes:

```text
~/Library/LaunchAgents/com.user.dingding-walk.plist
```

Disable start at login:

```bash
launchctl unload ~/Library/LaunchAgents/com.user.dingding-walk.plist
rm ~/Library/LaunchAgents/com.user.dingding-walk.plist
```

## Verify Universal Build

```bash
./Tests/BuildUniversalBinaryTests.sh
```

Expected result:

```text
BuildUniversalBinaryTests passed
```

## Privacy

DingdingWalk stores settings and statistics locally on your Mac. It does not include analytics and does not send your usage statistics to a server.

See [PRIVACY.md](PRIVACY.md).

## Notes

- This project is not affiliated with DingTalk or Alibaba DingTalk.
- DingdingWalk is not a medical product. It is a local reminder tool intended to help reduce long uninterrupted sitting sessions.

## Credits

- China holiday and makeup workday refresh uses public data from [NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn), fetched through jsDelivr and GitHub raw endpoints and cached locally.
- Optional phone push is powered by [ntfy](https://ntfy.sh) ([binwiederhier/ntfy](https://github.com/binwiederhier/ntfy)), a simple open-source pub-sub notification service.

## Feedback

Bug reports and suggestions are welcome in [Issues](https://github.com/zceason1/DingdingWalk/issues).

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).
