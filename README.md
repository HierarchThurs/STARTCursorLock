<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/logo-dark.svg">
  <img src=".github/assets/logo-light.svg" width="72" alt="STARTCursorLock">
</picture>

# STARTCursorLock

在 macOS 上将鼠标限制在腾讯 START 云游戏画面内的菜单栏工具

[![构建与发布](https://img.shields.io/github/actions/workflow/status/HierarchThurs/STARTCursorLock/release.yml?branch=main&label=%E6%9E%84%E5%BB%BA)](https://github.com/HierarchThurs/STARTCursorLock/actions/workflows/release.yml)
[![最新版本](https://img.shields.io/github/v/release/HierarchThurs/STARTCursorLock?label=%E7%89%88%E6%9C%AC)](https://github.com/HierarchThurs/STARTCursorLock/releases/latest)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black)](#系统要求)
[![MIT](https://img.shields.io/github/license/HierarchThurs/STARTCursorLock?label=%E8%AE%B8%E5%8F%AF%E8%AF%81)](LICENSE)

</div>

START 云游戏的画面通常为 16:9。在 16:10 或带刘海的显示器上全屏时，鼠标会滑入画面外的黑边，连接多台显示器时还会移出游戏。STARTCursorLock 自动识别游戏画面的实际范围，并将鼠标限制在其中。

## 功能

- **自动启停**：仅在 START 游戏全屏且位于前台时限制鼠标，切换应用、退出全屏、锁屏或睡眠时立即放行。
- **贴合画面**：默认按 16:9 计算画面范围，支持自定义比例和四边微调，适配多显示器与不同缩放倍率。
- **不影响操作**：只修正越界的坐标，不改变鼠标灵敏度，不拦截点击和滚轮。
- **兼容 START 菜单**：展开侧栏或悬停菜单图标时自动放行，也可设为始终限制。
- **随时可解除**：提供全局快捷键，并保留 START 的 <kbd>Control</kbd> + <kbd>Command</kbd> 解锁方式。

## 系统要求

- macOS 13 或更高版本
- Apple 芯片
- 腾讯 START 云游戏 macOS 客户端

## 安装

1. 从 [Releases](https://github.com/HierarchThurs/STARTCursorLock/releases/latest) 下载 `.dmg` 或 `.zip`，将 STARTCursorLock 拖入「应用程序」文件夹。
2. 打开应用。安装包未经 Apple 公证，首次打开会被系统阻止，请前往「系统设置 → 隐私与安全性」，点按「仍要打开」。
3. 在应用的设置窗口中点按「申请权限…」，并在系统设置的「辅助功能」中打开 STARTCursorLock。点按「检测」可确认授权结果。

> [!NOTE]
> 若系统设置中已打开开关，但检测结果仍为未授权，请从列表中移除 STARTCursorLock 后重新申请。

## 使用

应用运行后仅显示菜单栏图标。进入 START 游戏并切换至全屏，限制自动生效。

菜单栏图标被刘海或其他图标遮挡时，再次打开应用即可显示设置窗口。

### 快捷键

| 默认快捷键 | 操作 |
| --- | --- |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>L</kbd> | 暂停或恢复限制 |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>U</kbd> | 紧急解除，需手动恢复 |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>Q</kbd> | 退出应用 |

快捷键可在设置中修改。使用 START 的 <kbd>Control</kbd> + <kbd>Command</kbd> 解锁后，点击游戏画面即可恢复限制。

### 设置

| 设置 | 默认值 | 说明 |
| --- | --- | --- |
| 打开 START 菜单时 | 自动放行 | 设为「始终限制」后，展开侧栏时不放行，并在画面上方提示暂停快捷键 |
| 悬停图标多久后放行 | 3 秒 | 鼠标在 START 菜单图标上持续停留的时间，可设 0 至 60 秒 |
| 画面比例 | 16:9 | 游戏画面的宽高比 |
| 边界微调 | 0 | 四边分别调整 −200 至 200 点，正数向内收，负数向外扩 |
| 显示限制区域边框 | 关闭 | 橙色表示限制中，青色表示已放行 |
| 调试模式 | 关闭 | 在画面上方显示窗口、显示器、限制区域和鼠标坐标 |
| 记录日志 | 关闭 | 用于排查问题，大小上限默认为 10 MB |

## 权限与隐私

STARTCursorLock 仅需要**辅助功能**权限，用于识别游戏窗口和修正鼠标坐标，不需要屏幕录制或输入监控权限。

- 不读取游戏画面，不记录键盘输入。
- 不修改或注入 START 客户端，不要求关闭系统完整性保护。
- 不发起网络请求，不包含遥测。日志仅保存在本机，由用户自行导出。

## 工作原理

1. **识别画面**：通过辅助功能接口读取 START 窗口的位置和控件类型，区分游戏画面、侧栏与弹窗，再按宽高比计算画面范围。
2. **限制鼠标**：在系统向应用分发鼠标事件之前进行拦截，将越界坐标修正到画面边缘，保留原始位移量。
3. **自动放行**：窗口状态无法确认或主线程停止响应时，限制自动失效，避免鼠标被困。

识别依赖 START 客户端的窗口结构，客户端更新后可能需要适配。由远程控制软件注入的鼠标移动不受限制。

## 从源码构建

需要 Xcode 26 或更高版本。

```bash
git clone https://github.com/HierarchThurs/STARTCursorLock.git
cd STARTCursorLock
open STARTCursorLock.xcodeproj
```

运行单元测试：

```bash
swift test --package-path CursorLockKit
```

### 项目结构

```text
STARTCursorLock/          应用
├── App/                  生命周期、菜单栏与限制流程
├── Models/               设置、运行状态与快捷键
├── Services/             窗口识别、事件拦截、权限与诊断
├── Support/              系统类型扩展
├── Views/                设置页面与画面边框
└── Resources/            应用图标
CursorLockKit/            与界面无关的核心逻辑及单元测试
```

## 反馈问题

请先在「设置 → 日志」中开启记录，重现问题后导出日志，再提交 [Issue](https://github.com/HierarchThurs/STARTCursorLock/issues) 并附上日志文件。日志包含电脑型号、系统版本、显示器与鼠标参数，以及同时拦截鼠标的程序名称，不含账号信息和键盘输入。

更新内容见[更新日志](CHANGELOG.md)。

## 声明

本项目为第三方开源工具，与腾讯公司无关联，亦未获其授权或认可。START 及相关标识归其权利人所有。

## 许可证

[MIT](LICENSE)
