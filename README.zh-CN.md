<h1 align="center">
  <img src="assets/peakmon.svg" alt="" width="76" height="76"><br>
  Peakmon
</h1>

<p align="center">
  常驻菜单栏或系统托盘的桌面系统监视器<br>
  <strong>2.0.0 Alpha</strong> · macOS 14+ · Windows · Linux<br>
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

电脑突然变慢时，点击菜单栏或系统托盘里的 Peakmon，查看最近 60 秒的负载变化。打开仪表盘，对照最近 5 分钟的趋势和活跃进程，找出正在占用 CPU 和内存的应用。

<p align="center">
  <img src="assets/dashboard.png" alt="Peakmon 仪表盘显示 CPU、GPU 和系统功耗趋势、资源概览，以及按 CPU 占用排序的活跃进程" width="820"><br>
  <sub>macOS 仪表盘 · 示例数据</sub>
</p>

## 日常使用

- **查找进程**　按 CPU 或内存占用排序，也可以用进程名称或 PID 搜索。
- **回看历史**　查看最近 1、6 或 24 小时的趋势和异常事件。历史记录保存在本机，不包含进程名称。
- **自定义悬浮条**　选择 CPU、内存、上下行网速等指标并调整顺序。在 Mac 上，悬浮条会随停靠位置切换横排或竖排，也可以贴边自动隐藏。
- **外观与语言**　可切换浅色和深色模式，也可导入自定义主题。界面支持简体中文、英语、日语和韩语。

GPU 占用率、功耗、温度和风扇转速等读数取决于系统和硬件支持。

## 试用 Alpha 版

Peakmon 2.0 Alpha 目前可以从源码试用，GitHub Releases 暂未提供 2.0 安装包。

<details>
<summary>从源码运行</summary>

安装 Rust 1.85 或更高版本，在 2.0 源码根目录运行对应命令。

- **macOS**　安装支持 Swift 6.2 的 Xcode，运行 `./tools/menubar --dashboard` 即可构建并打开 `dist/Peakmon.app`。
- **Windows 和 Linux**　安装 C 编译工具链。Windows 需要 Windows SDK 或 MinGW，Linux 需要 GTK 4 和 SQLite 开发库及 D-Bus。运行 `cargo run --locked -p peakmon-desktop -- --dashboard`。两端检查更新都需要系统提供 `curl`。

</details>

如果你已有 Mac 版压缩包，解压并打开 `Peakmon.app`。点击菜单栏里的 CPU 读数，选择「打开仪表盘」。关闭仪表盘后，Peakmon 仍在菜单栏运行。

在「设置」底部点击「检查更新」，Peakmon 才会查询 GitHub Releases。Alpha 版也会检查预发布版本，发现新版后可前往发布页下载。

[字体与缺字处理](docs/mirui-fonts.zh-CN.md) · [图标与截图](assets/README.zh-CN.md) · [Apache License 2.0](LICENSE)
