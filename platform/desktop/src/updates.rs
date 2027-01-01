//! Manual release checks. Use the existing desktop tick to pick up completion.
use peakmon_features::updates::{RELEASES_API, newer};
use std::{
    process::Command,
    sync::mpsc::{Receiver, TryRecvError, channel},
};

#[derive(Default)]
pub enum Update {
    #[default]
    Idle,
    Checking(Receiver<Self>),
    Current,
    Available(String),
    Failed,
}

impl Update {
    pub fn state(&self) -> &'static str {
        match self {
            Self::Idle => "idle",
            Self::Checking(_) => "checking",
            Self::Current => "current",
            Self::Available(_) => "available",
            Self::Failed => "failed",
        }
    }

    pub fn check(&mut self) {
        if matches!(self, Self::Checking(_)) {
            return;
        }
        let (send, recv) = channel();
        *self = Self::Checking(recv);
        // A failed spawn or worker disconnect also reaches the failure state in poll.
        let _ = std::thread::Builder::new().spawn(move || {
            let _ = send.send(check_releases().unwrap_or(Self::Failed));
        });
    }

    pub fn poll(&mut self) {
        if let Self::Checking(recv) = self {
            *self = match recv.try_recv() {
                Ok(result) => result,
                Err(TryRecvError::Disconnected) => Self::Failed,
                Err(TryRecvError::Empty) => return,
            };
        }
    }

    pub fn open(&mut self) {
        #[cfg(any(windows, target_os = "linux"))]
        if let Self::Available(tag) = self {
            let url = format!("https://github.com/crafcat7/Peakmon/releases/tag/{tag}");
            if !crate::host::open_release(&url) {
                *self = Self::Failed;
            }
        }
    }
}

fn check_releases() -> Option<Update> {
    #[cfg(windows)]
    let mut curl = system_curl()?;
    #[cfg(not(windows))]
    let mut curl = Command::new("curl");
    let output = curl
        // Ignore per-user curl configuration and never follow redirects.
        .args(["-q", "--silent", "--fail", "--max-time", "15"])
        .args(["--max-filesize", "8388608", "-A", "Peakmon"])
        .args(["-H", "Accept: application/vnd.github+json", RELEASES_API])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let tag = newer(&output.stdout, env!("CARGO_PKG_VERSION")).ok()?;
    Some(tag.map_or(Update::Current, Update::Available))
}

#[cfg(windows)]
fn system_curl() -> Option<Command> {
    use std::os::windows::{ffi::OsStringExt, process::CommandExt};
    use windows_sys::Win32::System::SystemInformation::GetSystemDirectoryW;

    let mut dir = [0u16; 260];
    // SAFETY: the buffer holds the specified number of UTF-16 code units.
    let n = unsafe { GetSystemDirectoryW(dir.as_mut_ptr(), dir.len() as u32) } as usize;
    if n == 0 || n >= dir.len() {
        return None;
    }
    let system = std::path::PathBuf::from(std::ffi::OsString::from_wide(&dir[..n]));
    let mut cmd = Command::new(system.join("curl.exe"));
    cmd.creation_flags(0x08000000); // CREATE_NO_WINDOW
    Some(cmd)
}
