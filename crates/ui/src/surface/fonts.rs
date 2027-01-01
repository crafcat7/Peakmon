//! Font files are read lazily. ttf-parser only exposes the contours and
//! advances. mirui rasterizes those contours once, then stamps cached I8 masks.
use super::*;
use mirui::render::{FillRule, Paint, path::Path};
use std::{
    cell::RefCell,
    collections::HashMap,
    fs::File,
    io::{Read, Seek, SeekFrom},
    path::PathBuf,
    sync::OnceLock,
    time::{Duration, Instant},
};
use ttf_parser::{Face, OutlineBuilder, RawFace, RawFaceTables, Tag};

#[derive(Clone, Copy, Eq, PartialEq, Hash)]
enum Family {
    Sans,
    Serif,
    Mono,
    Symbols,
    Cjk,
}

#[cfg(target_os = "macos")]
fn candidates(family: Family, bold: bool) -> Vec<(PathBuf, u32)> {
    let dir = std::path::Path::new("/System/Library/Fonts");
    match family {
        Family::Sans => vec![
            (dir.join("HelveticaNeue.ttc"), u32::from(bold)),
            (dir.join("Helvetica.ttc"), u32::from(bold)),
            (
                dir.join(if bold {
                    "Supplemental/Arial Bold.ttf"
                } else {
                    "Supplemental/Arial.ttf"
                }),
                0,
            ),
        ],
        Family::Serif => vec![
            (dir.join("NewYork.ttf"), 0),
            (
                dir.join(if bold {
                    "Supplemental/Georgia Bold.ttf"
                } else {
                    "Supplemental/Georgia.ttf"
                }),
                0,
            ),
        ],
        Family::Mono => vec![
            (dir.join("SFNSMono.ttf"), 0),
            (dir.join("Menlo.ttc"), u32::from(bold)),
            (dir.join("Monaco.ttf"), 0),
        ],
        Family::Symbols => vec![(dir.join("Apple Symbols.ttf"), 0)],
        Family::Cjk => {
            let index = u32::from(bold);
            let mut files = vec![(dir.join("PingFang.ttc"), index)];
            // Newer macOS releases install PingFang as a versioned system asset.
            let assets = std::path::Path::new("/System/Library/AssetsV2");
            for version in (6..=8).rev() {
                let folder = assets.join(format!("com_apple_MobileAsset_Font{version}"));
                if let Ok(entries) = std::fs::read_dir(folder) {
                    for entry in entries.flatten() {
                        let path = entry.path().join("AssetData/PingFang.ttc");
                        if path.is_file() {
                            files.push((path, index))
                        }
                    }
                }
            }
            files.push((dir.join("Hiragino Sans GB.ttc"), if bold { 2 } else { 0 }));
            files.push((
                dir.join(if bold {
                    "STHeiti Medium.ttc"
                } else {
                    "STHeiti Light.ttc"
                }),
                0,
            ));
            files.push((dir.join("Supplemental/Arial Unicode.ttf"), 0));
            files
        }
    }
}

#[cfg(windows)]
fn candidates(family: Family, bold: bool) -> Vec<(PathBuf, u32)> {
    let dir = PathBuf::from(std::env::var_os("WINDIR").unwrap_or_else(|| "C:\\Windows".into()))
        .join("Fonts");
    let file = match (family, bold) {
        (Family::Sans, false) => "segoeui.ttf",
        (Family::Sans, true) => "seguisb.ttf",
        (Family::Serif, false) => "georgia.ttf",
        (Family::Serif, true) => "georgiab.ttf",
        (Family::Mono, false) => "consola.ttf",
        (Family::Mono, true) => "consolab.ttf",
        (Family::Symbols, _) => "seguisym.ttf",
        (Family::Cjk, false) => "msyh.ttc",
        (Family::Cjk, true) => "msyhbd.ttc",
    };
    let mut files = vec![(dir.join(file), 0)];
    if family == Family::Cjk {
        if bold {
            files.push((dir.join("msyh.ttc"), 0));
        }
        files.push((dir.join("simsun.ttc"), 0));
    }
    files
}

#[cfg(not(any(target_os = "macos", windows)))]
fn candidates(family: Family, bold: bool) -> Vec<(PathBuf, u32)> {
    if family == Family::Cjk {
        let weight = if bold { "Bold" } else { "Regular" };
        return vec![
            (
                PathBuf::from(format!(
                    "/usr/share/fonts/opentype/noto/NotoSansCJK-{weight}.ttc"
                )),
                2,
            ),
            (
                PathBuf::from(format!(
                    "/usr/share/fonts/noto-cjk/NotoSansCJK-{weight}.ttc"
                )),
                2,
            ),
            (
                PathBuf::from("/usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"),
                2,
            ),
            (
                PathBuf::from(format!(
                    "/usr/share/fonts/google-noto-cjk/NotoSansCJK-{weight}.ttc"
                )),
                2,
            ),
            (
                PathBuf::from("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"),
                2,
            ),
            ("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc".into(), 0),
        ];
    }
    let variant = match family {
        Family::Mono => "SansMono",
        Family::Serif => "Serif",
        _ => "Sans",
    };
    let weight = if bold { "-Bold" } else { "" };
    let file = format!("DejaVu{variant}{weight}.ttf");
    let liberation = if family == Family::Mono {
        "Mono"
    } else {
        variant
    };
    let face = if bold { "Bold" } else { "Regular" };
    vec![
        (
            PathBuf::from("/usr/share/fonts/truetype/dejavu").join(&file),
            0,
        ),
        (PathBuf::from("/usr/share/fonts/dejavu").join(&file), 0),
        (PathBuf::from("/usr/share/fonts/TTF").join(&file), 0),
        (
            PathBuf::from(format!(
                "/usr/share/fonts/truetype/noto/Noto{variant}-{face}.ttf"
            )),
            0,
        ),
        (
            PathBuf::from(format!("/usr/share/fonts/noto/Noto{variant}-{face}.ttf")),
            0,
        ),
        (
            PathBuf::from(format!(
                "/usr/share/fonts/google-noto-{}/Noto{variant}[wdth,wght].ttf",
                variant.to_lowercase()
            )),
            0,
        ),
        (
            PathBuf::from(format!(
                "/usr/share/fonts/truetype/liberation2/Liberation{liberation}-{face}.ttf"
            )),
            0,
        ),
    ]
}

// Loading a complete CJK font collection can cost > 75 MiB. Read only the
// selected face's outline, mapping and advance tables.
#[derive(Default)]
struct FontFile(HashMap<[u8; 4], Vec<u8>>);
impl FontFile {
    fn load(family: Family, bold: bool) -> Option<Self> {
        candidates(family, bold)
            .into_iter()
            .find_map(|(path, index)| Self::open(path, index))
    }

    fn japanese(bold: bool) -> Option<Self> {
        #[cfg(target_os = "macos")]
        {
            let dir = std::path::Path::new("/System/Library/Fonts");
            let file = if bold {
                "ヒラギノ角ゴシック W6.ttc"
            } else {
                "ヒラギノ角ゴシック W3.ttc"
            };
            Self::open(dir.join(file), 0)
        }
        #[cfg(windows)]
        {
            let dir =
                PathBuf::from(std::env::var_os("WINDIR").unwrap_or_else(|| "C:\\Windows".into()))
                    .join("Fonts");
            let names = if bold {
                ["YuGothB.ttc", "meiryob.ttc"]
            } else {
                ["YuGothM.ttc", "meiryo.ttc"]
            };
            names
                .into_iter()
                .find_map(|name| Self::open(dir.join(name), 0))
        }
        #[cfg(not(any(target_os = "macos", windows)))]
        {
            // In the Noto Sans CJK collection the Japanese face comes first.
            candidates(Family::Cjk, bold)
                .into_iter()
                .find_map(|(path, _)| Self::open(path, 0))
        }
    }

    fn korean(bold: bool) -> Option<Self> {
        #[cfg(target_os = "macos")]
        {
            Self::open(
                "/System/Library/Fonts/AppleSDGothicNeo.ttc".into(),
                u32::from(bold),
            )
        }
        #[cfg(windows)]
        {
            let dir =
                PathBuf::from(std::env::var_os("WINDIR").unwrap_or_else(|| "C:\\Windows".into()))
                    .join("Fonts");
            let name = if bold { "malgunbd.ttf" } else { "malgun.ttf" };
            Self::open(dir.join(name), 0).or_else(|| Self::open(dir.join("malgun.ttf"), 0))
        }
        #[cfg(not(any(target_os = "macos", windows)))]
        {
            // Noto Sans CJK orders the collection JP, KR, SC, TC, HK.
            let weight = if bold { "Bold" } else { "Regular" };
            candidates(Family::Cjk, bold)
                .into_iter()
                .filter(|(_, index)| *index == 2)
                .find_map(|(path, _)| Self::open(path, 1))
                .or_else(|| {
                    Self::open(
                        format!("/usr/share/fonts/truetype/noto/NotoSansKR-{weight}.ttf").into(),
                        0,
                    )
                })
                .or_else(|| Self::open("/usr/share/fonts/truetype/nanum/NanumGothic.ttf".into(), 0))
        }
    }

    fn open(path: PathBuf, index: u32) -> Option<Self> {
        let mut file = File::open(&path).ok()?;
        let mut header = Vec::new();
        file.by_ref().take(65536).read_to_end(&mut header).ok()?;
        #[cfg(target_os = "macos")]
        let index = if path.ends_with("PingFang.ttc") {
            let name = if index == 0 {
                "PingFangSC-Regular"
            } else {
                "PingFangSC-Semibold"
            };
            face_index(&mut file, &header, name)?
        } else if path.ends_with("AppleSDGothicNeo.ttc") {
            let name = if index == 0 {
                "AppleSDGothicNeo-Regular"
            } else {
                "AppleSDGothicNeo-SemiBold"
            };
            face_index(&mut file, &header, name)?
        } else {
            index
        };
        let raw = RawFace::parse(&header, index).ok()?;
        let mut tables = Self::default();
        for record in raw.table_records {
            let tag = record.tag.to_bytes();
            if !matches!(
                &tag,
                b"head"
                    | b"hhea"
                    | b"maxp"
                    | b"cmap"
                    | b"hmtx"
                    | b"loca"
                    | b"glyf"
                    | b"CFF "
                    | b"CFF2"
                    | b"fvar"
                    | b"gvar"
                    | b"avar"
                    | b"HVAR"
                    | b"OS/2"
            ) {
                continue;
            }
            if record.length > 64 * 1024 * 1024 {
                return None;
            }
            file.seek(SeekFrom::Start(record.offset.into())).ok()?;
            let mut data = vec![0; record.length as usize];
            file.read_exact(&mut data).ok()?;
            tables.0.insert(tag, data);
        }
        tables.parse(false)?;
        Some(tables)
    }

    fn parse(&self, bold: bool) -> Option<Face<'_>> {
        let table = |key: &[u8; 4]| self.0.get(key).map(Vec::as_slice);
        let mut face = Face::from_raw_tables(RawFaceTables {
            head: table(b"head")?,
            hhea: table(b"hhea")?,
            maxp: table(b"maxp")?,
            cmap: table(b"cmap"),
            hmtx: table(b"hmtx"),
            loca: table(b"loca"),
            glyf: table(b"glyf"),
            cff: table(b"CFF "),
            cff2: table(b"CFF2"),
            fvar: table(b"fvar"),
            gvar: table(b"gvar"),
            avar: table(b"avar"),
            hvar: table(b"HVAR"),
            os2: table(b"OS/2"),
            ..Default::default()
        })
        .ok()?;
        face.set_variation(Tag::from_bytes(b"wght"), if bold { 625. } else { 440. });
        face.set_variation(Tag::from_bytes(b"opsz"), 20.);
        Some(face)
    }
}

// TTC indices vary across releases. Match the PostScript name before
// reading any large outline table.
#[cfg(target_os = "macos")]
fn face_index(file: &mut File, header: &[u8], desired: &str) -> Option<u32> {
    let mut buf = Vec::new();
    for index in 0..ttf_parser::fonts_in_collection(header)?.min(64) {
        let face = RawFace::parse(header, index).ok()?;
        let record = face
            .table_records
            .into_iter()
            .find(|t| t.tag.to_bytes() == *b"name")?;
        if record.length > 1024 * 1024 {
            return None;
        }
        file.seek(SeekFrom::Start(record.offset.into())).ok()?;
        buf.resize(record.length as usize, 0);
        file.read_exact(&mut buf).ok()?;
        let table = ttf_parser::name::Table::parse(&buf)?;
        if table.names.into_iter().any(|n| {
            n.name_id == ttf_parser::name_id::POST_SCRIPT_NAME
                && (n.name == desired.as_bytes() || n.to_string().as_deref() == Some(desired))
        }) {
            return Some(index);
        }
    }
    None
}

fn font(family: Family, bold: bool) -> Option<&'static Face<'static>> {
    static FILES: [OnceLock<Option<FontFile>>; 10] = [const { OnceLock::new() }; 10];
    static FACES: [OnceLock<Option<Face<'static>>>; 10] = [const { OnceLock::new() }; 10];
    let slot = 2 * family as usize + usize::from(bold);
    // New York and SF Mono can serve both weights from a shared file.
    let variable = cfg!(target_os = "macos")
        && matches!(family, Family::Mono | Family::Serif | Family::Symbols);
    FACES[slot]
        .get_or_init(|| {
            let file = FILES[if variable { slot & !1 } else { slot }]
                .get_or_init(|| FontFile::load(family, bold));
            file.as_ref()?.parse(bold)
        })
        .as_ref()
}

#[derive(Clone, Copy, Eq, PartialEq, Hash)]
enum CjkFace {
    Chinese,
    Japanese,
    Korean,
}

// Keep large CJK source tables only during bursts of new glyphs. A menu-bar
// update can reclaim them after the last dashboard closes, with no timer and
// without touching any already-rasterized text.
#[derive(Default)]
struct CjkFonts {
    files: [OnceLock<Option<FontFile>>; 6],
    last_use: Option<Instant>,
}
impl CjkFonts {
    fn face(&mut self, style: Style, c: char) -> Option<Face<'_>> {
        self.last_use = Some(Instant::now());
        // A language picker and process names can mix scripts in a single frame.
        use CjkFace::*;
        let order = match c {
            '\u{1100}'..='\u{11ff}' | '\u{3130}'..='\u{318f}' | '\u{ac00}'..='\u{d7ff}' => {
                [Korean, Chinese, Japanese]
            }
            _ => match style.cjk {
                Chinese => [Chinese, Japanese, Korean],
                Japanese => [Japanese, Chinese, Korean],
                Korean => [Korean, Chinese, Japanese],
            },
        };
        for family in order {
            let slot = usize::from(style.bold) + 2 * family as usize;
            let file = self.files[slot].get_or_init(|| match family {
                Chinese => FontFile::load(Family::Cjk, style.bold),
                Japanese => FontFile::japanese(style.bold),
                Korean => FontFile::korean(style.bold),
            });
            if let Some(face) = file
                .as_ref()
                .and_then(|file| file.parse(style.bold))
                .filter(|face| face.glyph_index(c).is_some())
            {
                return Some(face);
            }
        }
        None
    }
    fn trim(&mut self, now: Instant) {
        if self
            .last_use
            .is_some_and(|t| now.saturating_duration_since(t) >= Duration::from_secs(15))
        {
            *self = Self::default();
        }
    }
}

pub(super) fn begin_frame() {
    GLYPHS.with_borrow_mut(|cache| cache.cjk.trim(Instant::now()));
}

struct Outline {
    path: Path,
    scale: f32,
    left: i32,
    top: i32,
}
impl Outline {
    fn at(&self, x: f32, y: f32) -> Point {
        Point::new(
            Fixed::from_f32(x * self.scale - self.left as f32),
            Fixed::from_f32(self.top as f32 - y * self.scale),
        )
    }
}
impl OutlineBuilder for Outline {
    fn move_to(&mut self, x: f32, y: f32) {
        self.path.move_to(self.at(x, y));
    }
    fn line_to(&mut self, x: f32, y: f32) {
        self.path.line_to(self.at(x, y));
    }
    fn quad_to(&mut self, u: f32, v: f32, x: f32, y: f32) {
        self.path.quad_to(self.at(u, v), self.at(x, y));
    }
    fn curve_to(&mut self, a: f32, b: f32, c: f32, d: f32, x: f32, y: f32) {
        self.path
            .cubic_to(self.at(a, b), self.at(c, d), self.at(x, y));
    }
    fn close(&mut self) {
        self.path.close();
    }
}

#[derive(Clone, Copy, Eq, PartialEq, Hash)]
struct Style {
    size: i32,
    family: Family,
    bold: bool,
    cjk: CjkFace,
}
impl Style {
    fn new(size: i32, style: &str, scale: i32, language: crate::Language) -> Self {
        Self {
            family: if style.contains("mono") {
                Family::Mono
            } else if style.contains("serif") {
                Family::Serif
            } else {
                Family::Sans
            },
            size: size.clamp(1, 128) * scale.max(1),
            bold: style.contains("bold"),
            cjk: match language {
                crate::Language::Japanese => CjkFace::Japanese,
                crate::Language::Korean => CjkFace::Korean,
                _ => CjkFace::Chinese,
            },
        }
    }
}

#[derive(Default)]
struct Glyph {
    advance: f32,
    left: i32,
    top: i32,
    width: i32,
    height: i32,
    mask: Vec<u8>,
}

impl Glyph {
    fn load(style: Style, c: char, cjk: &mut CjkFonts) -> Option<Self> {
        let size = style.size as f32;
        let find = |family| {
            let face = font(family, style.bold)?;
            Some((face, face.glyph_index(c)?))
        };
        // Keep the upload/download arrows as legible as their tabular values.
        // Some sans faces supply only tiny superscript-sized arrows.
        let primary = if matches!(c, '↑' | '↓') {
            Family::Mono
        } else {
            style.family
        };
        let primary_glyph = find(primary).or_else(|| find(Family::Sans));
        let cjk_face = if primary_glyph.is_none()
            && (c >= '\u{2e80}' || ('\u{1100}'..='\u{11ff}').contains(&c))
        {
            cjk.face(style, c)
        } else {
            None
        };
        let (face, id) = primary_glyph
            .or_else(|| {
                cjk_face
                    .as_ref()
                    .and_then(|face| Some((face, face.glyph_index(c)?)))
            })
            .or_else(|| find(Family::Symbols))
            .or_else(|| {
                let face = font(Family::Sans, false)?;
                Some((face, face.glyph_index('?')?))
            })?;
        let scale = size / f32::from(face.units_per_em());
        let advance = face.glyph_hor_advance(id)? as f32 * scale;
        let Some(bbox) = face.glyph_bounding_box(id) else {
            return Some(Self {
                advance,
                ..Self::default()
            });
        };
        let left = (f32::from(bbox.x_min) * scale).floor() as i32;
        let top = (f32::from(bbox.y_max) * scale).ceil() as i32;
        let width = (f32::from(bbox.x_max) * scale).ceil() as i32 - left;
        let height = top - (f32::from(bbox.y_min) * scale).floor() as i32;
        if !(1..=512).contains(&width) || !(1..=512).contains(&height) {
            return None;
        }
        let mut outline = Outline {
            path: Path::new(),
            scale,
            left,
            top,
        };
        face.outline_glyph(id, &mut outline)?;
        let mut rgba = vec![0; (width * height * 4) as usize];
        {
            let mut target = renderer(&mut rgba, width, height)?;
            target.fill_path(
                &outline.path,
                &Bounds::new(0, 0, width, height),
                &Paint::Color(rgb(0xffffff)),
                255,
                FillRule::NonZero,
            );
            target.flush().ok()?;
        }
        let mask = rgba.chunks_exact(4).map(|p| p[3]).collect();
        Some(Self {
            advance,
            left,
            top,
            width,
            height,
            mask,
        })
    }

    fn stamp(&self, surface: &mut Surface, x: i32, baseline: i32, clip: &Bounds, color: u32) {
        if self.mask.is_empty() {
            return;
        }
        let [_, r, g, b] = color.to_be_bytes();
        let (x, y) = (x + self.left, baseline - self.top);
        let (left, top, right, bottom) = clip.pixel_bounds();
        let start = left.max(x);
        let end = right.min(x + self.width);
        if start >= end {
            return;
        }
        let n = (end - start) as usize;
        for row in top.max(y)..bottom.min(y + self.height) {
            let src = ((row - y) * self.width + start - x) as usize;
            let dest = ((row * surface.width + start) * 4) as usize;
            let pixels = surface.pixels[dest..dest + n * 4].chunks_exact_mut(4);
            for (pixel, &coverage) in pixels.zip(&self.mask[src..src + n]) {
                over(pixel, [r, g, b, coverage]);
            }
        }
    }
}

#[derive(Default)]
struct Cache {
    cjk: CjkFonts,
    masks: HashMap<(Style, char), Glyph>,
    bytes: usize,
}
thread_local! {
    static GLYPHS: RefCell<Cache> = RefCell::default();
}

impl Cache {
    fn get(&mut self, style: Style, c: char) -> &Glyph {
        if self.masks.len() > 4096 || self.bytes > 4 * 1024 * 1024 {
            self.masks.clear();
            self.bytes = 0;
        }
        self.masks.entry((style, c)).or_insert_with(|| {
            let glyph = Glyph::load(style, c, &mut self.cjk).unwrap_or_else(|| Glyph {
                advance: style.size as f32 * 0.6,
                ..Default::default()
            });
            self.bytes += glyph.mask.len();
            glyph
        })
    }

    fn measure(&mut self, style: Style, text: &str, limit: f32) -> (usize, f32) {
        let mut width = 0.;
        for (i, c) in text.char_indices() {
            let advance = self.get(style, c).advance;
            if width + advance > limit {
                return (i, width);
            }
            width += advance;
        }
        (text.len(), width)
    }
}

impl Surface {
    pub(crate) fn measure(&mut self, text: &str, size: i32, style: &str) -> i32 {
        let scale = self.scale.max(1);
        let face = Style::new(size, style, scale, self.language);
        GLYPHS.with_borrow_mut(|cache| {
            (cache.measure(face, text, 65536.).1 / scale as f32).ceil() as i32
        })
    }

    pub(crate) fn text(&mut self, rect: Rect, text: &str, size: i32, color: u32, style: &str) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        if text.is_empty() {
            return;
        }
        let Some(clip) = self.bounds().intersect(&Bounds::new(x, y, w, h)) else {
            return;
        };
        let face = Style::new(size, style, self.scale, self.language);
        GLYPHS.with_borrow_mut(|cache| {
            let (mut end, mut width) = cache.measure(face, text, w as f32);
            let truncated = end < text.len();
            if truncated {
                let dots = cache.get(face, '…').advance;
                (end, width) = cache.measure(face, &text[..end], w as f32 - dots);
                width += dots;
            }
            let gap = (w as f32 - width).max(0.);
            let mut pos = x as f32
                + if style.contains("right") {
                    gap
                } else if style.contains("center") {
                    gap / 2.
                } else {
                    0.
                };
            let baseline = y + (h as f32 * 0.5 + face.size as f32 * 0.355).round() as i32;
            for c in text[..end].chars().chain(truncated.then_some('…')) {
                let glyph = cache.get(face, c);
                glyph.stamp(self, pos.round() as i32, baseline, &clip, color);
                pos += glyph.advance;
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clipped_mask_matches_mirui_indexed_texture() {
        use mirui::render::texture::IndexedFormat;
        let glyph = Glyph {
            width: 16,
            height: 16,
            mask: (0..=255).collect(),
            left: -1,
            top: 10,
            advance: 14.,
        };
        let ink: Vec<u8> = (0..=255).flat_map(|a| [0x2c, 0x69, 0x5f, a]).collect();
        let texture = Texture::from_indexed(&glyph.mask, 16, 16, IndexedFormat::I8, &ink).unwrap();
        let (mut actual, mut expected) = (Surface::default(), Surface::default());
        for alpha in [0, 68, 255] {
            for s in [&mut actual, &mut expected] {
                assert!(s.begin(24, 24, 1, None));
                s.fill([0, 0, 24, 24], 0, 0xfaf9f5, alpha);
            }
            let clip = Bounds::new(3, 4, 18, 16);
            for (x, y) in [(4, 4), (-6, 8), (15, -3), (10, 21)] {
                glyph.stamp(&mut actual, x + 1, y + 10, &clip, 0x2c695f);
                expected.paint(|p, _| {
                    p.draw_image(
                        &texture,
                        &Bounds::new(0, 0, 16, 16),
                        Point::new(x, y),
                        Point::new(16, 16),
                        &clip,
                        255,
                    )
                });
                assert!(actual.pixels() == expected.pixels(), "{x},{y}, {alpha}");
            }
        }
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn japanese_uses_localized_glyphs_and_keeps_the_chinese_option_readable() {
        let mut cache = Cache::default();
        for weight in ["", "bold"] {
            let style = Style::new(13, weight, 2, crate::Language::Japanese);
            let question = cache.get(style, '?').mask.clone();
            for ch in "日本語あアー設定履歴読み込む簡体字简体中文".chars() {
                let glyph = cache.get(style, ch);
                assert!(!glyph.mask.is_empty() && glyph.mask != question, "{ch}");
            }
            let zh = Style::new(13, weight, 2, crate::Language::Chinese);
            assert_ne!(
                cache.get(style, '令').mask.clone(),
                cache.get(zh, '令').mask
            );
        }
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn korean_glyphs_render_in_every_language_and_both_weights() {
        use crate::Language::*;
        let mut cache = Cache::default();
        for lang in [English, Chinese, Japanese, Korean] {
            let normal = Style::new(13, "", 2, lang);
            let bold = Style::new(13, "bold", 2, lang);
            for style in [normal, bold] {
                let question = cache.get(style, '?').mask.clone();
                for ch in "한국어대시보드기록설정".chars() {
                    let glyph = cache.get(style, ch);
                    assert!(
                        !glyph.mask.is_empty() && glyph.mask != question,
                        "{lang:?} {ch}"
                    );
                }
            }
            assert_ne!(
                cache.get(normal, '한').mask.clone(),
                cache.get(bold, '한').mask
            );
        }
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn cjk_tables_can_expire_without_invalidating_glyphs() {
        let mut cache = Cache::default();
        let latin = Style::new(13, "", 2, crate::Language::Chinese);
        assert!(!cache.get(latin, 'A').mask.is_empty());
        assert!(cache.cjk.last_use.is_none());
        let normal = cache.get(latin, '仪').mask.clone();
        let bold = Style::new(13, "bold", 2, crate::Language::Chinese);
        let heavy = cache.get(bold, '表').mask.clone();
        assert_ne!(normal, heavy);
        let last = cache.cjk.last_use.unwrap();
        let loaded: usize = cache
            .cjk
            .files
            .iter()
            .filter_map(|file| file.get()?.as_ref())
            .flat_map(|f| f.0.values())
            .map(Vec::len)
            .sum();
        eprintln!("CJK font table payload before expiry: {loaded} bytes");
        assert!(loaded > 0);
        cache.cjk.trim(last + Duration::from_secs(14));
        assert!(cache.cjk.last_use.is_some());
        cache.cjk.trim(last + Duration::from_secs(15));
        assert!(cache.cjk.files.iter().all(|f| f.get().is_none()));
        assert_eq!(cache.get(latin, '仪').mask, normal);
        assert_eq!(cache.get(bold, '表').mask, heavy);
        assert!(cache.cjk.last_use.is_none());
    }
}
