# display-toggle

[English](README.md) | 中文

在 macOS 上软断开外接显示器，让系统以为线已经拔掉；之后可以再连回来。两个入口共用同一个核心：

- **Display Toggle.app**：菜单栏图标，菜单里每个显示器一个开关。
- **`dispctl`**：命令行里做同样的事，程序打包在应用里。

像 HKC T2752Q 这类显示器待机时热插拔信号仍然为高，按显示器电源键后 macOS 里它还「连着」。核心通过 SkyLight 的私有接口 `CGSConfigureDisplayEnabled` 把它移除（BetterDisplay 用的也是这个接口）。

![Display Toggle](docs/screenshot.png)

## 安装

1. 从[最新版本](https://github.com/KILLY000/display-toggle/releases/latest)下载 `Display-Toggle.zip` 并解压。
2. 把 `Display Toggle.app` 放进 `/Applications`。
3. 第一次打开会被 macOS 拦下：先双击一次，再到「系统设置 → 隐私与安全性」里点「仍要打开」（macOS 14 上右键点它选「打开」）。发布包是自签名、未公证的。
4. 想开机自动启动，在「系统设置 → 通用 → 登录项」里添加 `/Applications/Display Toggle.app`。

`dispctl` 在应用包里：`/Applications/Display Toggle.app/Contents/MacOS/dispctl`。想在终端里直接调用，把它软链接到 `PATH` 上的某个目录：

```sh
ln -sf "/Applications/Display Toggle.app/Contents/MacOS/dispctl" ~/.local/bin/dispctl
```

## 使用

菜单栏：点显示器图标（`display.2`）。每个显示器一行，带一个开关，主屏旁边有一颗小星星；点这一行就断开或重新连接。最后一个还连着的显示器开关是灰的。菜单跟随系统语言：中文系统显示中文，其他语言显示英文。

```sh
dispctl list          # 显示器从左到右编号，连着没连着都列
dispctl off 2         # 断开 2 号显示器
dispctl on 2          # 重新连接 2 号显示器；不带编号的 `dispctl on` 全部重新连接
```

- 显示器从左到右编为 1、2、3……。断开的显示器留着原来的编号，连着的显示器依次占用剩下的编号，所以 1 号屏不在时，「2 号屏」还是 2 号屏。
- 最后一个连着的显示器保持连接。
- 断开的显示器记在 `~/.local/state/dispctl/disabled`，每行 `<id> <number>`；应用和命令行读的是同一个文件。
- 改动在本次登录内有效；注销或重启后全部重新连接。

## 事务行为

- `CGCompleteDisplayConfiguration` 返回错误时，核心每 0.5 秒查一次显示器的真实状态（`CGDisplayIsActive`），最多查 3 秒；显示器到了要求的状态就当作完成。
- 启用失败时先查状态，然后最多再重试两次完整事务，间隔 0.5 秒。每次尝试都从头走一遍 `CGBeginDisplayConfiguration` → `CGSConfigureDisplayEnabled` → `CGCompleteDisplayConfiguration`。显示器如果在睡眠，核心用 `IOPMAssertionDeclareUserActivity` 唤醒它，等睡眠状态消失再重试。
- 事务失败时报告 `CGError` 的数值和名称，以及显示器的 online、asleep、active 标志。
- 菜单栏应用在串行后台队列上执行每次切换，一次只做一个操作，两个事务之间至少隔 150 ms。操作进行中，那一行显示「正在启用…」或「正在断开…」，所有开关禁用。操作最终失败时弹出提示框。

## 目录结构

| 路径 | 作用 |
|------|------|
| `Sources/Core.swift` | 列出显示器、断开/重新连接、状态文件 |
| `Sources/cli/main.swift` | `dispctl` |
| `Sources/app/main.swift` | 菜单栏应用 |
| `scripts/bundle.sh` | 打出通用（arm64 + x86_64）签名应用包，内含 `dispctl` |
| `Resources/AppIcon.icns` | 应用图标资源 |
| `Resources/*.lproj/Localizable.strings` | 菜单栏应用界面文案（英文、简体中文） |
| `design/icon/` | 图标生成脚本（`icon.py`）、SVG 源文件和方案预览图 |
| `build.sh` | 用 `scripts/bundle.sh` 编译，装到 `/Applications`，链接 `dispctl` 并重启应用 |
| `.github/workflows/` | 自动编译和发布工作流 |

## 编译和安装

```sh
./build.sh
```

它用 `scripts/bundle.sh -` 编译（通用架构、临时签名、包内带 `dispctl`），原地替换 `/Applications/Display Toggle.app`，已登记的登录项路径不变；把 `~/.local/bin/dispctl` 链接到已安装应用里的 `dispctl`，然后重启应用。编译版本号是 1.1.0；`scripts/bundle.sh <identity|-> [version]` 把指定版本的签名应用打进 `build/`，不安装。

`scripts/screenshot.sh` 用 `scripts/demo.swift` 生成 `docs/screenshot.png`（中文）和 `docs/screenshot-en.png`（英文）：用虚构的显示器画出菜单栏图标和展开的菜单。

### 图标

`design/icon/icon.py` 画图标：菜单栏符号 `display.2` 的两个叠在一起的显示器，底板和 Window Strip 一样是深色，后面的屏幕白色，前面的屏幕压暗到中灰。它把 SVG 源文件写进 `design/icon/`，加 `--icns` 时再生成 `Resources/AppIcon.icns`（需要 `pip install cairosvg`）。16 和 32 像素用简化版：屏幕实心，前面的屏幕周围留一圈空隙。`design/icon/concepts.png` 对比了三种方案在完整、实际和放大后的尺寸下的样子。菜单栏图标是同一个系统符号 `display.2`，在 `Sources/app/main.swift` 里设置。

### 自动编译和发布

- `.github/workflows/build.yml`：每次推送和每个 PR，都在 macOS 上分别用 `Sources/cli/main.swift` 和 `Sources/app/main.swift` 编译 `Sources/Core.swift`。
- `.github/workflows/release.yml`：推送 `vX.Y.Z` 形式的 tag 时，用 `scripts/bundle.sh` 打出通用版应用，用 Secrets 里固定自签名证书（`MACOS_CERT_P12_BASE64`、`MACOS_CERT_P12_PASSWORD`）签名，以 `Display-Toggle.zip` 发布为 `vX.Y.Z` 版本。手动运行时只打包成运行产物，不发布。

## 恢复

如果某个显示器一直不回来，运行 `dispctl on` 或者用菜单重新连接。注销会重新连接所有显示器，包括状态文件里没有记录的。

私有接口可能在 macOS 更新后变化；大版本升级后重新编译并测试。

## 要求

macOS 13 或更高版本，以及 Xcode 命令行工具（`swiftc`）。在 M4 Mac mini、macOS 26 上测试过。

## 许可证

MIT