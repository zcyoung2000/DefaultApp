# DefaultApp

原生 macOS 默认应用管理器，基于 [`duti`](https://github.com/moretension/duti) 构建，使用 AppKit 和 SwiftUI。

用图形界面查看和修改文件扩展名、URL Scheme 的默认打开应用，告别来回敲 `duti -s`。

## 为什么做这个

macOS 自带的「更改全部」按钮只能改当前文件，想批量查看和修改默认应用一直很麻烦。`duti` 命令行很好用，但没有一个跟得上系统设计的 GUI。

这个项目就是为了补上这一块：

- **AppKit + SwiftUI** — 主窗口使用 `NavigationSplitView`，应用选择器使用 SwiftUI sheet
- **跟随 macOS 26 Liquid Glass** — 侧栏是真正的系统材质，不是自绘的假毛玻璃
- **离线安装 duti** — 首次打开时检测本机状态，缺少组件时可一键安装

## 功能

- 按「文档 / 图片 / 音视频 / 开发文件 / 压缩包」分类浏览 64 种常见扩展名
- 管理 URL Scheme（`http` `https` `mailto` `ssh` `ftp` `sftp` `magnet`）的默认处理器
- 搜索框实时过滤扩展名和类型描述
- 点击默认应用控件打开应用选择器，支持搜索和键盘操作
- 默认推荐系统注册为支持该类型的应用，可点击「显示全部应用」手动选择其他应用
- 暂存改动，确认后一键「应用更改」，也可随时「恢复默认」
- 侧栏宽度支持拖动调整

## 安装

### 首次使用

将 `Default App.app` 放入「应用程序」后打开。应用会检查 Homebrew、`/usr/local/bin`、MacPorts 和本应用的用户目录，并实际运行 `duti -V` 验证可用性。

如果没有可用的 `duti`，点「一键安装」即可将随应用提供的组件安装到 `~/Library/Application Support/DefaultApp/bin/duti`。无需网络、Homebrew 或管理员权限。安装完成后会自动读取默认应用。此操作不会修改终端的 `PATH` 或覆盖系统目录里的 `duti`。

点侧栏底部的「duti」可查看状态、可识别的版本号和实际使用路径，也可以点「重新检测」识别在应用外完成的安装。

### 从源码构建

需要 Xcode 26+ 和 macOS 26+。打包时会嵌入构建机的 `duti`，请选用与目标架构及最低系统版本兼容的二进制。可以通过 Homebrew 安装，或用 `DUTI_BINARY` 指定路径。

```bash
git clone https://github.com/zcyoung2000/DefaultApp.git
cd DefaultApp
brew install duti
./scripts/build.sh
open "build/Default App.app"
```

构建脚本会自动完成编译、生成图标、签名。

## 实现说明

### 应用选择器

应用选择器使用 SwiftUI sheet，提供推荐应用筛选、全部应用、搜索、键盘导航和当前默认应用标记。
应用图标按需在后台读取并解码为 48 像素缩略图，通过有容量上限的内存缓存复用，
避免滚动时在主线程读取文件图标或重复解码。

### 界面布局

主窗口通过 `NavigationSplitView` 分隔分类导航和文件类型列表，侧栏使用系统 sidebar 样式与材质。
列表使用统一的动态列宽布局，让扩展名、类型名称和默认应用控件在窗口缩放时保持列对齐；
表头固定在滚动区域顶部。应用选择器独立呈现，搜索和推荐范围控件保持在列表上方，确认操作固定在底部。

## 已知限制

- 离线安装组件由 `scripts/build.sh` 打包，直接运行 `swift run` 时需要已安装的 `duti`
- 扩展名清单是手工维护的（UTType 没有公开的「列出全部类型」接口），可以按需在 `AppCatalog.swift` 增删
- 目前只支持 Apple Silicon + macOS 26+

## 许可证

[MIT](LICENSE)
