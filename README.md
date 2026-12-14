# Apple Music 音乐信息订正

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)](#系统要求)
[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange)](#从源码构建)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

一个轻量的 macOS 原生工具，用于检查 Apple Music 资料库中歌曲的名称与专辑信息，联网核对多区官方元数据，并在你确认后（或自动）安全订正。

> 本项目与 Apple Inc. 无隶属关系。“Apple Music”仅用于说明兼容的应用程序。

<img src="docs/app-icon.png" width="180" alt="App icon">

## 核心功能

- **先核对再修改 / 自动修改双模式**：
  - 默认开启**核对后修改**：扫描完成后清晰展示每首歌的修改前后对比，支持逐首勾选、替换在线候选、手动微调或一键忽略，确认无误后再写入 Apple Music。
  - 也可在顶部一键切换为**自动修改**模式。
- **五种灵活扫描范围（全面覆盖早期入库曲目）**：
  - **检查新增**：打开软件自动扫描最近新增曲目。
  - **选择专辑…**：内置极速专辑选择器，支持按专辑名、艺人或包含的曲目名搜索并多选任意历史专辑。
  - **检查“音乐”当前选中项**：在 Apple Music 中高亮选中歌曲或专辑即可直接核对（同时兼容 Apple Music 流媒体曲目与本地文件）。
  - **拖放文件或文件夹**：直接把音频文件或专辑目录拖入窗口即可定向核对。
  - **全库扫描 / 深度扫描**：扫描整个资料库（包括安装本软件前早已添加的歌曲），支持随时点击**停止**并保留已匹配结果。
- **多区曲库与封面感知哈希校验**：
  - 结合日本区、中国区、香港区与美区 Apple 官方曲库检索，并根据 Apple 曲库流派自动识别日文罗马音与欧美原版作品。
  - 按专辑单次提取本地内嵌封面并与候选专辑封面进行感知哈希（dHash）比对，拒绝封面明显不同的同名异专版本。
- **双重回滚保障**：
  - 每次写入前自动保存本地备份，既支持底部**撤销上次修改**（整批回滚），也支持在“本次更改”和“历史记录”中对任意单首歌曲一键**还原原信息**。
- **非破坏性操作**：仅更新 Apple Music 元数据与排序字段，不复制、移动或修改原始音频文件数据。

## 系统要求

- macOS 14 Sonoma 或更高版本
- Apple Music（系统“音乐”App）
- 首次运行需要授予“控制音乐”自动化权限
- 联网访问 Apple iTunes Search API

## 安装

1. 从 [Releases](https://github.com/RamielTRBX/apple-music-metadata-fixer/releases) 下载最新的 `Apple Music 音乐信息订正.dmg`。
2. 打开 DMG，将 `Apple Music 音乐信息订正.app` 拖入“应用程序”文件夹。
3. 首次启动时允许该应用控制“音乐”。

> 本地与开源构建版本使用 ad-hoc 签名，未经过 Apple 公证；如遇系统拦截可在“系统设置 → 隐私与安全性”中点击“仍要打开”。

## 使用流程

1. 打开 `Apple Music 音乐信息订正.app`，应用默认自动读取近期新增歌曲并联网核对。
2. 如需订正以前添加的老专辑：
   - 点击底部 **选择专辑…** 搜索并勾选目标专辑；或
   - 在“音乐”App 中选中曲目后点击 **更多扫描 → 检查“音乐”当前选中项**；或
   - 直接将本地音频文件／专辑文件夹拖入软件窗口；或
   - 点击 **更多扫描 → 全库扫描**。
3. 在 **待确认** 列表中检查拟订正的曲名与专辑名，可取消勾选不需要修改的项，或点 **调整** 从候选列表中切换版本，随后点击 **确认修改所选** 写入。
4. 在 **需要处理** 中点击未能自动确认的曲目，可实时搜索多区在线候选、手动编辑或加入忽略列表。
5. 如需恢复，可点击任意已改曲目右侧的 **还原此曲**，或点击左下角 **撤销上次修改**。

## 匹配与安全原则

- **身份锚点与曲序时长双重验证**：必须具备艺人、专辑、高相似度封面或完整专辑曲序指纹之一，且曲序与时长吻合时才会生成自动订正建议。
- **官方语言保护**：
  - 日文作品优先匹配日本区官方日文正式标题（即使歌词为英文，或本地标签为罗马音／中文译名）。
  - 欧美英文作品优先保留英文原版标题，避免被误转为日区片假名译名。
  - 华语作品保留官方中文标题；简繁体仅做等价比较，不强制转换现有简繁字形。
  - 绝不用纯英文标题覆盖已有的日文或中文标题。
- **保守缺省**：无法可靠确认时保持原样并归入“需要处理”，绝不猜测性改写。

## 隐私说明

- 不上传任何音频文件，不需要登录 Apple ID 或第三方账号。
- 联网查询仅向 `itunes.apple.com` 发送用于检索的艺人、专辑或歌曲名称。
- 本地状态、历史记录和修改前备份保存在：
  `~/Library/Application Support/AppleMusicMetadataFixer/`

## 从源码构建

要求安装 Xcode 或匹配版本的 macOS Command Line Tools：

```sh
./scripts/build_app.sh
```

构建并直接安装到 `/Applications`：

```sh
INSTALL_TO_APPLICATIONS=1 ./scripts/build_app.sh
```

重新生成应用图标（可选）：

```sh
python3 ./scripts/generate_icon.py
```

## 项目结构

```text
Sources/AppleMusicMetadataFixer/
  AppleMusicMetadataFixerMain.swift  应用入口与窗口配置
  Models.swift                       数据模型、扫描范围与语言识别规则
  AppModel.swift                     扫描调度、待确认暂存、单曲还原与历史状态
  ContentView.swift                  原生 macOS HIG 界面、专辑选择器与候选处理面板
  ITunesClient.swift                 多区 Apple 曲库联网检索与封面缓存
  MetadataMatcher.swift              专辑评分、封面比对与多语言保护引擎
  ArtworkHasher.swift                专辑封面感知哈希（dHash）
  MusicAutomation.swift              Apple Music JXA 自动化桥接
  Storage.swift                      状态持久化与备份管理
  Resources/
    music_read.js                    多模式批量读取与按专辑封面去重提取
    music_apply.js                   元数据安全写入
    curated_rules.json               已核对的艺人、专辑与曲名映射规则
    AppIcon.svg / AppIcon.icns       应用图标资源
scripts/
  build_app.sh                       Release 编译与签名打包脚本
  generate_icon.py                   图标生成脚本
```

## 参与贡献与安全

请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。提交 Issue 或 PR 前请移除个人路径和账户信息；安全问题报告方式详见 [SECURITY.md](SECURITY.md)。

## 许可证

[MIT](LICENSE)
