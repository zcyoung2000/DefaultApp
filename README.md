# DefaultApp

原生 macOS 默认应用管理器。用图形界面查看和修改文件扩展名与 URL Scheme 的默认打开应用。

## 为什么做这个

macOS 可以为文件类型和 URL Scheme 设置默认打开应用，但缺少一处集中浏览多种类型并批量管理的界面。

这个项目就是为了补上这一块：

- **AppKit + SwiftUI** — 主窗口使用 `NavigationSplitView`，应用选择器使用 SwiftUI popover
- **原生 macOS 界面** — 使用系统侧栏样式、工具栏和搜索框
- **零外部依赖** — 使用 macOS 原生 API 读取、推荐并设置默认应用

## 功能

- 按「文档 / 图片 / 音视频 / 开发文件 / 压缩包」分类浏览 64 种常见扩展名
- 管理 URL Scheme（`http` `https` `mailto` `ssh` `ftp` `sftp` `magnet`）的默认处理器
- 搜索框实时匹配扩展名、类型名称和应用名称
- 点击默认应用控件打开应用选择器，支持搜索和键盘操作
- 文件类型使用一致的 SF Symbols 图标，默认应用保留各自图标
- 默认推荐系统注册为支持该类型的应用，可切换到「全部应用」手动选择其他应用
- 选中应用后先暂存，点按「应用 N 项」一起提交，或点按「撤销」放弃尚未应用的改动
- 侧栏宽度支持拖动调整
- 设置中可选择尝试自动确认匹配文件类型和目标应用的系统弹窗（需要辅助功能权限；无法匹配时仍需手动确认）

## 安装

### 首次使用

在 Apple Silicon Mac（macOS 26 或更新版本）上，从 [GitHub Releases](https://github.com/zcyoung2000/DefaultApp/releases/latest) 下载应用，将 `Default App.app` 放入「应用程序」后打开即可使用。首次启动会直接读取系统默认应用，不需要安装额外组件。

### 从源码构建

需要 Xcode 26+ 和 macOS 26+。

```bash
git clone https://github.com/zcyoung2000/DefaultApp.git
cd DefaultApp
./scripts/build.sh
open "build/Default App.app"
```

构建脚本会自动完成编译、生成图标和本地签名。运行 `swift test` 执行回归测试。

## 实现说明

### 默认应用与性能

使用 AppKit 的 `NSWorkspace` API 读取文件类型和 URL Scheme 的默认处理器，并提交更改。若 macOS 要求确认，请在系统弹窗中确认；应用会等待并核验结果，未确认成功的项目保留在待应用列表中。

批量刷新时，同一次查询中重复出现的应用只解析一次；候选应用列表使用短时缓存，并会在应用目录变化后更新。应用图标按需在后台解码，并通过有容量上限的内存缓存复用。

### 应用选择器

应用选择器使用 SwiftUI popover，提供推荐应用筛选、全部应用、搜索、键盘导航和当前默认应用标记。
应用图标按需在后台读取并解码为 48 像素缩略图，避免滚动时在主线程读取文件图标或重复解码。

### 界面布局

主窗口通过 `NavigationSplitView` 分隔分类导航和文件类型列表，侧栏使用系统 sidebar 样式与材质。
列表使用统一的动态列宽布局，让扩展名、类型名称和默认应用控件在窗口缩放时保持列对齐；
表头固定在滚动区域顶部。应用选择器独立呈现，搜索和推荐范围控件保持在列表上方，确认操作固定在底部。

## 已知限制

- 扩展名清单是手工维护的（UTType 没有公开的「列出全部类型」接口），可以按需在 `AppCatalog.swift` 增删
- 目前只支持 Apple Silicon + macOS 26+

## 许可证

[MIT](LICENSE)
