//! Window and pane geometry, in logical points. All hosts use these bounds for
//! both painting and input. The shell may reserve a second line for device info.
use crate::Language;

// Space for the grip, margins, pin and close controls on the long axis.
pub(crate) const BAR_CONTROLS: i32 = 98;

pub fn floating_bar(horizontal: bool, fields: usize) -> Rect {
    let count = fields.clamp(1, 6) as i32;
    if horizontal {
        Rect::at(0, 0, BAR_CONTROLS + 80 * count, 54)
    } else {
        Rect::at(0, 0, 60, BAR_CONTROLS + 56 * count)
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Rect {
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
}

impl Rect {
    fn at(x: i32, y: i32, width: i32, height: i32) -> Self {
        Self {
            x,
            y,
            width,
            height,
        }
    }
    pub(crate) fn bounds(self) -> [i32; 4] {
        [self.x, self.y, self.width, self.height]
    }
    pub(crate) fn right(self) -> i32 {
        self.x + self.width
    }
    pub(crate) fn bottom(self) -> i32 {
        self.y + self.height
    }
}

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Layout {
    pub navigation: Rect,
    pub tabs: [Rect; 3],
    pub content: Rect,
    pub activity: Rect,
    pub resources: Rect,
    pub processes: Rect,
    pub sidebar: Rect,
    pub detail: Rect,
    // Preserve the layout_v1 ABI after removing the duration picker.
    reserved: Rect,
    pub header_height: i32,
    pub gutter: i32,
}

impl Layout {
    pub fn new(width: i32, height: i32, device_line: bool, chinese: bool) -> Self {
        Self::for_language(
            width,
            height,
            device_line,
            if chinese {
                Language::Chinese
            } else {
                Language::English
            },
        )
    }

    pub(crate) fn for_language(
        width: i32,
        height: i32,
        device_line: bool,
        language: Language,
    ) -> Self {
        // Smaller windows are transient while the system creates the hosting view.
        let width = width.clamp(790, 32768);
        let height = height.clamp(558, 32768);
        let pad = if width < 900 { 24 } else { 32 };
        let header_height = if device_line { 108 } else { 55 };
        let top = header_height + 21;
        let content = Rect::at(
            pad,
            top,
            width - pad * 2,
            height - top - if device_line { 20 } else { 25 },
        );
        let widths = match language {
            Language::English => [116, 92, 96],
            Language::Chinese => [84, 74, 74],
            Language::Japanese => [136, 74, 74],
            Language::Korean => [96, 74, 74],
        };
        let nw = widths.iter().sum::<i32>() + 12;
        let navigation = Rect::at((width - nw) / 2, if device_line { 9 } else { 6 }, nw, 44);
        let mut x = navigation.x + 5;
        let tabs = widths.map(|w| {
            let cell = Rect::at(x, navigation.y + 5, w, 34);
            x += w + 1;
            cell
        });
        let gutter = if content.width < 810 { 16 } else { 24 };
        // Keep room for five rows plus paging on hosts without a scroll view.
        let max_table_top = if device_line {
            410
        } else {
            (content.height - 239).clamp(265, 410)
        };
        let rh = (content.height * 57 / 100).clamp(265, max_table_top);
        let rw = (content.width * 28 / 100).clamp(236, 303);
        let resources = Rect::at(content.right() - rw, top, rw, rh);
        let activity = Rect::at(pad, top, content.width - rw - 2 * gutter - 1, rh);
        let processes = Rect::at(
            pad,
            activity.bottom() + 31,
            content.width,
            content.height - rh - 31,
        );
        let sidebar = Rect::at(
            pad,
            top,
            if content.width < 810 { 145 } else { 163 },
            content.height,
        );
        let detail_x = sidebar.right() + 2 * gutter + 1;
        let detail = Rect::at(detail_x, top, content.right() - detail_x, content.height);
        Self {
            navigation,
            tabs,
            content,
            activity,
            resources,
            processes,
            sidebar,
            detail,
            reserved: Rect::default(),
            header_height,
            gutter,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn bounds_and_hit_areas_preserve_gutters_and_minimums() {
        for (w, h) in [
            (790, 558),
            (812, 605),
            (873, 665),
            (980, 706),
            (1400, 990),
            (5120, 2880),
        ] {
            for device in [false, true] {
                for language in [
                    Language::English,
                    Language::Chinese,
                    Language::Japanese,
                    Language::Korean,
                ] {
                    let l = Layout::for_language(w, h, device, language);
                    assert_eq!(l.tabs[0].x, l.navigation.x + 5);
                    assert_eq!(l.tabs[2].right(), l.navigation.right() - 5);
                    assert!(l.tabs.windows(2).all(|p| p[0].right() + 1 == p[1].x));
                    assert!((l.navigation.x * 2 + l.navigation.width - w).abs() <= 1);
                    assert!(l.navigation.bottom() < l.header_height);
                    assert!(
                        l.activity.width > 450 && l.processes.height > 100 && l.detail.width > 550
                    );
                    assert_eq!(l.activity.right() + 2 * l.gutter + 1, l.resources.x);
                    assert_eq!(l.sidebar.right() + 2 * l.gutter + 1, l.detail.x);
                    assert_eq!(l.processes.bottom(), l.content.bottom());
                    assert_eq!(l.detail.right(), l.content.right());
                    assert_eq!(l.processes.y, l.resources.bottom() + 31);
                }
            }
        }
    }
}
