//! Closed, data-only schema. Serde's struct visitor rejects repeated keys.
use serde::{Deserialize, Serialize};

pub const LIMIT: usize = 16 * 1024;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Palette {
    pub canvas: String,
    pub ink: String,
    pub secondary: String,
    pub divider: String,
    pub accent: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Form {
    Square,
    Pixel,
    Cut,
    Print,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Decoration {
    pub form: Form,
    pub mark: [u16; 16],
}
impl Decoration {
    pub fn pixels(&self) -> impl Iterator<Item = (i32, i32)> + '_ {
        self.mark.iter().enumerate().flat_map(|(y, &bits)| {
            (0..16)
                .filter(move |x| bits & (0x8000 >> x) != 0)
                .map(move |x| (x, y as i32))
        })
    }
}
fn decoration<'de, D: serde::Deserializer<'de>>(d: D) -> Result<Option<Decoration>, D::Error> {
    Decoration::deserialize(d).map(Some)
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pack {
    pub schema: u32,
    pub id: String,
    pub revision: u32,
    pub name: String,
    pub light: Palette,
    pub dark: Palette,
    #[serde(
        default,
        deserialize_with = "decoration",
        skip_serializing_if = "Option::is_none"
    )]
    pub decoration: Option<Decoration>,
}

#[repr(u32)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Error {
    Size = 1,
    Schema,
    Id,
    Name,
    LightColor,
    LightContrast,
    DarkColor,
    DarkContrast,
}

pub fn rgb(hex: &str) -> Option<u32> {
    let digits = hex.strip_prefix('#')?;
    (digits.len() == 6 && digits.bytes().all(|c| c.is_ascii_hexdigit()))
        .then(|| u32::from_str_radix(digits, 16).ok())
        .flatten()
}
fn luminance(c: u32) -> f64 {
    let linear = |shift: u32| {
        let x = f64::from((c >> shift) & 255) / 255.0;
        if x <= 0.04045 {
            x / 12.92
        } else {
            ((x + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
}

pub fn contrast(one: u32, two: u32) -> f64 {
    let (a, b) = (luminance(one), luminance(two));
    (a.max(b) + 0.05) / (a.min(b) + 0.05)
}

pub fn parse(bytes: &[u8]) -> Result<Pack, Error> {
    if bytes.len() > LIMIT {
        return Err(Error::Size);
    }
    let p: Pack = serde_json::from_slice(bytes).map_err(|_| Error::Schema)?;
    if p.revision == 0
        || !matches!((p.schema, &p.decoration), (1, None) | (2, Some(_)))
        || p.decoration
            .as_ref()
            .is_some_and(|d| !(8..=224).contains(&d.pixels().count()))
    {
        return Err(Error::Schema);
    }
    if p.id.len() > 80
        || !p.id.contains('.')
        || p.id.starts_with("peakmon.")
        || !p.id.split('.').all(|part| {
            !part.is_empty()
                && part
                    .bytes()
                    .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
        })
    {
        return Err(Error::Id);
    }
    if p.name.len() > 64 || p.name.trim().is_empty() || p.name.chars().any(char::is_control) {
        return Err(Error::Name);
    }
    for (colors, bad, contrast) in [
        (&p.light, Error::LightColor, Error::LightContrast),
        (&p.dark, Error::DarkColor, Error::DarkContrast),
    ] {
        let bg = rgb(&colors.canvas).ok_or(bad)?;
        rgb(&colors.divider).ok_or(bad)?;
        rgb(&colors.accent).ok_or(bad)?;
        for value in [&colors.ink, &colors.secondary] {
            let fg = rgb(value).ok_or(bad)?;
            if self::contrast(bg, fg) < 4.5 {
                return Err(contrast);
            }
        }
    }
    Ok(p)
}

#[cfg(test)]
mod tests {
    use super::*;
    const FILE: &str = include_str!("../../../tests/contract/paper.peaktheme.json");
    #[test]
    fn bounded_templates_have_no_code_or_path_fields() {
        let mut theme: serde_json::Value = serde_json::from_str(FILE).unwrap();
        let check = |v: &serde_json::Value| parse(v.to_string().as_bytes());
        theme["decoration"] =
            serde_json::json!({"form":"square","mark":[65535,0,1,0,1,0,1,0,1,0,1,0,1,0,1,65535]});
        assert_eq!(check(&theme).unwrap_err(), Error::Schema);
        theme["schema"] = 2.into();
        let valid = check(&theme).unwrap();
        assert_eq!(valid.decoration.as_ref().unwrap().pixels().count(), 39);
        assert_eq!(parse(&serde_json::to_vec(&valid).unwrap()).unwrap(), valid);
        for key in ["file", "code", "url", "mirx", "font"] {
            let mut bad = theme.clone();
            bad["decoration"][key] = "a".into();
            assert_eq!(check(&bad).unwrap_err(), Error::Schema);
        }
        for mark in [vec![1; 15], vec![0; 16], vec![1; 17], vec![65536; 16]] {
            theme["decoration"]["mark"] = serde_json::json!(mark);
            assert_eq!(check(&theme).unwrap_err(), Error::Schema)
        }
    }
    #[test]
    fn verify_palette_boundaries() {
        parse(FILE.as_bytes()).unwrap();
        for (from, to, why) in [
            ("org.example.paper", "peakmon.default", Error::Id),
            ("#FAF9F5", "#141413", Error::LightContrast),
            ("#F39A7F", "#F3-77F", Error::DarkColor),
            (
                "\"schema\": 1",
                "\"schema\": 1, \"schema\": 1",
                Error::Schema,
            ),
            (
                "\"schema\": 1",
                "\"schema\": 1, \"script\": true",
                Error::Schema,
            ),
            ("\"revision\": 1", "\"revision\": 0", Error::Schema),
            ("Paper", "  ", Error::Name),
        ] {
            assert_eq!(parse(FILE.replace(from, to).as_bytes()).unwrap_err(), why);
        }
        assert_eq!(parse(&vec![0; LIMIT + 1]).unwrap_err(), Error::Size);
    }
}
