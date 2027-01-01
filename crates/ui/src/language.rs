//! Language shared by hosts and the mirui scene. Only codes cross the wire.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Language {
    #[default]
    English,
    Chinese,
    Japanese,
    Korean,
}

impl Language {
    pub fn from_code(code: &str) -> Self {
        // Accept BCP 47 tags and POSIX locales as well as stored short codes.
        let primary = code.split(['-', '_', '.', '@']).next().unwrap_or_default();
        match primary {
            s if s.eq_ignore_ascii_case("zh") => Self::Chinese,
            s if s.eq_ignore_ascii_case("ja") => Self::Japanese,
            s if s.eq_ignore_ascii_case("ko") => Self::Korean,
            _ => Self::English,
        }
    }

    pub fn code(self) -> &'static str {
        match self {
            Self::English => "en",
            Self::Chinese => "zh",
            Self::Japanese => "ja",
            Self::Korean => "ko",
        }
    }

    pub fn text(
        self,
        en: &'static str,
        zh: &'static str,
        ja: &'static str,
        ko: &'static str,
    ) -> &'static str {
        match self {
            Self::English => en,
            Self::Chinese => zh,
            Self::Japanese => ja,
            Self::Korean => ko,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::Language;

    #[test]
    fn locales_round_trip_as_supported_language_codes() {
        for (locale, code) in [
            ("ko-KR", "ko"),
            ("KO_KR.UTF-8", "ko"),
            ("ko@variant", "ko"),
            ("zh-Hans", "zh"),
            ("ja_JP", "ja"),
            ("en-US", "en"),
            ("kok-IN", "en"),
            ("", "en"),
        ] {
            let language = Language::from_code(locale);
            assert_eq!(language.code(), code);
            assert_eq!(Language::from_code(code), language);
        }
    }
}
