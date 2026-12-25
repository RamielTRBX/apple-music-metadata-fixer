<div align="center">

<img src="docs/app-icon.png" width="136" alt="Apple Music 音乐信息订正 图标" />

# Apple Music 音乐信息订正

**面向 macOS 的轻量原生 Apple Music 曲目元数据智能核对与订正工具**  
全新 **Material Design 3 × 原生高斯模糊** 界面 · 多区官方曲库校验 · 零第三方依赖

[![Release](https://img.shields.io/badge/Release-v2.0.0-0B57D0?style=flat-square)](https://github.com/RamielTRBX/apple-music-metadata-fixer/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B%20Sonoma-1F1F1F?style=flat-square&logo=apple&logoColor=white)](#系统要求)
[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B%20%7C%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white)](#从源码构建)
[![Design](https://img.shields.io/badge/Design-Material%20Design%203-4285F4?style=flat-square&logo=materialdesign&logoColor=white)](#界面预览)
[![License: MIT](https://img.shields.io/badge/License-MIT-146C2E?style=flat-square)](LICENSE)

[界面预览](#界面预览) · [核心亮点](#核心亮点) · [安装与上手](#安装与上手) · [快捷键](#快捷键) · [匹配与安全原则](#匹配与安全原则) · [从源码构建](#从源码构建)

</div>

---

> 本项目为独立开源工具，与 Apple Inc. 无隶属关系。“Apple Music”仅用于说明兼容的应用程序。

## 界面预览

<div align="center">
  <img src="docs/preview-dark.png" width="880" alt="Apple Music 音乐信息订正 v2.0.0 Material Design 3 界面预览" />
  <br />
  <sub>Material Design 3 桌面工作台 · 原生毛玻璃侧栏 · Expressive Split Button · 分段式圆角列表</sub>
</div>

## 核心亮点

### 1. 纯正 Material Design 3 × 原生高斯模糊体验
- **M3 Expressive 桌面架构**：左侧可折叠 Navigation Rail（滑动高亮胶囊指示器 + 数量徽标）搭配右侧磨砂玻璃工作面板，支持**跟随系统 / 浅色 / 深色**三态外观一键切换。
- **原生交互与物理弹簧动效**：采用 M3 物理弹簧动效（Spatial & Effects Springs）、右上角双段式 **Expressive Split Button**（原生 `NSMenu` 下拉整合全部扫描范围与写入模式）、分段式圆角列表、波浪线性进度条、悬浮模糊批量确认栏与 Snackbar 实时反馈。
- **克制极简、零冗余入口**：常用扫描、筛选、批量确认与单曲还原路径清晰直达，无弹窗轰炸、无广告、零第三方依赖（纯 SwiftPM 原生编译）。

### 2. 五种扫描范围 + 一键「套用整专」
| 方式 | 适用场景 | 入口 |
| --- | --- | --- |
| **检查新增** | 日常增量核对最近新入库歌曲 | 右上角 `检查新增` 或 `⌘R` |
| **选择专辑核对** | 极速检索资料库专辑名、艺人或曲名，多选历史专辑 | `检查新增 ▾` 下拉 / 顶部搜索栏 / `⌘K` |
| **核对“音乐”选中项** | 直接核对 Apple Music 中高亮选中的本地或流媒体曲目 | `检查新增 ▾` 下拉 |
| **拖放文件或文件夹** | 拖入本地音频文件或专辑目录定向核对（流媒体自动回退选中项） | 拖放至窗口任意位置 |
| **全库 / 深度扫描** | 覆盖全部历史曲目，随时点击**停止**并保留已匹配结果 | `检查新增 ▾` 下拉 |

- **一键「套用整专 (N首)」**：在候选弹窗中选中任意正确专辑的候选项，可一键拉取该专辑完整官方曲目表，按碟号、曲序与时长一次性匹配整张专辑并送入待确认列表。
- **多艺人合辑与多碟大盒装自动识别**：遇到原声带、合辑（≥3 艺人或 `Various Artists / 群星`）及多碟盒装时，自动以专辑名检索并补全最多 200 首官方曲目表。

### 3. 多区曲库校验、封面感知哈希与容错写入
- **四区官方元数据核对**：智能调度日本区（`jp`）、中国区（`cn`）、香港区（`hk`）与美区（`us`）Apple 官方曲库，带请求缓存与 HTTP 429 指数退避重试。
- **专辑封面 dHash 防错配**：按专辑单次去重提取本地内嵌封面，与在线候选专辑封面做感知哈希比对，拒绝封面明显不符的同名异专版本。
- **云端 / 只读曲目 `-50` 写入容错**：主元数据字段与 `sort*` 排序字段隔离写入并逐曲捕获只读错误，单首受限曲目不会影响整批更新。
- **先核对再修改 & 双重回滚**：默认开启**先核对再修改**（可在 `检查新增 ▾` 菜单随时切换为自动写入）；每次写入前自动备份原始标题、专辑、艺人及全部 `sort*` 排序字段，支持顶栏**撤销上次**整批回滚及每条记录一键**单曲还原**。

## 系统要求

- **macOS 14 Sonoma** 或更高版本（Apple Silicon / Intel 通用源码构建）
- 系统自带 **Apple Music（“音乐”App）**
- 首次运行时授予“控制音乐”自动化权限，并保持联网访问 `itunes.apple.com`

## 安装与上手

### 安装方式
1. 前往 [Releases](https://github.com/RamielTRBX/apple-music-metadata-fixer/releases/latest) 下载最新的 **`Apple Music 音乐信息订正.dmg`**。
2. 双击打开 DMG，将 **`Apple Music 音乐信息订正.app`** 拖入 `应用程序 (Applications)` 文件夹。
3. 首次启动时点击允许控制“音乐”App。

> 开源构建版本使用本地 ad-hoc 签名，未经过 Apple 公证；如 macOS 提示无法验证开发者，请在 **系统设置 → 隐私与安全性** 底部点击 **仍要打开**。

### 推荐日常流程
1. 打开应用自动增量核对近期新增曲目；或按 `⌘K` / 点击右上角 **`检查新增 ▾`** 挑选历史专辑、选中项或全库扫描。
2. 在左侧 **核对** 中预览每一条修改前后对比，按需勾选、点 **调整** 更换版本或忽略误判，随后在底部悬浮模糊工具条点击 **确认写入**。
3. 在 **待处理** 中点开未能自动确认的曲目，可重新检索多区候选、点击 **套用整专** 或直接手动编辑。
4. 随时可通过顶栏 **撤销上次**（`⇧⌘Z`）或 **历史** 中的单曲 **还原** 按钮恢复原始元数据。

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘K` | 打开极速专辑选择器 |
| `⌘R` | 检查新增曲目 / 停止当前扫描 |
| `⇧⌘Z` | 撤销上一次写入 |
| `⌘1` – `⌘5` | 切换左侧导航（总览 / 核对 / 待处理 / 已正确 / 历史） |
| `Esc` | 取消多选、清空当前筛选词或关闭提示条 |

## 匹配与安全原则

- **强身份锚点 + 曲序时长双重验证**：仅当满足艺人、专辑、高相似度封面或完整专辑时长指纹之一，且曲序与时长吻合时才会生成自动订正建议。
- **多语种原版标题保护**：
  - 日文作品优先还原日本区官方正式标题（兼容罗马音与中文译名纠偏），并保护已有假名注音 `sortName`。
  - 欧美英文作品保留原版英文标题，拦截误转为日区片假名的候选。
  - 华语作品保留官方中文标题，简繁体仅做等价比较，不强制改动既有简繁字形。
  - 绝不以纯英文标题覆盖已有的日文或中文标题。
- **非破坏性与隐私**：不上传任何音频文件，无需登录 Apple ID；仅通过 Apple Music 自动化更新标签与排序字段，不改动原始音频文件本体。状态、历史与备份保存在 `~/Library/Application Support/AppleMusicMetadataFixer/`。

## 从源码构建

需要 macOS Command Line Tools 或 Xcode（Swift 5.9+）：

```sh
# 编译 Release .app 包
./scripts/build_app.sh

# 编译并直接安装到 /Applications
INSTALL_TO_APPLICATIONS=1 ./scripts/build_app.sh

# 编译并生成可分发 DMG 安装镜像
BUILD_DMG=1 ./scripts/build_app.sh
```

## 项目结构

```text
Sources/AppleMusicMetadataFixer/
├── AppleMusicMetadataFixerMain.swift  应用入口与无标题栏窗口配置
├── MD3DesignSystem.swift              Material Design 3 Token、弹簧动效、原生高斯模糊与官方组件库
├── ContentView.swift                  M3 自适应桌面布局、分段列表、悬浮工具条与弹窗交互
├── AppModel.swift                     全局状态机、扫描调度、整专匹配、待确认与双重回滚
├── Models.swift                       数据模型、扫描范围、语言与流派识别规则
├── MetadataMatcher.swift              多区专辑评分、合辑补全、封面比对与多语种保护引擎
├── ITunesClient.swift                 多区 Apple 曲库检索、整专查询、缓存与 429 退避重试
├── ArtworkHasher.swift                专辑封面感知哈希（dHash）
├── MusicAutomation.swift              Apple Music JXA 自动化桥接与目录加速
├── Storage.swift                      本地状态、历史记录与备份管理
└── Resources/
    ├── music_read.js                  多模式曲库批量读取与按专辑封面去重提取
    ├── music_apply.js                 主字段与 sort* 分离容错安全写入
    ├── curated_rules.json             精选艺人、专辑与曲名映射规则
    └── AppIcon.svg / AppIcon.icns     应用图标资源
scripts/
├── build_app.sh                       Release 编译、签名、安装与 DMG 打包脚本
└── generate_icon.py                   应用图标生成脚本
```

## 贡献与安全

欢迎提交 Issue 或 Pull Request，详情请参阅 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。提交前请确保移除个人本地路径与隐私信息。

## 许可证

本项目基于 [MIT License](LICENSE) 开源。
