//! Treat all kernel interfaces as optional. No elevated privileges or device writes.
use crate::session::Sensors;
use peakmon_engine::resources::Network;
use std::{
    collections::HashMap,
    fs,
    io::Read,
    path::{Path, PathBuf},
};

fn paths(dir: impl AsRef<Path>) -> impl Iterator<Item = PathBuf> {
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
}
fn value(path: impl AsRef<Path>) -> Option<u64> {
    fs::read_to_string(path).ok()?.trim().parse().ok()
}

pub fn network(ms: u64) -> (Vec<u64>, Network) {
    network_in(Path::new("/sys/class/net"), ms)
}
fn network_in(root: &Path, ms: u64) -> (Vec<u64>, Network) {
    let mut interfaces = vec![];
    let mut n = Network {
        at_ms: ms,
        ..Default::default()
    };
    for p in paths(root) {
        // Include virtio NICs in virtual machines. Exclude loopback, bridges and VPN duplicates.
        if !p.join("device").exists() {
            continue;
        }
        if let (Some(rx), Some(tx), Some(index)) = (
            value(p.join("statistics/rx_bytes")),
            value(p.join("statistics/tx_bytes")),
            value(p.join("ifindex")),
        ) {
            interfaces.push(index);
            n.rx = n.rx.saturating_add(rx);
            n.tx = n.tx.saturating_add(tx);
        }
    }
    interfaces.sort_unstable();
    (interfaces, n)
}
pub fn threads(counts: &mut HashMap<u32, u32>) {
    counts.clear();
    let mut status = String::new();
    counts.extend(paths("/proc").filter_map(|mut path| {
        let pid = path.file_name()?.to_str()?.parse::<u32>().ok()?;
        path.push("status");
        status.clear();
        fs::File::open(path)
            .ok()?
            .read_to_string(&mut status)
            .ok()?;
        let count = status
            .lines()
            .find_map(|s| s.strip_prefix("Threads:")?.trim().parse::<u32>().ok())?;
        Some((pid, count))
    }));
}
pub fn displayed() -> Option<u64> {
    None
}

#[derive(Default)]
pub struct Reader {
    energy: HashMap<PathBuf, (u64, u64)>,
}
impl Reader {
    pub fn read(&mut self, ms: u64) -> Sensors {
        self.read_at(Path::new("/sys/class"), ms)
    }
    fn read_at(&mut self, root: &Path, ms: u64) -> Sensors {
        let battery = paths(root.join("power_supply"))
            .filter(|p| {
                fs::read_to_string(p.join("type")).is_ok_and(|s| s.trim() == "Battery")
                    && value(p.join("present")) != Some(0)
            })
            .find_map(|p| value(p.join("capacity")).filter(|x| *x <= 100))
            .map(|x| x as f64);
        let gpu = paths(root.join("drm"))
            .filter(|p| {
                p.file_name()
                    .and_then(|s| s.to_str())
                    .and_then(|s| s.strip_prefix("card"))
                    .is_some_and(|s| s.parse::<u32>().is_ok())
            })
            .filter_map(|p| value(p.join("device/gpu_busy_percent")).filter(|x| *x <= 100))
            .max()
            .map(|x| x as f64);
        let mut data = Sensors {
            battery,
            gpu,
            ..Default::default()
        };
        for sensor in paths(root.join("hwmon")) {
            let name = fs::read_to_string(sensor.join("name")).unwrap_or_default();
            let cpu = matches!(
                name.trim(),
                "coretemp" | "k10temp" | "zenpower" | "cpu_thermal" | "cpu_thermal_zone"
            );
            for path in paths(&sensor) {
                let Some(key) = path
                    .file_name()
                    .and_then(|s| s.to_str())
                    .and_then(|s| s.strip_suffix("_input"))
                else {
                    continue;
                };
                if cpu && key.starts_with("temp") {
                    if let Some(t) = value(&path).filter(|x| *x > 0 && *x < 150000) {
                        data.temperature =
                            Some(data.temperature.unwrap_or(0.).max(t as f64 / 1000.));
                    }
                } else if key.starts_with("fan") {
                    if let Some(v) = value(&path).filter(|x| *x <= 60000) {
                        data.fan = Some(data.fan.unwrap_or(0.).max(v as f64));
                    }
                }
            }
        }
        let mut next = HashMap::new();
        let mut sum = Some(0u64);
        for p in paths(root.join("powercap")) {
            if !fs::read_to_string(p.join("name")).is_ok_and(|s| s.starts_with("package-")) {
                continue;
            }
            let Some(energy) = value(p.join("energy_uj")) else {
                sum = None;
                continue;
            };
            let delta = self.energy.get(&p).and_then(|&(t, last)| {
                if !(1..=12_000).contains(&ms.checked_sub(t)?) {
                    return None;
                }
                energy.checked_sub(last).or_else(|| {
                    value(p.join("max_energy_range_uj"))?
                        .checked_sub(last)?
                        .checked_add(energy)
                })
            });
            sum = sum.zip(delta).and_then(|(a, b)| a.checked_add(b));
            next.insert(p, (ms, energy));
        }
        if let Some(&(then, _)) = self
            .energy
            .values()
            .next()
            .filter(|_| next.len() == self.energy.len())
        {
            data.watts = sum
                .map(|uj| uj as f64 / 1000. / ms.saturating_sub(then).max(1) as f64)
                .filter(|w| *w < 10000.);
        }
        self.energy = next;
        data
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn device_limits_duplicate_interfaces_and_wrapping_energy() {
        let dir = std::env::temp_dir().join(format!(
            "pm-sysfs-{}-{}",
            std::process::id(),
            crate::session::now_ms()
        ));
        let file = |s: &str, v: &str| {
            let path = dir.join(s);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, v).unwrap()
        };
        for (key, v) in [
            ("power_supply/BAT0/type", "Battery\n"),
            ("power_supply/BAT0/capacity", "74"),
            ("drm/card0/device/gpu_busy_percent", "30"),
            ("hwmon/chip/name", "coretemp"),
            ("hwmon/chip/temp1_input", "41000"),
            ("hwmon/chip/fan1_input", "810"),
            ("powercap/cpu/name", "package-0"),
            ("powercap/cpu/max_energy_range_uj", "100000000"),
            ("powercap/cpu/energy_uj", "90000000"),
            ("net/eth0/ifindex", "1"),
            ("net/eth0/statistics/rx_bytes", "400"),
            ("net/eth0/statistics/tx_bytes", "250"),
            ("net/eth0/device/test", ""),
            ("net/bridge/ifindex", "2"),
            ("net/bridge/statistics/rx_bytes", "400"),
            ("net/bridge/statistics/tx_bytes", "250"),
        ] {
            file(key, v)
        }
        let mut reader = Reader::default();
        let a = reader.read_at(&dir, 1000);
        assert_eq!(
            (a.gpu, a.temperature, a.fan, a.battery, a.watts),
            (Some(30.), Some(41.), Some(810.), Some(74.), None)
        );
        file("powercap/cpu/energy_uj", "30000000");
        file("power_supply/BAT0/capacity", "255");
        let b = reader.read_at(&dir, 3000);
        assert_eq!((b.watts, b.battery), (Some(20.), None));
        let (n, data) = network_in(&dir.join("net"), 1);
        assert_eq!((n.len(), data.rx, data.tx), (1, 400, 250));
        fs::remove_dir_all(dir).unwrap();
    }
}
