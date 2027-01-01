<h1 align="center">
  <img src="assets/peakmon.svg" alt="" width="76" height="76"><br>
  Peakmon
</h1>

<p align="center">
  A system monitor for your menu bar or system tray<br>
  <strong>2.0.0 Alpha</strong> · macOS 14+ · Windows · Linux<br>
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

When your computer slows down, click Peakmon in the menu bar or system tray to see the last 60 seconds of activity. Open the dashboard to compare five minutes of trends with the processes using CPU and memory right now.

<p align="center">
  <img src="assets/dashboard-en.png" alt="Peakmon dashboard with CPU, GPU and system power charts, a resource summary and active processes sorted by CPU usage" width="820"><br>
  <sub>macOS dashboard · Sample data</sub>
</p>

## Using Peakmon

- **Find a process.** Sort by CPU or memory usage, or search by name or PID.
- **Review history.** Check the last 1, 6 or 24 hours for spikes and anomalies. Peakmon saves history locally without process names.
- **Customize the floating bar.** Pick the readings you want, from CPU and memory usage to upload and download speeds, and arrange them in any order. On a Mac, the bar switches between horizontal and vertical layouts as you dock it to different screen edges. You can also set it to hide automatically.
- **Choose your appearance and language.** Switch between light and dark modes or import a theme. The interface is available in English, Simplified Chinese, Japanese and Korean.

GPU usage, power, temperature and fan speed readings depend on your hardware and operating system.

## Try the alpha

You can build Peakmon 2.0 Alpha from source. A 2.0 download is not yet available on GitHub Releases.

<details>
<summary>Run from source</summary>

Install Rust 1.85 or later. Run the command for your platform from the root of the 2.0 source tree.

- **macOS** requires Xcode with Swift 6.2 support. Run `./tools/menubar --dashboard` to build and open `dist/Peakmon.app`.
- **Windows and Linux** require a C toolchain. Install the Windows SDK or MinGW on Windows. On Linux, install the GTK 4 and SQLite development libraries and D-Bus. Run `cargo run --locked -p peakmon-desktop -- --dashboard`. Both platforms use the system copy of `curl` to check for updates.

</details>

If you already have the Mac ZIP, unzip it and open `Peakmon.app`. Click the CPU reading in the menu bar and choose **Open dashboard**. Peakmon stays in the menu bar when you close the dashboard.

Peakmon queries GitHub Releases only when you click **Check for updates** at the bottom of **Settings**. Alpha builds also check for prereleases. If an update is available, you can open the release page to download it.

[Fonts and missing characters](docs/mirui-fonts.md) · [Icons and screenshots](assets/README.md) · [Apache License 2.0](LICENSE)
