use std::{env, io, path::PathBuf, process::Command};

fn main() {
    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    println!("cargo:rerun-if-changed=../windows/peakmon.ico");
    println!("cargo:rerun-if-changed=../windows/peakmon.rc");
    println!("cargo:rerun-if-env-changed=WINDRES");
    println!("cargo:rerun-if-env-changed=RC");
    let arch = env::var("CARGO_CFG_TARGET_ARCH").unwrap();
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let (mut cmd, resource) = if env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
        let rc = env::var_os("RC").map(PathBuf::from);
        #[cfg(windows)]
        let rc = rc.or_else(|| {
            find_msvc_tools::find_windows_sdk(&arch)?
                .path()
                .map(|dir| dir.join("rc.exe"))
                .find(|p| p.is_file())
        });
        let res = out.join("peakmon.res");
        let mut cmd = Command::new(rc.unwrap_or_else(|| "rc.exe".into()));
        cmd.args(["/nologo", "/fo"]).arg(&res).arg("peakmon.rc");
        (cmd, res)
    } else {
        let tool = env::var_os("WINDRES").unwrap_or_else(|| {
            if cfg!(windows) {
                "windres".into()
            } else {
                format!("{arch}-w64-mingw32-windres").into()
            }
        });
        let obj = out.join("peakmon.o");
        let mut cmd = Command::new(tool);
        cmd.args(["-i", "peakmon.rc", "-o"]).arg(&obj);
        (cmd, obj)
    };
    match cmd.current_dir("../windows").status() {
        // Keep SDK-free cross-target type checks working. A link still requires the object.
        Err(e) if !cfg!(windows) && e.kind() == io::ErrorKind::NotFound => {
            println!(
                "cargo:warning=Windows resource compiler unavailable for {arch}. Set RC or WINDRES to link."
            );
            println!("cargo:rerun-if-env-changed=PATH");
        }
        result => assert!(result.expect("Windows resource compiler").success()),
    }
    println!(
        "cargo:rustc-link-arg-bin=peakmon-desktop={}",
        resource.display()
    );
}
