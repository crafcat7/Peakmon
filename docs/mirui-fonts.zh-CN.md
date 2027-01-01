# Peakmon 字体与图标

[English](mirui-fonts.md) · **简体中文**

Peakmon 使用 mirui 绘制文字，只从指定系统目录读取本机字体，不会联网下载字体。界面图标和连笔「pm」都由矢量路径绘制，无需安装图标字体。

## Peakmon 使用哪些字体？

下表列出各平台的首选字体。缺少首选字体时，Peakmon 会尝试备用字体。

| 平台 | 正文 / 标题 | 等宽数字 | 简体中文 | 日语 | 韩语 |
| --- | --- | --- | --- | --- | --- |
| macOS | Helvetica Neue / New York | SF Mono | 苹方简 | Hiragino Sans W3 / W6 | Apple SD Gothic Neo |
| Windows | Segoe UI / Georgia | Consolas | 微软雅黑 | Yu Gothic | Malgun Gothic |
| Linux | DejaVu Sans / DejaVu Serif | DejaVu Sans Mono | Noto Sans CJK SC | Noto Sans CJK JP | Noto Sans CJK KR |

对于中日韩共用的汉字，Peakmon 优先使用界面语言对应的字形。英语界面使用简体中文字形。无论界面语言如何设置，进程名称和语言选项中的韩文都优先使用韩文字体。

## 文字空白或显示为问号怎么办？

检查对应语言的字体，补齐后退出并重新打开 Peakmon。只安装在个人目录中的字体可能不在搜索范围内。

- **macOS**　在「字体册」中检查苹方简、Hiragino Sans 和 Apple SD Gothic Neo。Peakmon 也会在 macOS 系统字体资源中查找苹方。
- **Windows**　检查 `%WINDIR%\Fonts`。简体中文还可使用宋体，日语还可使用 Meiryo。
- **Linux**　确认 DejaVu 和 Noto Sans CJK 位于 `/usr/share/fonts` 下受支持的目录中。例如，Peakmon 会在 `/usr/share/fonts/opentype/noto` 中查找 `NotoSansCJK-Regular.ttc`。

目前尚不支持复杂文字整形、双向排版和彩色表情。即使已安装所需字体，部分进程名称仍可能显示不完整。

[字体搜索路径](../crates/ui/src/surface/fonts.rs) · [图标与截图](../assets/README.zh-CN.md) · [返回 Peakmon](../README.zh-CN.md)
