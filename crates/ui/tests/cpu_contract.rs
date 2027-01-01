//! Check CPU state and display text against the shared sample fixtures.
use peakmon_engine::host_cpu;
use peakmon_model::{CpuSample, CpuState, Scope};
use peakmon_ui::cpu_texts;
use serde::Deserialize;
use std::ffi::CStr;

const CASES: &str = include_str!("../../../tests/contract/cpu.json");

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Scenario {
    name: String,
    epoch: u64,
    now_ms: u64,
    max_age_ms: u64,
    samples: Vec<Sample>,
    expected: Expected,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Sample {
    epoch: u64,
    at_ms: u64,
    scope: Source,
    percent: Option<f64>,
}

#[derive(Deserialize)]
#[serde(rename_all = "lowercase")]
enum Source {
    Host,
    Process,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Expected {
    state: String,
    sampled_at_ms: Option<u64>,
    percent: Option<f64>,
    menu: String,
    detail: String,
}

#[test]
fn shared_cpu_contract() -> Result<(), String> {
    let cases: Vec<Scenario> = serde_json::from_str(CASES).map_err(|e| e.to_string())?;
    if cases.is_empty() {
        return Err("missing CPU fixtures".into());
    }
    for (i, case) in cases.iter().enumerate() {
        let samples: Vec<_> = case
            .samples
            .iter()
            .map(|sample| CpuSample {
                epoch: sample.epoch,
                at_ms: sample.at_ms,
                scope: match sample.scope {
                    Source::Host => Scope::Host,
                    Source::Process => Scope::Process,
                },
                percent: sample.percent,
            })
            .collect();
        let revision = i as u64 + 1;
        let reading = host_cpu(revision, case.epoch, &samples, case.now_ms, case.max_age_ms);
        let (state, percent) = match reading.state {
            CpuState::Ready(p) => ("ready", Some(p)),
            CpuState::Stale => ("stale", None),
            CpuState::Unavailable => ("unavailable", None),
            CpuState::WarmingUp => ("warmingUp", None),
        };
        let [menu, detail] = cpu_texts(reading.state);
        let menu = CStr::from_bytes_until_nul(&menu).unwrap().to_str().unwrap();
        let detail = CStr::from_bytes_until_nul(&detail)
            .unwrap()
            .to_str()
            .unwrap();

        let expected = &case.expected;
        if reading.revision != revision
            || reading.sampled_at_ms != expected.sampled_at_ms
            || state != expected.state
            || percent != expected.percent
            || menu != expected.menu
            || detail != expected.detail
        {
            return Err(format!(
                "{}: unexpected CPU reading {reading:?} or text",
                case.name
            ));
        }
    }
    Ok(())
}
