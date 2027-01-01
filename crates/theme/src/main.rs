use std::{env, fs::File, io::Read, process::ExitCode};
fn main() -> ExitCode {
    let mut result = ExitCode::SUCCESS;
    for name in env::args_os().skip(1) {
        let mut bytes = Vec::new();
        let check = File::open(&name)
            .and_then(|f| {
                f.take(peakmon_theme::LIMIT as u64 + 1)
                    .read_to_end(&mut bytes)
            })
            .map_err(|e| e.to_string())
            .and_then(|_| peakmon_theme::parse(&bytes).map_err(|e| format!("{e:?}")));
        match check {
            Ok(p) => println!("{} v{} ({})", p.id, p.revision, p.name),
            Err(e) => {
                eprintln!("{name:?}: {e}");
                result = ExitCode::FAILURE;
            }
        }
    }
    result
}
