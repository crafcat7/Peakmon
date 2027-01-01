# Fonts and icons in Peakmon

**English** · [简体中文](mirui-fonts.zh-CN.md)

Peakmon uses mirui to draw text with fonts installed on your computer. It reads font files from specific system folders and never downloads fonts. The interface icons and the “pm” lettering are vector graphics, so they work without an icon font.

## Which fonts does Peakmon use?

Peakmon looks for these fonts first and tries alternatives where available.

| Platform | Body / headings | Monospaced numbers | Simplified Chinese | Japanese | Korean |
| --- | --- | --- | --- | --- | --- |
| macOS | Helvetica Neue / New York | SF Mono | PingFang SC | Hiragino Sans W3 / W6 | Apple SD Gothic Neo |
| Windows | Segoe UI / Georgia | Consolas | Microsoft YaHei | Yu Gothic | Malgun Gothic |
| Linux | DejaVu Sans / DejaVu Serif | DejaVu Sans Mono | Noto Sans CJK SC | Noto Sans CJK JP | Noto Sans CJK KR |

For shared Han characters, Peakmon prefers the font for the selected language. English uses the Simplified Chinese font. Hangul uses the Korean font in every language, including in process names and the language picker.

## If text is blank or appears as question marks

Check the fonts for the affected language, then quit and reopen Peakmon. Fonts installed only for your user account may be outside the folders Peakmon reads.

- **macOS** — Check PingFang SC, Hiragino Sans and Apple SD Gothic Neo in Font Book. Peakmon also looks for PingFang in macOS system font assets.
- **Windows** — Check `%WINDIR%\Fonts`. Peakmon can also use SimSun for Simplified Chinese and Meiryo for Japanese.
- **Linux** — Check that DejaVu and Noto Sans CJK are available in a supported folder under `/usr/share/fonts`. For example, Peakmon looks for `NotoSansCJK-Regular.ttc` in `/usr/share/fonts/opentype/noto`.

Complex text shaping, bidirectional layout and color emoji are currently unsupported. These limitations can affect process names even when the fonts are installed.

[Font search paths](../crates/ui/src/surface/fonts.rs) · [Icons and screenshots](../assets/README.md) · [Back to Peakmon](../README.md)
