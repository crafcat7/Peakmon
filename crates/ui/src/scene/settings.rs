use super::*;

impl Frame<'_> {
    /// Open a modal layer. The covered controls stop receiving focus or clicks.
    pub(super) fn dialog(&mut self, w: i32, h: i32, title: &str) -> Rect {
        self.nhits = 0;
        self.ntexts = 0;
        self.s.fill([0, 0, self.w, self.h], 0, 0x0c0c0b, 77);
        let x = (self.w - w) / 2;
        let y = (self.h - h) / 2;
        self.s
            .fill([x - 1, y - 1, w + 2, h + 2], 19, self.line, 255);
        self.s.fill([x, y, w, h], 18, self.paper, 255);
        self.text([x + 24, y + 13, w - 78, 35], title, 18, self.ink, "bold");
        self.s
            .icon([x + w - 38, y + 23, 14, 14], "close", self.muted);
        self.hit(
            [x + w - 52, y + 10, 40, 40],
            "dismiss",
            self.lang("Close", "关闭", "閉じる", "닫기"),
        );
        [x + 24, y + 67, w - 48, h - 84]
    }
    fn switch(&mut self, x: i32, y: i32, value: bool, cmd: &str, label: &str) {
        self.s.fill(
            [x, y + 5, 39, 22],
            11,
            if value { self.accent } else { self.muted },
            255,
        );
        self.s.fill(
            [x + if value { 19 } else { 2 }, y + 7, 18, 18],
            9,
            0xffffff,
            255,
        );
        self.hit([x - 4, y, 47, 32], cmd, label)
    }
}

// The device heading, preferences and footer share one pair of margins.
pub(super) fn column(l: &Layout) -> crate::layout::Rect {
    let mut area = l.content;
    let width = area.width.min(676);
    area.x += (area.width - width) / 2;
    area.width = width;
    area
}

pub(super) fn draw(f: &mut Frame<'_>, v: &Value, l: &Layout) {
    let native = v["native"] == true;
    let area = column(l);
    let [x, y, w, _] = area.bounds();
    // Keep the language buttons stationary while switching locales.
    let control = 336;
    let right = area.right();
    let cx = right - control;
    let footer = area.bottom() - 36;
    let mut top = y + 35;
    // Reserve space for the fully expanded bar even when it is switched off.
    let group = (area.height / 40).clamp(8, 14);
    let gap = ((footer - top - 32 - 12 - group * 2) / 8).clamp(34, 49);
    let label = |f: &mut Frame<'_>, y: i32, title: &str| {
        f.text([x, y, w - control - 10, 32], title, 14, f.ink, "")
    };
    let heading = f.lang(
        "Appearance & language",
        "外观与语言",
        "外観と言語",
        "모양 및 언어",
    );
    let title_width = f.s.measure(heading, 16, "bold") + 4;
    f.text([x, y, title_width, 32], heading, 16, f.ink, "bold");
    if let Some(msg) = v["message"].as_str() {
        let start = x + title_width + 14;
        f.text([start, y, right - start, 32], msg, 12, f.amber, "right");
    }
    label(f, top, f.lang("Theme", "主题", "テーマ", "테마"));
    let theme = v["theme"].as_str().unwrap_or("Default");
    let selector = [cx, top, control, 32];
    let theme_width = (f.s.measure(theme, 13, "bold") + 2).min(control - 80);
    let theme_x = right - 22 - theme_width;
    if f.hover(selector) {
        f.s.fill(
            [theme_x - 58, top, right - theme_x + 64, 32],
            8,
            f.track,
            255,
        );
    }
    swatches(f, v, selected_theme(v), theme_x - 49, top + 16);
    f.text(
        [theme_x, top, theme_width, 32],
        theme,
        13,
        f.ink,
        "right bold",
    );
    f.s.icon([right - 13, top + 10, 12, 12], "down", f.muted);
    f.hit(selector, "overlay:themes", theme);
    top += gap;
    label(
        f,
        top,
        f.lang("Color mode", "外观模式", "表示モード", "화면 모드"),
    );
    let options = [
        (
            f.lang("Follow system", "跟随系统", "システムに従う", "시스템 설정"),
            "appearance:system",
        ),
        (
            f.lang("Light", "浅色", "ライト", "라이트"),
            "appearance:light",
        ),
        (f.lang("Dark", "深色", "ダーク", "다크"), "appearance:dark"),
    ];
    f.segments(
        [cx, top, control, 32],
        &options[usize::from(!native)..],
        &format!("appearance:{}", string(&v["appearance"])),
    );
    top += gap;
    if native {
        label(
            f,
            top,
            f.lang("Overlay material", "浮层材质", "パネルの質感", "패널 재질"),
        );
        f.segments(
            [cx, top, control, 32],
            &[
                (
                    f.lang("Liquid Glass", "液态玻璃", "Liquid Glass", "Liquid Glass"),
                    "material:glass",
                ),
                (
                    f.lang("Frosted", "磨砂", "すりガラス", "반투명"),
                    "material:frost",
                ),
                (
                    f.lang("Solid", "实底", "不透明", "불투명"),
                    "material:solid",
                ),
            ],
            &format!("material:{}", string(&v["material"])),
        );
        top += gap;
    }
    label(f, top, f.lang("Language", "语言", "言語", "언어"));
    f.segments(
        [cx, top, control, 32],
        &[
            ("简体中文", "language:zh"),
            ("English", "language:en"),
            ("日本語", "language:ja"),
            ("한국어", "language:ko"),
        ],
        &format!("language:{}", f.language.code()),
    );
    top += gap + group;
    if native {
        f.text(
            [x, top, w - control - 10, 32],
            f.lang("Menu bar", "菜单栏", "メニューバー", "메뉴 막대"),
            16,
            f.ink,
            "bold",
        );
        let title = string(&v["menuLabel"]);
        f.text(
            [cx, top, control - 24, 32],
            title,
            13,
            f.accent,
            "right bold",
        );
        f.s.icon([right - 13, top + 10, 12, 12], "right", f.accent);
        f.hit(
            [cx, top, control, 32],
            "overlay:menu",
            f.lang(
                "Customize menu bar",
                "自定义菜单栏",
                "メニューバーを編集",
                "메뉴 막대 사용자화",
            ),
        );
        top += gap + group;
    }
    let bar = f.lang("Floating bar", "悬浮条", "フローティングバー", "플로팅 바");
    f.text([x, top, 235, 32], bar, 16, f.ink, "bold");
    if native {
        f.switch(right - 39, top, v["floating"] == true, "floating", bar);
        if v["floating"] == true {
            top += gap;
            label(
                f,
                top,
                f.lang("Readings", "显示指标", "表示項目", "표시 항목"),
            );
            let current = match string(&v["readings"]) {
                "resources" => "readings:resources",
                "activity" => "readings:activity",
                _ => "overlay:bar",
            };
            f.segments(
                [cx, top, control, 32],
                &[
                    (
                        f.lang("Custom…", "自定义…", "カスタム…", "사용자 설정…"),
                        "overlay:bar",
                    ),
                    (
                        f.lang("System activity", "系统活动", "システム状況", "시스템 활동"),
                        "readings:activity",
                    ),
                    (
                        f.lang("Resources", "资源概览", "リソース", "리소스"),
                        "readings:resources",
                    ),
                ],
                current,
            );
            top += gap;
            label(f, top, f.lang("Position", "停靠位置", "配置", "위치"));
            f.segments(
                [cx, top, control, 32],
                &[
                    (f.lang("Left", "左侧", "左", "왼쪽"), "side:left"),
                    (f.lang("Right", "右侧", "右", "오른쪽"), "side:right"),
                    (f.lang("Top", "顶部", "上", "위쪽"), "side:top"),
                    (f.lang("Bottom", "底部", "下", "아래쪽"), "side:bottom"),
                    (f.lang("Free", "自由", "自由", "자유"), "side:free"),
                ],
                &format!("side:{}", string(&v["side"])),
            );
            if v["side"] != "free" {
                top += gap;
                let name = f.lang(
                    "Auto-hide when docked",
                    "贴边自动隐藏",
                    "画面端で自動的に隠す",
                    "화면 가장자리에서 자동으로 숨기기",
                );
                label(f, top, name);
                f.switch(right - 39, top, v["autoHide"] == true, "autoHide", name)
            }
        }
    } else {
        f.button(
            [right - 244, top, 117, 32],
            f.lang("Horizontal", "横排", "横向き", "가로"),
            "page:bar",
            false,
        );
        f.button(
            [right - 117, top, 117, 32],
            f.lang("Vertical", "竖排", "縦向き", "세로"),
            "page:narrow",
            false,
        );
        top += gap;
        label(f, top, f.lang("Readings", "指标", "表示項目", "표시 항목"));
        f.button(
            [right - 244, top, 244, 32],
            f.lang("Custom…", "自定义…", "カスタム…", "사용자 설정…"),
            "overlay:bar",
            false,
        );
        top += gap;
        f.button(
            [right - 117, top, 117, 32],
            f.lang("Quit", "退出", "終了", "종료"),
            "quit",
            false,
        );
    }
    updates(f, v, x, right, footer);
    if !string(&v["preview"]).is_empty() {
        preview(f, v)
    } else if f.st.overlay == "themes" {
        themes(f, v)
    } else if matches!(f.st.overlay.as_str(), "menu" | "bar") {
        editor(f, v)
    }
}

fn updates(f: &mut Frame<'_>, v: &Value, x: i32, right: i32, y: i32) {
    let version = string(&v["appVersion"]).trim();
    if version.is_empty() {
        return;
    }
    // Paint the channel separately but expose a single version to screen readers.
    let (number, channel) = match version.split_once('-') {
        Some((number, "alpha")) => (number, "Alpha"),
        Some(parts) => parts,
        None => (version, ""),
    };
    let name_width = f.s.measure("Peakmon", 13, "bold") + 2;
    let num_width = (f.s.measure(number, 13, "") + 2).min(156);
    f.s.text([x, y, name_width, 32], "Peakmon", 13, f.ink, "bold");
    let mut end = x + name_width + 5;
    f.s.text([end, y, num_width, 32], number, 13, f.muted, "");
    end += num_width;
    let mut caption = format!("Peakmon {number}");
    if !channel.is_empty() {
        let width = (f.s.measure(channel, 11, "bold") + 14).min(108);
        let badge = [end + 6, y + 6, width, 20];
        f.s.fill(badge, 6, f.accent, if f.dark { 37 } else { 24 });
        f.s.text(badge, channel, 11, f.accent, "center bold");
        end += 6 + width;
        caption.push(' ');
        caption.push_str(channel);
    }
    f.readout([x, y, end - x, 32], &caption);

    let check = f.lang(
        "Check for updates",
        "检查更新",
        "アップデートを確認",
        "업데이트 확인",
    );
    let checking = f.lang("Checking…", "正在检查…", "確認中…", "확인 중…");
    let open = f.lang(
        "View new release",
        "查看新版本",
        "新しいバージョンを見る",
        "새 버전 보기",
    );
    let retry = f.lang("Retry", "重试", "再試行", "다시 시도");
    let (status, link, action) = match string(&v["updateState"]) {
        "checking" => ("", checking, ""),
        "current" => (
            f.lang(
                "No updates available",
                "暂无新版本",
                "更新はありません",
                "최신 버전입니다",
            ),
            check,
            "update:check",
        ),
        "available" => ("", open, "update:open"),
        "failed" => (
            f.lang(
                "Check failed",
                "检查失败",
                "確認できませんでした",
                "확인 실패",
            ),
            retry,
            "update:check",
        ),
        _ => ("", check, "update:check"),
    };
    // Reserve the longest localized action so the hit area stays put on retry.
    let width = [check, checking, open, retry]
        .map(|s| f.s.measure(s, 13, "bold"))
        .into_iter()
        .max()
        .unwrap_or_default()
        + 30;
    let target = [right - width, y, width, 32];
    if !status.is_empty() {
        let color = if v["updateState"] == "failed" {
            f.amber
        } else {
            f.muted
        };
        f.text(
            [end + 12, y, target[0] - end - 20, 32],
            status,
            12,
            color,
            "right",
        );
    }
    if !action.is_empty() {
        if f.hover(target) {
            f.s.fill([target[0], y, width + 7, 32], 7, f.accent, 22);
        }
        f.hit(target, action, link);
    }
    let tint = if action.is_empty() { f.muted } else { f.accent };
    let icon = if action == "update:open" {
        "right"
    } else {
        "refresh"
    };
    let text_width = f.s.measure(link, 13, "bold") + 2;
    f.s.icon([right - text_width - 21, y + 8, 16, 16], icon, tint);
    f.text(
        [right - text_width, y, text_width, 32],
        link,
        13,
        tint,
        "right bold",
    );
}

fn selected_theme(v: &Value) -> Option<usize> {
    let index = usize::try_from(v["themeIndex"].as_u64()?).ok()?;
    (index < list(&v["themes"]).len()).then_some(index)
}

fn swatches(f: &mut Frame<'_>, v: &Value, index: Option<usize>, x: i32, cy: i32) {
    let colors = index.map(|i| &v["themeSwatches"][i]);
    let defaults = if f.dark {
        [0x86cebb, 0x94b8eb, 0xe3b573]
    } else {
        [0x2c695f, 0x496c9b, 0x93662a]
    };
    for (i, fallback) in defaults.into_iter().enumerate() {
        let tint = colors.map_or(fallback, |c| color(&c[i], fallback));
        let left = x + i as i32 * 14;
        f.s.fill([left - 1, cy - 6, 12, 12], 6, f.ink, 30);
        f.s.fill([left, cy - 5, 10, 10], 5, tint, 255);
    }
}

fn themes(f: &mut Frame<'_>, v: &Value) {
    let packs = list(&v["themes"]);
    let n = packs.len().min(8);
    let [x, y, w, h] = f.dialog(
        460,
        178 + 42 * n as i32,
        f.lang("Theme", "主题", "テーマ", "테마"),
    );
    let selected = selected_theme(v);
    f.st.limit = packs.len() - n;
    f.st.offset = f.st.offset.min(f.st.limit);
    for row in 0..=n {
        let top = y + 42 * row as i32;
        let r = [x, top, w, 38];
        let index = row.checked_sub(1).map(|i| i + f.st.offset);
        let active = index == selected;
        let name = index.map_or("Default", |i| string(&packs[i]));
        let action = index.map_or_else(|| "reset".to_owned(), |i| format!("theme:{i}"));
        if active || f.hover(r) {
            f.s.fill(
                r,
                9,
                if active { f.accent } else { f.ink },
                if active { 30 } else { 14 },
            );
        }
        swatches(f, v, index, x + 12, top + 19);
        f.text(
            [x + 64, top, w - 104, 38],
            name,
            14,
            f.ink,
            if active { "bold" } else { "" },
        );
        if active {
            f.s.icon([x + w - 28, top + 12, 14, 14], "check", f.accent);
        } else if index.is_some() {
            f.s.icon([x + w - 26, top + 13, 12, 12], "right", f.muted);
        }
        let label = if active {
            format!(
                "{} · {name}",
                f.lang("Current theme", "当前主题", "現在のテーマ", "현재 테마")
            )
        } else {
            name.to_owned()
        };
        f.hit(r, &action, &label);
    }
    f.text(
        [x, y + h - 33, w - 168, 32],
        "*.peaktheme.json",
        12,
        f.muted,
        "mono",
    );
    f.button(
        [x + w - 156, y + h - 33, 156, 32],
        f.lang(
            "Import theme…",
            "导入主题…",
            "テーマを読み込む…",
            "테마 가져오기…",
        ),
        "import",
        true,
    );
}

fn preview(f: &mut Frame<'_>, v: &Value) {
    let [x, y, w, h] = f.dialog(566, 320, string(&v["preview"]));
    if let Some(hit) = f.hits[..f.nhits].last_mut() {
        hit.action = "cancel".into()
    }
    for (i, p) in list(&v["previewPalette"]).iter().take(2).enumerate() {
        let left = x + i as i32 * (w + 12) / 2;
        let ink = color(&p["ink"], f.ink);
        let accent = color(&p["accent"], f.accent);
        f.s.fill(
            [left, y + 3, (w - 12) / 2, 157],
            12,
            color(&p["canvas"], f.paper),
            255,
        );
        f.text(
            [left + 20, y + 14, 188, 37],
            "Peakmon",
            19,
            ink,
            "bold serif",
        );
        f.text(
            [left + 20, y + 58, 188, 30],
            "CPU    64.7%",
            20,
            accent,
            "bold",
        );
        f.text(
            [left + 20, y + 96, 188, 35],
            "32.5 GB  /  64 GB",
            13,
            ink,
            "",
        );
    }
    f.text([x, y + 161, w, 31], string(&v["message"]), 12, f.muted, "");
    f.button(
        [x, y + h - 34, 108, 32],
        f.lang("Cancel", "取消", "キャンセル", "취소"),
        "cancel",
        false,
    );
    if v["previewInstalled"] == true && v["replace"] != true {
        f.button(
            [x + 120, y + h - 34, 108, 32],
            f.lang("Remove", "移除", "削除", "제거"),
            "remove",
            false,
        )
    }
    let label = if v["replace"] == true {
        f.lang(
            "Replace and apply",
            "替换并应用",
            "置き換えて適用",
            "교체 후 적용",
        )
    } else {
        f.lang("Apply", "应用", "適用", "적용")
    };
    f.button([x + w - 156, y + h - 34, 156, 32], label, "apply", true);
}

fn menu_preview(f: &mut Frame<'_>, v: &Value, [x, y, w, _]: Rect) {
    let width = v["menuWidth"].as_i64().unwrap_or(0);
    f.text(
        [x, y, 155, 34],
        &format!(
            "{}  ·  {width} pt",
            f.lang("Preview", "预览", "プレビュー", "미리보기")
        ),
        13,
        f.muted,
        "",
    );
    if width <= i64::from(w - 158) {
        panels::status(f, &v["status"], x + 158, y + 6, f.ink);
    } else {
        f.text(
            [x + 158, y, w - 158, 34],
            string(&v["menuLabel"]),
            12,
            f.ink,
            "right",
        )
    }
}

fn editor(f: &mut Frame<'_>, v: &Value) {
    let bar = f.st.overlay == "bar";
    let choices = list(&v["choices"]);
    let (title, order, toggle, move_item, reset) = if bar {
        (
            f.lang(
                "Customize floating bar",
                "自定义悬浮条",
                "フローティングバーを編集",
                "플로팅 바 사용자화",
            ),
            list(&v["barOrder"]),
            "barToggle",
            "barMove",
            "barReset",
        )
    } else {
        (
            f.lang(
                "Customize menu bar",
                "自定义菜单栏",
                "メニューバーを編集",
                "메뉴 막대 사용자화",
            ),
            list(&v["order"]),
            "toggle",
            "move",
            "menuReset",
        )
    };
    let per_column = choices.len().div_ceil(2).clamp(1, 8);
    let bounds = f.dialog(665, 192 + per_column as i32 * 37, title);
    let [x, y, w, h] = bounds;
    if bar {
        f.text(
            [x, y, w - 120, 34],
            f.lang(
                "Choose 1–6 readings. Use the arrows to reorder.",
                "选择 1–6 项，用箭头调整显示顺序",
                "1–6 項目を選び、矢印で並べ替えます。",
                "항목을 1~6개 선택하고 화살표로 순서를 바꾸세요.",
            ),
            13,
            f.muted,
            "",
        );
        let count = match f.language {
            Language::Chinese => format!("已选 {} 项", order.len()),
            Language::Japanese => format!("{} 項目を選択", order.len()),
            Language::Korean => format!("{}개 선택됨", order.len()),
            Language::English => format!("{} selected", order.len()),
        };
        f.text(
            [x + w - 116, y, 116, 34],
            &count,
            13,
            f.accent,
            "right bold",
        );
    } else {
        menu_preview(f, v, bounds);
    }
    let rows = order
        .iter()
        .chain(choices.iter().filter(|c| !order.contains(&c["id"])))
        .take(per_column * 2);
    for (i, item) in rows.enumerate() {
        let id = item.as_str().unwrap_or_else(|| string(&item["id"]));
        let Some(choice) = choices.iter().find(|c| c["id"] == id) else {
            continue;
        };
        let title = string(&choice["name"]);
        let active = i < order.len();
        let enabled = !bar
            || if active {
                order.len() > 1
            } else {
                order.len() < 6
            };
        let left = x + (i / per_column) as i32 * (w + 12) / 2;
        let top = y + 53 + (i % per_column) as i32 * 37;
        let r = [left, top, (w - 12) / 2, 32];
        if active || (enabled && f.hover(r)) {
            f.s.fill(r, 7, if active { f.accent } else { f.ink }, 24)
        }
        if active {
            f.s.icon([left + 9, top + 9, 14, 14], "check", f.accent)
        }
        let color = if active || enabled { f.ink } else { f.muted };
        f.text([left + 29, top, 195, 32], title, 13, color, "");
        if enabled {
            f.hit(r, &format!("{toggle}:{id}"), title);
        }
        if active {
            for (idx, dir) in ["up", "down"].into_iter().enumerate() {
                if (idx == 0 && i == 0) || (idx == 1 && i + 1 == order.len()) {
                    continue;
                }
                let xx = left + r[2] - 60 + idx as i32 * 29;
                f.s.icon([xx + 7, top + 10, 13, 13], dir, f.accent);
                f.hit(
                    [xx, top, 28, 32],
                    &format!("{move_item}:{i}:{dir}"),
                    &format!(
                        "{title} {}",
                        if idx == 0 {
                            f.lang("up", "上移", "上へ", "위로 이동")
                        } else {
                            f.lang("down", "下移", "下へ", "아래로 이동")
                        }
                    ),
                )
            }
        }
    }
    f.button(
        [x, y + h - 44, 153, 33],
        f.lang(
            "Restore default",
            "恢复默认",
            "デフォルトに戻す",
            "기본값 복원",
        ),
        reset,
        false,
    );
    f.button(
        [x + w - 103, y + h - 44, 103, 33],
        f.lang("Done", "完成", "完了", "완료"),
        "dismiss",
        true,
    );
    if bar {
        if let Some(action) = f.st.bar_focus.take() {
            f.st.focus = edited_target(&f.hits[..f.nhits], order, &action);
        }
    }
}

// Keep keyboard focus on the edited reading after the host sends the new order.
fn edited_target(hits: &[Hit], order: &[Value], action: &str) -> Option<usize> {
    let find = |target: &str| hits.iter().position(|h| h.action == target);
    let Some(movement) = action.strip_prefix("barMove:") else {
        return find(action);
    };
    let (index, dir) = movement.split_once(':')?;
    let index = index.parse::<usize>().ok()?;
    let next = if dir == "up" {
        index.checked_sub(1)?
    } else {
        index.checked_add(1)?
    };
    let id = order.get(next)?.as_str()?;
    find(&format!("barMove:{next}:{dir}")).or_else(|| find(&format!("barToggle:{id}")))
}
