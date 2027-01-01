use peakmon_model::CpuTicks;

pub fn read() -> Option<CpuTicks> {
    use std::io::{BufRead, BufReader};
    let mut text = String::new();
    BufReader::new(std::fs::File::open("/proc/stat").ok()?)
        .read_line(&mut text)
        .ok()?;
    parse(&text)
}
fn parse(text: &str) -> Option<CpuTicks> {
    let mut fields = text.split_ascii_whitespace();
    if fields.next()? != "cpu" {
        return None;
    }
    let mut n = || fields.next()?.parse::<u64>().ok();
    let user = n()?;
    let nice = n()?;
    let kernel = n()?;
    let idle = n()?.checked_add(n()?)?;
    // irq, softirq and steal. Guest counters are already included in user/nice.
    let system = kernel
        .checked_add(n()?)?
        .checked_add(n()?)?
        .checked_add(n()?)?;
    Some(CpuTicks {
        user,
        nice,
        system,
        idle,
    })
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn no_guest_double_count() {
        assert_eq!(
            parse("cpu 100 12 21 900 15 2 4 5 22 7"),
            Some(CpuTicks {
                user: 100,
                nice: 12,
                system: 32,
                idle: 915
            })
        );
        assert!(parse("cpu0 12").is_none());
        assert!(parse("cpu 2 3").is_none());
    }
}
