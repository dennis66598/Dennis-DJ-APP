# DJ Light Engine

一款开源的 macOS 应用：在 Mac 上自动识别 Rekordbox 并采集它的音频，本地实时分析音乐，再通过 ESP32 + WLED 把一条可寻址 LED 灯带变成随音乐风格变化的灯光。

**版本 2.0.0 · GENRE LIGHTING** · macOS 14+ · Apple Silicon · MIT 许可证

[English README](README.md)

> **验证状态一句话：** 77 项单元测试、模拟管线和离屏 UI 快照通过；2.0 的渲染与 DDP 输出**没有**在实体灯带、真实 WLED 控制器或真实 Rekordbox 音频上由维护者验证。详见 [docs/TESTING.md](docs/TESTING.md)。

![首次配置向导](docs/screenshots/setupWizard.png)

## 功能概览

- **自动监听 Rekordbox。** 监听 Rekordbox 的启动与退出，用 ScreenCaptureKit 只采集这一个应用的音频（或改用虚拟声卡回环输入，如 BlackHole），音频中断后自动重连。
- **全本地音乐分析。** 用 Apple Accelerate 做 FFT 频段、RMS/峰值、频谱通量、BPM 与节拍相位跟踪、段落检测（Ambient、Groove、Build、Drop、Break、Transition）。不联网、无遥测。
- **一套像素渲染引擎驱动灯带。** 8 个 Profile——Tech House、Reggaeton、Hip-Hop、Afrobeats、Amapiano、R&B、EDM/Pop 以及自定义 Profile——共用一套四状态机（IDLE / GROOVE / BUILD·BREAK / DROP·IMPACT）和一个渲染器。每个 Profile 有自己的调色板、运动、脉冲、追逐、尾迹和爆发方式。
- **用 DDP 驱动 WLED。** 每帧经 UDP 4048 发送；灯珠数量可配置（不写死 180），Wi-Fi 发送变慢时自动抽帧。
- **电源与视觉保护。** 主亮度硬上限 92%，按电源额定电流估算预算并在超预算时整帧缩放，爆发有冷却时间，R&B 与 Amapiano 不做闪光，界面始终提供一键熄灯。
- **首次配置向导。** 12 步向导：检查 macOS、说明音频权限、搜索或填入 WLED 地址、测试连接、选择灯带型号、配置像素数、颜色模式与顺序、最大亮度、运行灯带测试与音频测试。

![总览](docs/screenshots/dashboard.png)

## 界面页面

应用内界面目前为简体中文。

| 页面 | 内容 |
| --- | --- |
| 首次配置向导 | 12 步清单，设置页里可随时重新运行 |
| 总览 | 当前 Profile 与状态、灯带操作、Tech House 经典场景 |
| Genre Studio | 8 张风格卡片与 48 像素动态预览、Auto Lighting、自定义 Profile 编辑 |
| 灯光场景 | RED 1.0 手动场景与调色板编辑 |
| 音频分析 | 实时频谱、BPM、节拍相位、段落、手动 BPM 锁定 |
| WLED 设备 | 控制器地址、连接测试、灯带配置、电源预算 |
| 兼容性测试 | A–G 场景测试与环境诊断报告导出 |
| 设置 | 采集模式、Rekordbox Bundle ID、帧率、登录时启动、重新运行向导 |

更多截图：[Genre Studio](docs/screenshots/genreStudio.png) · [WLED 设备](docs/screenshots/device.png) · [设置](docs/screenshots/settings.png) · [音频分析](docs/screenshots/analysis.png) · [灯光场景](docs/screenshots/scenes.png) · [兼容性测试](docs/screenshots/diagnostics.png)

## 安装

### 下载 Release 安装包

从 [Releases](https://github.com/dennis66598/Dennis-DJ-APP/releases) 页面下载 DMG 或 ZIP，并校验：

```bash
shasum -a 256 -c SHA256SUMS.txt
```

打开 DMG，把 **DJ Light Engine** 拖进「应用程序」，然后启动。

**安装包只有 ad-hoc 签名，没有公证。** 首次打开时 macOS 可能拦截：在访达里右键（Control-点击）应用 → 选择「打开」→ 确认。不要全局关闭 Gatekeeper。因为没有 Developer ID 签名，每次重新构建或安装新版本后，macOS 可能要求重新授予「屏幕与系统音频录制」权限。

### 从源码构建

需要 macOS 14+，以及 Xcode 16+ 或带 Swift 6 的 Command Line Tools。

```bash
git clone https://github.com/dennis66598/Dennis-DJ-APP.git
cd Dennis-DJ-APP
make setup    # 检查工具链，不安装任何东西
make test     # 77 项测试，8 个套件
make app      # 生成 build/DJ Light Engine.app
make install  # 复制到 /Applications（不可写时用 ~/Applications）
```

其他目标：`make build`、`make snapshots`、`make soak`、`make probe WAV="..."`、`make package`（ZIP + DMG + 校验和）、`make clean`、`make clean-all`。

完整说明：[docs/INSTALLATION.md](docs/INSTALLATION.md)。

## 快速开始

1. 启动应用。全新配置下会先打开**首次配置向导**。
2. 按 12 步走完；没有硬件时，WLED 搜索、连接测试、灯带测试、音频测试都可以先跳过，之后在对应页面补做。
3. 打开 Rekordbox 播放音乐，灯带跟随音乐。

逐步说明：[docs/QUICK_START.md](docs/QUICK_START.md)。硬件、WLED、Rekordbox 各有独立指南：

- [docs/HARDWARE_SETUP.md](docs/HARDWARE_SETUP.md) — 灯带预设、接线检查、功率预算
- [docs/WLED_SETUP.md](docs/WLED_SETUP.md) — WLED 配置与 DDP
- [docs/REKORDBOX_SETUP.md](docs/REKORDBOX_SETUP.md) — 权限、采集状态、回环输入方案
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- [docs/SAFETY.md](docs/SAFETY.md) — 接灯带前先读

![Genre Studio](docs/screenshots/genreStudio.png)

## 硬件与运行要求

- macOS 14 Sonoma 及以上；预编译安装包仅支持 **arm64（Apple Silicon）**。
- 同一局域网内运行 **WLED**（建议 0.13 及以上）的 ESP32 或 ESP8266 控制器。
- 可寻址 LED 灯带：参考目标是 WS2815（12 V）；WS2812B、WS2811、SK6812（5 V）作为预设可选。参考配置为 3 米 WS2815、每米 60 颗、共 180 像素。
- 用于音频采集的 Rekordbox 6/7（默认 Bundle ID `com.pioneerdj.rekordboxdj`，可在设置页修改；以实际安装为准）。回环输入为可选项，需要自行安装虚拟声卡（如 BlackHole）。

本应用不包含、不安装、也不修改 WLED 固件、Rekordbox 或任何音频驱动。

## 隐私

- 没有遥测、统计或账号；除你填写的局域网 WLED 控制器和本地 mDNS 发现外没有任何网络请求。
- 音频只在 Mac 内存中分析，不写入磁盘、不上传。
- 配置、日志、报告只保存在 `~/Library/Application Support/DJLightEngine/`。可用 `DJLE_CONFIG_DIR` 改到其他目录。
- 仓库里只有源码、测试、文档和应用自己渲染的界面快照；没有配置文件、日志、个人曲目数据或真实硬件标识。

详见 [SECURITY.md](SECURITY.md)。

## 测试与未验证项

| 层次 | 状态 |
| --- | --- |
| 单元测试 77 项 / 8 套件（配置兼容、DSP、节拍跟踪、段落、电源与 DDP、20 项风格测试、9 项向导测试） | 本机**通过**（macOS 27.2.1 arm64，Swift 6.4.2） |
| 向导 + 7 个页面的离屏 UI 快照 | 本机**通过** |
| 模拟长稳 Soak（`DJLightEngineSoak`，合成音频，180→240→300 像素） | 不需要硬件即可运行；30 分钟工程记录见 [docs/TESTING.md](docs/TESTING.md) |
| 离线 WAV 探测（`DJLightEngineMusicProbe`） | 工具随仓库提供；此前用 2 首 Demo Track × 8 Profile 运行，不是每个风格两首的曲库 |
| 实体 ESP32 + WLED + WS2815 + DDP | **未验证** |
| 2.0 构建的 Rekordbox 实时采集端到端 | **未验证** |
| Developer ID 签名与公证 | **未做**（仅 ad-hoc 签名） |

CI（GitHub Actions，`macos-15` runner）在每次推送时执行构建、单元测试、打包 `.app` 和快照冒烟测试。模拟测试不会被写成真实硬件结果；完整区分见 [docs/TESTING.md](docs/TESTING.md)，2.0.0 变更见 [CHANGELOG.md](CHANGELOG.md)。

## 目录结构

```
Dennis-DJ-APP/
├─ Package.swift              SwiftPM 清单（无第三方依赖）
├─ Sources/
│  ├─ DJLightEngineCore/      分析、风格 Profile、渲染器、限流、DDP、配置、向导规则
│  ├─ DJLightEngineApp/       macOS 应用：AppModel、Services（采集、WLED、DDP）、Views
│  ├─ DJLightEngineSoak/      CLI：模拟长稳测试
│  └─ DJLightEngineMusicProbe/CLI：离线 WAV 探测
├─ Tests/DJLightEngineCoreTests/  77 项 Swift Testing 测试
├─ scripts/                   bootstrap、build、install、clean、run_tests、package_dmg
├─ docs/                      安装、快速开始、硬件、WLED、Rekordbox、排障、安全、架构、测试 + screenshots/
├─ .github/                   CI、Release 工作流、Issue 模板、PR 模板
├─ Makefile  LICENSE  CHANGELOG.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md  THIRD_PARTY_NOTICES.md
└─ README.md  README_CN.md
```

架构说明：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 许可证

[MIT](LICENSE) © 2026 dennis66598 and DJ Light Engine contributors。

为什么选 MIT 而不是 Apache-2.0：

| | MIT | Apache-2.0 |
| --- | --- | --- |
| 授予权利 | 使用、修改、再分发、再许可、出售 | 相同 |
| 声明要求 | 保留版权与许可证文本 | 保留许可证、NOTICE（如有），并声明所做修改 |
| 专利授权 | 没有明示专利授权 | 贡献者给予明示专利许可 |
| 商标 | 不涉及 | 明确不授予商标权 |
| 篇幅与适用 | 极短、宽松 | 较长，含贡献与终止条款 |

选择 MIT 是为了让项目尽量简单地被复用（包括把小段代码拷进其他应用）。它不提供明示的专利授权，也没有明示的商标规则；项目名称和标志不视为授权使用的商标。如果组织需要明确的专利授权或贡献者许可协议流程，通常应选 Apache-2.0；Fork 可以在保留原 MIT 声明的前提下改用 Apache-2.0。

第三方组件：无捆绑依赖。使用 macOS SDK 自带的 Apple 框架；WLED、Rekordbox、BlackHole 是独立软件，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 限制与已知缺口

- **尚无真实硬件验证**（见上表）。首次接真机请当作实验性步骤。
- **界面语言**本版本只有简体中文。
- **曲库覆盖**：离线探测仅用 2 首 Demo Track，不是每个风格两首代表曲目。
- **不预测音乐**：段落检测只对已经播放出来的变化做反应，不读取 Rekordbox 波形或 Cue 点。
- **RGBW 灯带**按 3 通道 RGB 驱动，W 通道不启用。
- **不支持 DMX、摇头灯、激光或多分区灯具**——项目只面向 WLED 上的一条可寻址灯带。
- **Intel Mac** 没有预编译包，从源码构建也未测试。
- **安装包未公证**，首次启动需要右键 → 打开。

## 参与贡献

欢迎提交 Issue 和 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。不要在提交或 Issue 中写入真实 IP、Wi-Fi 名称、令牌、配置文件或日志。
