use crate::session::Sensors;
use peakmon_engine::resources::Network;
use std::{
    collections::HashMap,
    ptr::{null, null_mut},
};
use windows_sys::{
    Win32::{
        Foundation::{CloseHandle, INVALID_HANDLE_VALUE},
        Graphics::Dwm::*,
        NetworkManagement::IpHelper::*,
        System::{Diagnostics::ToolHelp::*, Performance::*, Power::*},
    },
    core::w,
};

pub fn threads(counts: &mut HashMap<u32, u32>) {
    counts.clear();
    unsafe {
        let handle = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if handle == INVALID_HANDLE_VALUE {
            return;
        }
        let mut entry = PROCESSENTRY32W {
            dwSize: size_of::<PROCESSENTRY32W>() as u32,
            ..Default::default()
        };
        let mut ok = Process32FirstW(handle, &mut entry);
        while ok != 0 {
            counts.insert(entry.th32ProcessID, entry.cntThreads);
            ok = Process32NextW(handle, &mut entry);
        }
        CloseHandle(handle);
    }
}
pub fn network(ms: u64) -> (Vec<u64>, Network) {
    let mut ids = vec![];
    let mut net = Network {
        at_ms: ms,
        ..Default::default()
    };
    unsafe {
        let mut table = null_mut();
        if GetIfTable2(&mut table) == 0 && !table.is_null() {
            let rows = std::slice::from_raw_parts(
                (&raw const (*table).Table).cast::<MIB_IF_ROW2>(),
                (*table).NumEntries as usize,
            );
            for row in rows {
                // HardwareInterface flag. Filtering before summing avoids tunnel duplicates.
                if row.InterfaceAndOperStatusFlags._bitfield & 1 == 0 || row.OperStatus != 1 {
                    continue;
                }
                ids.push(row.InterfaceLuid.Value);
                net.rx = net.rx.saturating_add(row.InOctets);
                net.tx = net.tx.saturating_add(row.OutOctets);
            }
            FreeMibTable(table.cast());
        }
    }
    ids.sort_unstable();
    (ids, net)
}
pub fn displayed() -> Option<u64> {
    let mut info = DWM_TIMING_INFO {
        cbSize: size_of::<DWM_TIMING_INFO>() as u32,
        ..Default::default()
    };
    (unsafe { DwmGetCompositionTimingInfo(null_mut(), &mut info) } >= 0)
        .then_some(info.cFramesDisplayed)
}

#[derive(Default)]
pub struct Reader {
    query: PDH_HQUERY,
    gpu: PDH_HCOUNTER,
    retry_at: u64,
    buffer: Vec<u64>,
}
impl Drop for Reader {
    fn drop(&mut self) {
        self.close()
    }
}
impl Reader {
    fn close(&mut self) {
        if !self.query.is_null() {
            unsafe {
                PdhCloseQuery(self.query);
            }
        }
        self.query = null_mut();
        self.gpu = null_mut();
    }
    pub fn read(&mut self, ms: u64) -> Sensors {
        let mut status = SYSTEM_POWER_STATUS::default();
        let battery = (unsafe { GetSystemPowerStatus(&mut status) } != 0
            && status.BatteryFlag & 128 == 0
            && status.BatteryLifePercent <= 100)
            .then_some(f64::from(status.BatteryLifePercent));
        Sensors {
            battery,
            gpu: self.gpu_usage(ms),
            ..Default::default()
        }
    }
    fn gpu_usage(&mut self, ms: u64) -> Option<f64> {
        unsafe {
            if self.query.is_null() {
                if ms < self.retry_at {
                    return None;
                }
                self.retry_at = ms + 60_000;
                if PdhOpenQueryW(null(), 0, &mut self.query) != 0 {
                    return None;
                }
                if PdhAddEnglishCounterW(
                    self.query,
                    w!(r"\GPU Engine(*)\Utilization Percentage"),
                    0,
                    &mut self.gpu,
                ) != 0
                {
                    self.close();
                    return None;
                }
                PdhCollectQueryData(self.query);
                return None;
            }
            if PdhCollectQueryData(self.query) != 0 {
                self.close();
                return None;
            }
            let mut bytes = 0;
            let mut count = 0;
            if PdhGetFormattedCounterArrayW(
                self.gpu,
                PDH_FMT_DOUBLE,
                &mut bytes,
                &mut count,
                null_mut(),
            ) != PDH_MORE_DATA
                || bytes == 0
                || bytes > 8 * 1024 * 1024
            {
                return None;
            }
            // PDH places both the entries and the instance names in this one aligned allocation.
            self.buffer.resize((bytes as usize).div_ceil(8), 0);
            let ptr = self
                .buffer
                .as_mut_ptr()
                .cast::<PDH_FMT_COUNTERVALUE_ITEM_W>();
            let start = ptr as usize;
            let end = start + bytes as usize;
            if PdhGetFormattedCounterArrayW(self.gpu, PDH_FMT_DOUBLE, &mut bytes, &mut count, ptr)
                != 0
                || count as usize > (end - start) / size_of::<PDH_FMT_COUNTERVALUE_ITEM_W>()
            {
                return None;
            }
            // Engine suffixes are borrowed UTF-16 slices of this PDH sample.
            let marker = b"_luid_".map(u16::from);
            let mut loads: HashMap<&[u16], f64> = HashMap::new();
            for entry in std::slice::from_raw_parts(ptr, count as usize) {
                if entry.FmtValue.CStatus > 1 || entry.szName.is_null() {
                    continue;
                }
                let a = entry.szName as usize;
                if a < start || a >= end || a % 2 != 0 {
                    continue;
                }
                let words = std::slice::from_raw_parts(entry.szName, (end - a) / 2);
                let Some(n) = words.iter().position(|&c| c == 0) else {
                    continue;
                };
                let name = &words[..n];
                let Some(i) = name.windows(marker.len()).position(|s| s == marker) else {
                    continue;
                };
                let engine = &name[i + marker.len()..];
                let usage = entry.FmtValue.Anonymous.doubleValue;
                if usage.is_finite() && usage >= 0. {
                    *loads.entry(engine).or_default() += usage;
                }
            }
            loads
                .values()
                .copied()
                .reduce(f64::max)
                .map(|v| v.min(100.))
        }
    }
}
