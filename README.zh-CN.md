# DingdingWalk

[English](README.md) | 简体中文

<p align="center">
  <img src="assets/icons/AppIcon-1024.png" alt="DingdingWalk 图标" width="128" height="128">
</p>

<p align="center">
  <strong>安静运行在 macOS 菜单栏里的久坐提醒工具。</strong><br>
  久坐提醒 · 真实休息确认 · 工作日智能规则
</p>

<p align="center">
  <a href="https://github.com/zceason1/DingdingWalk/releases"><img alt="最新版本" src="https://img.shields.io/github/v/release/zceason1/DingdingWalk?include_prereleases&label=release"></a>
  <img alt="macOS" src="https://img.shields.io/badge/macOS-12%2B-blue">
  <img alt="架构" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-supported-brightgreen">
  <a href="LICENSE"><img alt="许可证" src="https://img.shields.io/badge/license-GPLv3-blue"></a>
</p>

<p align="center">
  <a href="https://github.com/zceason1/DingdingWalk/releases">下载最新版本</a>
  ·
  <a href="PRIVACY.zh-CN.md">隐私说明</a>
  ·
  <a href="https://github.com/zceason1/DingdingWalk/issues">反馈问题</a>
</p>

> 普通用户请从 [Releases](https://github.com/zceason1/DingdingWalk/releases) 下载 `.dmg` 安装包。不要下载 GitHub 自动生成的 `Source code`，除非你想从源码构建。

---

## 功能特色

| 功能 | 说明 |
| --- | --- |
| 菜单栏倒计时 | 在 macOS 菜单栏安静显示下一次提醒时间。 |
| 休息提醒 | 到点后弹出提醒窗口，提示你站起来走走。 |
| 稍后提醒 | 正在忙时可以延后提醒。 |
| 真实休息确认 | 通过本机系统空闲时间辅助判断你是否真的离开电脑休息。 |
| 工作日规则 | 支持工作日、工作时段、午休、免打扰时段、节假日和调休工作日。 |
| 中国节假日数据 | 支持刷新公开节假日数据，并缓存在本地。 |
| 多屏支持 | 提醒窗口可跟随当前屏幕，也可以固定到指定屏幕。 |
| 本地统计 | 本地记录提醒次数、完成休息次数、站立时长和响应率。 |
| 手机推送（可选） | 可选通过 [ntfy](https://ntfy.sh) 把提醒同步推送到手机；默认关闭，频道可编辑，支持扫码配对。 |
| Universal 构建 | 同时支持 Apple Silicon 和 Intel Mac。 |

## 安装

### 方式一：下载

前往 [Releases](https://github.com/zceason1/DingdingWalk/releases) 页面，根据你的 Mac 芯片选择下载：

| 文件 | 适用设备 |
| --- | --- |
| `DingdingWalk-v1.2.1-arm64.dmg` | Apple Silicon Mac，M1/M2/M3/M4 等 |
| `DingdingWalk-v1.2.1-x86_64.dmg` | Intel Mac |

打开 `.dmg` 后，将 `DingdingWalk.app` 拖到 Applications/应用程序，或直接打开使用。

> 当前公开构建使用 ad-hoc 签名。首次打开时 macOS 可能提示“无法验证开发者”，请到 系统设置 -> 隐私与安全性 中选择允许打开。

### 方式二：从源码构建

要求：

- macOS 12.0 或更高版本。
- Xcode Command Line Tools。
- Python 3 和 Pillow，用于生成应用图标。

安装构建依赖：

```bash
python3 -m pip install Pillow
```

构建：

```bash
git clone git@github.com:zceason1/DingdingWalk.git
cd DingdingWalk
./build.sh
```

构建脚本会生成：

```text
build/DingdingWalk.app
```

运行：

```bash
open build/DingdingWalk.app
```

## 系统要求

- macOS 12.0 或更高版本。
- 支持 Apple Silicon 和 Intel Mac。

## 开机自启动

构建或下载 App 后，可以注册为 LaunchAgent：

```bash
./install_autostart.sh
```

脚本会写入：

```text
~/Library/LaunchAgents/com.user.dingding-walk.plist
```

取消开机自启动：

```bash
launchctl unload ~/Library/LaunchAgents/com.user.dingding-walk.plist
rm ~/Library/LaunchAgents/com.user.dingding-walk.plist
```

## 验证 Universal 构建

```bash
./Tests/BuildUniversalBinaryTests.sh
```

预期结果：

```text
BuildUniversalBinaryTests passed
```

## 隐私

DingdingWalk 的设置和统计数据保存在你的 Mac 本地。项目不包含统计 SDK，也不会把你的使用统计发送到服务器。

详见 [PRIVACY.zh-CN.md](PRIVACY.zh-CN.md)。

## 说明

- 本项目与钉钉或 DingTalk 没有关联。
- DingdingWalk 不是医疗产品，只是一个本地提醒工具，用来帮助减少长时间连续久坐。

## 致谢

- 中国节假日与调休数据刷新使用 [NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn) 提供的公开数据，通过 jsDelivr 和 GitHub raw 地址拉取，并缓存在本地。
- 可选的手机推送由 [ntfy](https://ntfy.sh)（[binwiederhier/ntfy](https://github.com/binwiederhier/ntfy)）提供支持，这是一个简单的开源发布/订阅通知服务。

## 反馈

遇到问题或有建议，欢迎在 [Issues](https://github.com/zceason1/DingdingWalk/issues) 中反馈。

## 许可证

GNU General Public License v3.0。详见 [LICENSE](LICENSE)，中文说明见 [LICENSE.zh-CN.md](LICENSE.zh-CN.md)。
