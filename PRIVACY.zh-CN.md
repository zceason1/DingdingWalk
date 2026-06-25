# 隐私说明

[English](PRIVACY.md) | 简体中文

DingdingWalk 是一个本地 macOS 菜单栏应用，不需要用户账号，不包含分析 SDK，也没有后端服务。

## 本地存储的数据

DingdingWalk 使用 macOS `UserDefaults` 保存应用设置。

每日统计数据保存在本地：

```text
~/Library/Application Support/DingdingWalk/stats.json
```

从公开远程数据源刷新到的节假日数据会缓存在本地：

```text
~/Library/Application Support/DingdingWalk/Holidays/
```

## 空闲检测

DingdingWalk 使用 macOS CoreGraphics API 读取最近系统输入事件过去了多久，例如鼠标移动、鼠标点击、键盘事件和滚轮事件。

这些信息只用于估算你是否已经离开电脑足够久，从而判断一次休息是否完成。应用不会读取输入内容、按键内容、鼠标坐标、文档、浏览记录、屏幕截图或其他应用内容。

## 网络访问

DingdingWalk 可能会在刷新中国节假日和调休工作日数据时访问网络。

当前公开数据源：

```text
https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/
https://fastly.jsdelivr.net/gh/NateScarlet/holiday-cn@master/
https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/
```

如果刷新失败，DingdingWalk 会在可用时继续使用内置或已缓存的节假日数据。

## 手机推送（ntfy，可选，默认关闭）

DingdingWalk 提供可选的「手机推送」功能，基于开源推送服务 [ntfy](https://ntfy.sh)。该功能**默认关闭**；关闭时不会发送任何相关网络请求。

开启后：

- 应用会为你随机生成一个专属频道名（topic），并默认连接官方服务器 `https://ntfy.sh`，你也可以在高级设置里改为自托管服务器。
- 每次提醒触发时，应用会向 `{服务器}/{你的频道}` 发送一条 HTTP 请求，**提醒文案会经过该服务器中转**后推送到你订阅了该频道的手机。
- 频道名即访问凭证，请勿公开分享。

如果你介意提醒内容经过第三方服务器，可以保持该功能关闭，或在高级设置中改用自己的自托管 ntfy 服务器。

## 通知

DingdingWalk 会请求 macOS 通知权限，用于显示休息提醒。

通知动作可能包含开始休息和稍后提醒等选择。这些选择只在本地应用内处理。

## 数据共享

DingdingWalk 不会把本地统计、设置、通知操作或空闲状态发送给项目作者。

项目不包含分析 SDK。

## 删除本地数据

删除本地统计和缓存的节假日数据：

```bash
rm -rf ~/Library/Application\ Support/DingdingWalk
```

删除可选的开机自启动 LaunchAgent：

```bash
launchctl unload ~/Library/LaunchAgents/com.user.dingding-walk.plist 2>/dev/null || true
rm -f ~/Library/LaunchAgents/com.user.dingding-walk.plist
```

## 医疗免责声明

DingdingWalk 不是医疗设备，也不是医疗服务。它只提供本地提醒，用来帮助减少长时间连续久坐。
