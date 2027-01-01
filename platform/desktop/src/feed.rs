use crate::{
    cpu,
    scene::{Desktop, Page, Quick},
    sensors,
    session::now_ms,
};
use peakmon_engine::{
    CpuStream,
    resources::{Network, rates, usage},
};
use peakmon_features::Demand;
use peakmon_model::CpuState;
use std::{collections::HashMap, path::PathBuf, time::Instant};
use sysinfo::{
    DiskRefreshKind, Disks, MemoryRefreshKind, ProcessRefreshKind, ProcessesToUpdate, System,
};

pub struct Feed {
    start: Instant,
    stream: CpuStream,
    previous: Option<(Vec<u64>, Network)>,
    sys: System,
    reader: sensors::Reader,
    disks: Disks,
    root: PathBuf,
    threads: HashMap<u32, u32>,
    sensor_due: u64,
    process_due: u64,
}

impl Default for Feed {
    fn default() -> Self {
        Self {
            start: Instant::now(),
            stream: CpuStream::new(3000),
            previous: None,
            sys: System::new(),
            reader: Default::default(),
            disks: Disks::new(),
            root: if cfg!(windows) {
                format!(
                    "{}\\",
                    std::env::var("SystemDrive").unwrap_or_else(|_| "C:".into())
                )
                .into()
            } else {
                "/".into()
            },
            threads: HashMap::new(),
            sensor_due: 0,
            process_due: 0,
        }
    }
}
impl Feed {
    pub fn poll(&mut self, app: &mut Desktop) {
        app.tick();
        let now = now_ms();
        if now < app.now || now.saturating_sub(app.now) > 10000 {
            self.previous = None;
            self.stream.reset();
            self.sensor_due = 0;
            self.process_due = 0;
            app.discontinuity();
        }
        let detailed = app.page == Page::Overview;
        let quick = app.page == Page::Quick && app.quick == Quick::Processes;
        let [_, sensor_ms, process_ms, _] = Demand {
            detailed,
            processes: detailed || quick,
            recording_fps: app.observation.start.is_some(),
            low_power: false,
        }
        .intervals_ms();
        let ms = self.start.elapsed().as_millis() as u64;
        let reading = self.stream.push(ms, cpu::read());
        let percent = match reading.state {
            CpuState::Ready(x) => Some(x),
            _ => None,
        };
        self.sys
            .refresh_memory_specifics(MemoryRefreshKind::nothing().with_ram());
        app.memory_bytes = (self.sys.used_memory(), self.sys.total_memory());
        let used = usage(app.memory_bytes.0, app.memory_bytes.1);
        let (ids, net) = sensors::network(ms);
        let rates = self
            .previous
            .take()
            .filter(|(old, _)| !ids.is_empty() && old == &ids)
            .and_then(|(_, old)| rates(old, net));
        self.previous = Some((ids, net));
        app.now = now;
        let sample_sensors = ms >= self.sensor_due;
        if sample_sensors {
            app.sensors = self.reader.read(ms);
            self.disks
                .refresh_specifics(true, DiskRefreshKind::nothing().with_storage());
            app.disk_bytes = self
                .disks
                .iter()
                .find(|d| d.mount_point() == self.root)
                .and_then(|d| {
                    let total = d.total_space();
                    Some((total.checked_sub(d.available_space())?, total))
                });
            self.sensor_due = ms + sensor_ms;
        }
        app.values = [
            percent,
            used,
            rates.map(|x| x.0 / 1e6),
            rates.map(|x| x.1 / 1e6),
            app.sensors.gpu,
            app.sensors.watts,
            app.sensors.temperature,
        ];
        let mut record = app.values;
        if reading.sampled_at_ms != Some(ms) {
            record[0] = None;
        }
        if !sample_sensors {
            record[4..].fill(None);
        }
        app.record(now, record);
        if app
            .store
            .as_mut()
            .is_some_and(|store| store.sample(now, record).is_err())
        {
            app.problem = true
        }
        if app.observation.start.is_some() {
            app.observation.update(now, sensors::displayed())
        }
        if process_ms == 0 {
            self.process_due = 0;
            app.rows.clear();
            return;
        }
        if ms < self.process_due {
            return;
        }

        // The first poll supplies the baseline for process CPU percentages.
        self.sys.refresh_processes_specifics(
            ProcessesToUpdate::All,
            true,
            ProcessRefreshKind::nothing().with_memory().with_cpu(),
        );
        let first = self.process_due == 0;
        self.process_due = ms + process_ms;
        if first {
            return;
        }

        sensors::threads(&mut self.threads);
        let processes = self.sys.processes().values();
        let rows = &mut app.rows;
        let fill = |row: &mut crate::scene::ProcessRow, p: &sysinfo::Process| {
            let (name, pid, cpu, bytes, threads) = row;
            name.clear();
            name.extend(
                p.name()
                    .to_string_lossy()
                    .chars()
                    .filter(|c| !c.is_control())
                    .take(26),
            );
            *pid = p.pid().as_u32();
            *cpu = p.cpu_usage();
            *bytes = p.memory();
            *threads = self.threads.get(pid).copied();
        };
        if quick {
            let mut top: Vec<_> = processes.collect();
            top.sort_unstable_by(|a, b| b.cpu_usage().total_cmp(&a.cpu_usage()));
            rows.resize_with(top.len().min(8), Default::default);
            for (row, process) in rows.iter_mut().zip(top) {
                fill(row, process);
            }
        } else {
            rows.resize_with(processes.len(), Default::default);
            for (row, process) in rows.iter_mut().zip(processes) {
                fill(row, process);
            }
        }
    }
}
