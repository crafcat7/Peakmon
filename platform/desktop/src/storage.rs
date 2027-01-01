//! One local writer per profile. Never record process names, paths or window titles.
use crate::scene::{BarOrder, Desktop};
use fs2::FileExt;
use peakmon_theme::{Pack, parse};
use peakmon_ui::Language;
use rusqlite::{Connection, params};
use std::{
    fs::{self, File},
    path::{Path, PathBuf},
};

pub const METRICS: usize = 7;
pub type Measurements = [Option<f64>; METRICS];
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const DAY: u64 = 86_400_000;
pub struct Store {
    db: Connection,
    wake: PathBuf,
    next_trim: u64,
    _lease: File,
}

pub fn directory() -> Option<PathBuf> {
    if let Some(path) = std::env::var_os("PEAKMON_DATA_DIR") {
        return Some(PathBuf::from(path));
    }
    if cfg!(windows) {
        std::env::var_os("LOCALAPPDATA").map(PathBuf::from)
    } else {
        std::env::var_os("XDG_DATA_HOME")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|v| PathBuf::from(v).join(".local/share")))
    }
    .map(|v| v.join("peakmon-2"))
}

impl Store {
    /// A second launcher requests the existing host to show its dashboard.
    pub fn open(path: &Path) -> Result<Option<Self>> {
        fs::create_dir_all(path)?;
        let wake = path.join("show-dashboard");
        let lease = File::options()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(path.join("writer.lock"))?;
        if let Err(e) = lease.try_lock_exclusive() {
            if e.kind() == std::io::ErrorKind::WouldBlock || e.raw_os_error() == Some(33) {
                let _ = File::options().write(true).create_new(true).open(wake);
                return Ok(None);
            }
            return Err(e.into());
        }
        let db = Connection::open(path.join("desktop-v1.sqlite"))?;
        db.execute_batch("PRAGMA journal_mode=WAL;
             PRAGMA synchronous=NORMAL;
             CREATE TABLE IF NOT EXISTS samples(ms INTEGER PRIMARY KEY,cpu REAL,mem REAL,rx REAL,tx REAL,gpu REAL,watts REAL,temp REAL);
             CREATE TABLE IF NOT EXISTS themes(id TEXT PRIMARY KEY, json BLOB NOT NULL);
             CREATE TABLE IF NOT EXISTS prefs(id INTEGER PRIMARY KEY CHECK(id=1), dark INTEGER, zh INTEGER, selected TEXT, pending TEXT, language TEXT, bar TEXT);")?;
        // Older profiles only have a Chinese/English flag. Preserve the original
        // row and any selected theme, and consult the flag until the next save.
        for column in ["language", "bar"] {
            if !db
                .prepare("SELECT * FROM prefs")?
                .column_names()
                .contains(&column)
            {
                db.execute(&format!("ALTER TABLE prefs ADD COLUMN {column} TEXT"), [])?;
            }
        }
        // Retain the last acknowledged theme when a preview did not finish.
        db.execute(
            "UPDATE prefs SET pending=NULL WHERE pending IS NOT NULL",
            [],
        )?;
        Ok(Some(Self {
            db,
            wake,
            next_trim: 0,
            _lease: lease,
        }))
    }
    pub fn wake_requested(&self) -> bool {
        fs::remove_file(&self.wake).is_ok()
    }
    pub fn load(&mut self, app: &mut Desktop, now: u64) -> Result<()> {
        self.trim(now)?;
        let mut query = self
            .db
            .prepare("SELECT * FROM samples WHERE ms>=? AND ms<=? ORDER BY ms")?;
        let mut rows = query.query(params![now.saturating_sub(DAY), now])?;
        while let Some(row) = rows.next()? {
            let ms = row.get::<_, u64>(0)?;
            let mut values = [None; METRICS];
            for (i, v) in values.iter_mut().enumerate() {
                *v = row.get(i + 1)?;
            }
            app.record(ms, values);
        }
        app.discontinuity();
        let mut packs = self
            .db
            .prepare("SELECT json FROM themes WHERE length(json)<=16384 ORDER BY id")?;
        for bytes in packs.query_map([], |row| row.get::<_, Vec<u8>>(0))? {
            if let Ok(pack) = parse(&bytes?) {
                app.packs.push(pack);
            }
        }
        use rusqlite::OptionalExtension;
        let prefs = self
            .db
            .query_row(
                "SELECT dark, COALESCE(language, CASE WHEN zh THEN 'zh' ELSE 'en' END),
                        selected, COALESCE(bar, '') FROM prefs WHERE id=1",
                [],
                |r| {
                    Ok((
                        r.get::<_, bool>(0)?,
                        Language::from_code(&r.get::<_, String>(1)?),
                        r.get::<_, Option<String>>(2)?,
                        BarOrder::restore(&r.get::<_, String>(3)?),
                    ))
                },
            )
            .optional()?;
        if let Some((dark, language, id, bar)) = prefs {
            app.dark = dark;
            app.language = language;
            app.bar = bar;
            app.selected = id.filter(|id| app.packs.iter().any(|p| p.id == *id));
        }
        Ok(())
    }
    fn trim(&mut self, ms: u64) -> Result<()> {
        if ms >= self.next_trim {
            self.db.execute(
                "DELETE FROM samples WHERE ms<? OR ms>?",
                params![ms.saturating_sub(DAY), ms],
            )?;
            self.next_trim = ms + 60_000;
        }
        Ok(())
    }
    pub fn sample(
        &mut self,
        ms: u64,
        [cpu, mem, rx, tx, gpu, watts, temp]: Measurements,
    ) -> Result<()> {
        self.trim(ms)?;
        self.db
            .prepare_cached("INSERT OR IGNORE INTO samples VALUES(?,?,?,?,?,?,?,?)")?
            .execute(params![ms, cpu, mem, rx, tx, gpu, watts, temp])?;
        Ok(())
    }
    pub fn save(
        &mut self,
        dark: bool,
        language: Language,
        bar: &BarOrder,
        selected: Option<&str>,
        apply: Option<&Pack>,
        remove: Option<&str>,
    ) -> Result<()> {
        let tx = self.db.transaction()?;
        let zh = language == Language::Chinese;
        let bar = bar.ids().join(",");
        tx.execute(
            "INSERT OR IGNORE INTO prefs(id,dark,zh,language,bar) VALUES(1,?,?,?,?)",
            params![dark, zh, language.code(), bar],
        )?;
        if let Some(pack) = apply {
            // Staging includes the entire pack so replacing an ID cannot destroy its prior revision.
            let bytes = serde_json::to_vec(pack)?;
            parse(&bytes).map_err(|_| "invalid theme")?;
            tx.execute("UPDATE prefs SET pending=? WHERE id=1", params![bytes])?;
        } else {
            if let Some(id) = remove {
                tx.execute("DELETE FROM themes WHERE id=?", [id])?;
            }
            tx.execute(
                "UPDATE prefs SET dark=?,zh=?,language=?,bar=?,selected=?,pending=NULL WHERE id=1",
                params![dark, zh, language.code(), bar, selected],
            )?;
        }
        tx.commit()?;
        Ok(())
    }
    pub fn confirm(&mut self) -> Result<()> {
        let tx = self.db.transaction()?;
        let pending: Option<Vec<u8>> =
            tx.query_row("SELECT pending FROM prefs WHERE id=1", [], |r| r.get(0))?;
        if let Some(json) = pending {
            let pack = parse(&json).map_err(|_| "invalid staged theme")?;
            tx.execute(
                "INSERT OR REPLACE INTO themes VALUES(?,?)",
                params![pack.id, json],
            )?;
            tx.execute(
                "UPDATE prefs SET selected=?,pending=NULL WHERE id=1",
                [pack.id],
            )?;
        }
        tx.commit()?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scene::{Action, Page};
    #[test]
    fn old_preferences_keep_theme_and_appearance_when_switching_languages() {
        let root = std::env::temp_dir().join(format!(
            "pm-language-{}-{}",
            std::process::id(),
            crate::session::now_ms()
        ));
        fs::create_dir(&root).unwrap();
        let db = Connection::open(root.join("desktop-v1.sqlite")).unwrap();
        db.execute_batch("CREATE TABLE prefs(id INTEGER PRIMARY KEY CHECK(id=1), dark INTEGER, zh INTEGER, selected TEXT, pending TEXT);
                          CREATE TABLE themes(id TEXT PRIMARY KEY, json BLOB NOT NULL);
                          INSERT INTO prefs VALUES(1,1,1,'org.example.paper',NULL);").unwrap();
        db.execute(
            "INSERT INTO themes VALUES('org.example.paper',?)",
            [include_bytes!("../../../tests/contract/paper.peaktheme.json").as_slice()],
        )
        .unwrap();
        drop(db);
        for (language, next) in [
            (Language::Chinese, Some(Language::Japanese)),
            (Language::Japanese, Some(Language::Korean)),
            (Language::Korean, Some(Language::English)),
            (Language::English, None),
        ] {
            let mut app = Desktop::default();
            let mut store = Store::open(&root).unwrap().unwrap();
            store.load(&mut app, DAY).unwrap();
            assert_eq!(app.language, language);
            assert!(app.dark);
            assert_eq!(app.active().unwrap().id, "org.example.paper");
            app.store = Some(store);
            if language == Language::Chinese {
                assert_eq!(app.bar.ids(), ["cpuPercent", "memoryPercent", "download"]);
                app.dispatch(Action::BarToggle(3));
                app.dispatch(Action::BarMove(3, 2));
            } else {
                assert_eq!(
                    app.bar.ids(),
                    ["cpuPercent", "memoryPercent", "upload", "download"]
                );
            }
            if let Some(next) = next {
                app.dispatch(Action::SetLanguage(next));
            }
        }
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn durable_buckets_exclusive_relaunch_and_theme_recovery() {
        let root = std::env::temp_dir().join(format!(
            "pm-store-{}-{}",
            std::process::id(),
            crate::session::now_ms()
        ));
        let mut s = Store::open(&root).unwrap().unwrap();
        assert!(Store::open(&root).unwrap().is_none());
        assert!(s.wake_requested() && !s.wake_requested());
        let cutoff = DAY * 2;
        for (t, x) in [
            (1, Some(73.)),
            (cutoff - 70000, Some(0.)),
            (cutoff - 4000, None),
            (cutoff - 2000, Some(39.)),
            (cutoff - 1000, Some(61.)),
        ] {
            let mut values = [None; METRICS];
            values[0] = x;
            s.sample(t, values).unwrap();
        }
        let pack = parse(include_bytes!(
            "../../../tests/contract/paper.peaktheme.json"
        ))
        .unwrap();
        let bar = BarOrder::default();
        s.save(true, Language::Chinese, &bar, None, Some(&pack), None)
            .unwrap();
        s.confirm().unwrap();
        let mut next = pack.clone();
        next.revision += 1;
        s.save(true, Language::Chinese, &bar, None, Some(&next), None)
            .unwrap();
        drop(s);
        let mut app = Desktop::default();
        let mut s = Store::open(&root).unwrap().unwrap();
        s.load(&mut app, cutoff).unwrap();
        assert!(app.dark && app.language == Language::Chinese);
        assert_eq!(app.active(), Some(&pack));
        assert_eq!(app.series[0].window(cutoff, 3600).len(), 3);
        let a = app.series[0].window(cutoff, 21600).last().unwrap();
        assert_eq!((a.min, a.mean, a.max, a.count), (39., 50., 61., 2));
        assert!(a.gap);
        app.store = Some(s);
        app.dispatch(Action::Open(Page::Settings));
        app.dispatch(Action::Remove);
        drop(app);
        let mut app = Desktop::default();
        let mut s = Store::open(&root).unwrap().unwrap();
        s.load(&mut app, cutoff).unwrap();
        assert!(app.packs.is_empty());
        drop(s);
        fs::remove_dir_all(root).unwrap();
    }
}
