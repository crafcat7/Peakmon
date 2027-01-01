//! Version selection for a user-initiated check, independent of the host HTTP client.

use semver::Version;
use serde_json::Value;

pub const RELEASES_API: &str = "https://api.github.com/repos/crafcat7/Peakmon/releases?per_page=30";

#[derive(Debug, PartialEq, Eq)]
pub struct InvalidRelease;

fn version(tag: &str, body: &Value) -> Option<Version> {
    // Older Peakmon tags are dates. Only the release's Version row has precedence.
    let value = if tag.len() == 8 && tag.bytes().all(|b| b.is_ascii_digit()) {
        body.as_str()?.lines().find_map(|line| {
            let mut cells = line.trim().strip_prefix('|')?.split('|').map(str::trim);
            if cells.next()?.eq_ignore_ascii_case("Version") {
                return Some(cells.next()?.trim_matches('`'));
            }
            None
        })?
    } else {
        tag
    };
    Version::parse(value.strip_prefix('v').unwrap_or(value)).ok()
}

/// Returns a single safe path segment for Peakmon's release page. Hosts never
/// navigate to a URL supplied by the response.
pub fn newer(releases: &[u8], current: &str) -> Result<Option<String>, InvalidRelease> {
    let mut best = Version::parse(current).map_err(|_| InvalidRelease)?;
    let allow_preview = !best.pre.is_empty();
    let releases: Vec<Value> = serde_json::from_slice(releases).map_err(|_| InvalidRelease)?;
    let mut selected = None;
    let mut recognized = releases.is_empty();
    for release in &releases {
        if release["draft"] == true {
            recognized = true;
            continue;
        }
        let (Some(tag), Some(preview)) = (
            release["tag_name"].as_str(),
            release["prerelease"].as_bool(),
        ) else {
            continue;
        };
        if release["draft"] != false || tag.len() > 128 {
            continue;
        }
        let Some(candidate) = version(tag, &release["body"]) else {
            continue;
        };
        recognized = true;
        if !allow_preview && (preview || !candidate.pre.is_empty()) {
            continue;
        }
        if candidate.cmp_precedence(&best).is_gt() {
            best = candidate;
            selected = Some(tag.to_owned());
        }
    }
    recognized.then_some(selected).ok_or(InvalidRelease)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn date_tags_use_release_version_and_never_trigger_a_downgrade() {
        let feed = br#"[{"tag_name":"20261229","draft":false,"prerelease":false,
            "body":"| Version | 1.7.2 |\r\n| Build | 20261229 |"}]"#;
        assert_eq!(newer(feed, "2.0.0-alpha"), Ok(None));
        assert_eq!(newer(feed, "1.7.1"), Ok(Some("20261229".into())));
    }

    #[test]
    fn prereleases_are_opt_in_and_sorted_by_semantic_precedence() {
        let feed = br#"[
            {"tag_name":"v2.0.0-alpha.10","draft":false,"prerelease":true},
            {"tag_name":"v3.0.0","draft":true,"prerelease":false},
            {"tag_name":"v2.0.0-alpha.2","draft":false,"prerelease":false},
            {"tag_name":"v1.9.0+123","draft":false,"prerelease":false}
        ]"#;
        assert_eq!(
            newer(feed, "2.0.0-alpha"),
            Ok(Some("v2.0.0-alpha.10".into()))
        );
        assert_eq!(newer(feed, "1.9.0"), Ok(None));
        let stable = br#"[{"tag_name":"2.0.0","draft":false,"prerelease":false}]"#;
        assert_eq!(newer(stable, "2.0.0-rc.2"), Ok(Some("2.0.0".into())));
    }

    #[test]
    fn invalid_feeds_are_not_reported_as_current() {
        assert_eq!(newer(b"[]", "2.0.0-alpha"), Ok(None));
        assert_eq!(newer(b"{}", "2.0.0-alpha"), Err(InvalidRelease));
        let feed = br#"[{"tag_name":"../v3.0.0","draft":false,"prerelease":false,
            "body":"| Version | 3.0.0 |"}]"#;
        assert_eq!(newer(feed, "2.0.0-alpha"), Err(InvalidRelease));
    }
}
