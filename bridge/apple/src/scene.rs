//! Main-thread-only, retained application scene. No host pointers survive a call.
use peakmon_ui::scene::Ui;
use serde_json::{Value, json};
use std::ffi::{CStr, CString, c_char};

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_dashboard_seconds_v1() -> u64 {
    peakmon_ui::scene::DASHBOARD_SECONDS
}

#[derive(Default)]
pub struct Scene {
    ui: Ui,
    size: [usize; 3],
    snapshot: Value,
    result: CString,
}

#[repr(C)]
#[derive(Default)]
pub struct Frame {
    rgba: *const u8,
    status_width: i32,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    animating: u32,
    searching: u32,
    caret: u32,
    selection: u32,
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_scene_new_v1() -> *mut Scene {
    Box::into_raw(Box::default())
}

/// # Safety
/// Handle was created above and has not already been released.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_free_v1(scene: *mut Scene) {
    if !scene.is_null() {
        drop(unsafe { Box::from_raw(scene) })
    }
}

/// # Safety
/// Exclusive handle. Bytes must be readable for length, or null for redraw.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_render_v1(
    scene: *mut Scene,
    bytes: *const u8,
    length: u32,
    width: i32,
    height: i32,
    scale: i32,
    now: u64,
) -> Frame {
    unsafe {
        peakmon_scene_render_activity_v1(
            scene,
            bytes,
            length,
            width,
            height,
            scale,
            now,
            std::ptr::null(),
            0,
        )
    }
}

#[repr(C)]
pub struct ActivityPoint {
    age_seconds: f64,
    value: f64,
    series: u32,
    starts_segment: u32,
}

/// # Safety
/// As for peakmon_scene_render_v1. A nonempty points buffer must be aligned
/// and readable for count elements. Neither input buffer is retained.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_render_activity_v1(
    scene: *mut Scene,
    bytes: *const u8,
    length: u32,
    width: i32,
    height: i32,
    scale: i32,
    now: u64,
    points: *const ActivityPoint,
    count: u32,
) -> Frame {
    unsafe {
        peakmon_scene_render_live_v1(
            scene,
            bytes,
            length,
            width,
            height,
            scale,
            now,
            points,
            count,
            std::ptr::null(),
            0,
            std::ptr::null(),
            0,
        )
    }
}

#[repr(C)]
#[derive(Default)]
pub struct ProcessRow {
    pid: i32,
    name_length: u32,
    bytes: u64,
    read: u64,
    written: u64,
    threads: i64,
    cpu: f64,
    energy: f64,
    gpu: f64,
    read_rate: f64,
    write_rate: f64,
    has_cpu: u8,
    has_threads: u8,
    has_energy: u8,
    has_gpu: u8,
    has_disk: u8,
    has_read_rate: u8,
    has_write_rate: u8,
    has_bytes: u8,
}

/// # Safety
/// As for peakmon_scene_render_activity_v1. Rows and names are also borrowed
/// and must be aligned and readable for their respective nonzero lengths.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_render_live_v1(
    scene: *mut Scene,
    bytes: *const u8,
    length: u32,
    width: i32,
    height: i32,
    scale: i32,
    now: u64,
    points: *const ActivityPoint,
    count: u32,
    rows: *const ProcessRow,
    row_count: u32,
    names: *const u8,
    name_bytes: u32,
) -> Frame {
    let Some(scene) = (unsafe { scene.as_mut() }) else {
        return Frame::default();
    };
    let input_size = u64::from(length)
        + u64::from(count) * size_of::<ActivityPoint>() as u64
        + u64::from(row_count) * size_of::<ProcessRow>() as u64
        + u64::from(name_bytes);
    if input_size > 16 * 1024 * 1024
        || (count > 0 && (length == 0 || points.is_null()))
        || (row_count > 0 && (length == 0 || rows.is_null()))
        || (name_bytes > 0 && (row_count == 0 || names.is_null()))
    {
        return Frame::default();
    }
    if length > 0 {
        if bytes.is_null() {
            return Frame::default();
        }
        let Ok(mut snapshot) = serde_json::from_slice::<Value>(unsafe {
            std::slice::from_raw_parts(bytes, length as usize)
        }) else {
            return Frame::default();
        };
        let points = if count == 0 {
            &[][..]
        } else {
            // SAFETY: The caller supplies count aligned points for this call.
            unsafe { std::slice::from_raw_parts(points, count as usize) }
        };
        if row_count > 0 {
            let rows = unsafe { std::slice::from_raw_parts(rows, row_count as usize) };
            let names = if name_bytes == 0 {
                &[]
            } else {
                unsafe { std::slice::from_raw_parts(names, name_bytes as usize) }
            };
            if fill_processes(&mut snapshot, rows, names).is_none() {
                return Frame::default();
            }
        }
        if replace_snapshot(&mut scene.snapshot, snapshot, points).is_none() {
            return Frame::default();
        }
    }
    if !scene.snapshot.is_object() || !scene.ui.render(&scene.snapshot, width, height, scale, now) {
        return Frame::default();
    }
    scene.size = [
        (width * scale) as usize,
        (height * scale) as usize,
        scale as usize,
    ];
    let [x, y, width, height] = scene.ui.material.unwrap_or_default();
    let (caret, selection) = scene.ui.selection();
    Frame {
        rgba: scene.ui.pixels().as_ptr(),
        status_width: scene.ui.status_width,
        x,
        y,
        width,
        height,
        animating: scene.ui.animating(now).into(),
        searching: scene.ui.searching().into(),
        caret: caret as u32,
        selection: selection as u32,
    }
}

/// Fill just the incoming rows, before mutating the retained snapshot.
fn fill_processes(input: &mut Value, rows: &[ProcessRow], mut names: &[u8]) -> Option<()> {
    if input["page"] != "overview" {
        return None;
    }
    let target = if let Some(delta) = input.get_mut("processDelta") {
        delta.get_mut("set")?
    } else {
        input.get_mut("processes")?
    };
    let values = target.as_array_mut()?;
    if !values.is_empty() {
        return None;
    }
    values.reserve(rows.len());
    for r in rows {
        let (name, rest) = names.split_at_checked(r.name_length as usize)?;
        names = rest;
        let name = std::str::from_utf8(name).ok()?;
        let mut row = json!({"pid": r.pid, "name": name});
        for (key, present, number) in [
            ("cpu", r.has_cpu, r.cpu),
            ("energy", r.has_energy, r.energy),
            ("gpu", r.has_gpu, r.gpu),
            ("readRate", r.has_read_rate, r.read_rate),
            ("writeRate", r.has_write_rate, r.write_rate),
        ] {
            if present != 0 {
                row[key] = serde_json::Number::from_f64(number)?.into();
            }
        }
        if r.has_bytes != 0 {
            row["bytes"] = r.bytes.into();
        }
        if r.has_threads != 0 {
            row["threads"] = r.threads.into();
        }
        if r.has_disk != 0 {
            row["read"] = r.read.into();
            row["written"] = r.written.into();
        }
        values.push(row);
    }
    names.is_empty().then_some(())
}

/// Other fields are complete each tick. The dashboard sorts by the selected
/// column and PID, so retained rows need no positional updates. A changed PID
/// replaces its whole row, including optional columns that disappeared.
fn replace_snapshot(previous: &mut Value, mut next: Value, points: &[ActivityPoint]) -> Option<()> {
    let input = next.as_object_mut()?;
    // Validate both inputs before taking any storage from the last good frame.
    let mut counts = [0; 3];
    if !points.is_empty() {
        if input.contains_key("lines") {
            return None;
        }
        for p in points {
            if !p.age_seconds.is_finite() || !p.value.is_finite() || p.starts_segment > 1 {
                return None;
            }
            *counts.get_mut(p.series as usize)? += 1;
        }
    }
    if let Some(mut delta) = input.remove("processDelta") {
        if input.contains_key("processes")
            || input.get("page")?.as_str()? != "overview"
            || previous["page"] != "overview"
        {
            return None;
        }
        let rows = previous.get_mut("processes")?.as_array_mut()?;
        let remove = delta["remove"].as_array()?;
        let mut touched =
            std::collections::HashSet::with_capacity(remove.len() + delta["set"].as_array()?.len());
        for pid in remove {
            if !touched.insert(pid.as_u64()?) {
                return None;
            }
        }
        let changed = delta.get_mut("set")?.as_array_mut()?;
        for row in changed.iter() {
            if !touched.insert(row["pid"].as_u64()?) {
                return None;
            }
        }
        // Validate before taking rows from the last usable snapshot.
        if !touched.is_empty() {
            rows.retain(|row| {
                !row["pid"]
                    .as_u64()
                    .is_some_and(|pid| touched.contains(&pid))
            });
            rows.append(changed);
        }
        input.insert("processes".into(), Value::Array(std::mem::take(rows)));
    }
    if !points.is_empty() {
        // Keep the shared scene format. Each plot reuses both its outer array
        // and the three values of every surviving point across ticks.
        let keys = ["cpu", "gpu", "power"];
        let mut lines = keys.map(|key| {
            previous
                .get_mut("lines")
                .and_then(|v| v.get_mut(key))
                .and_then(Value::as_array_mut)
                .map(std::mem::take)
                .unwrap_or_default()
        });
        for (line, count) in lines.iter_mut().zip(counts) {
            line.resize_with(count, || Value::Array(Vec::with_capacity(3)));
        }
        let mut rows = lines.each_mut().map(|line| line.iter_mut());
        for p in points {
            let row = rows[p.series as usize].next().unwrap();
            let values = [
                p.age_seconds.into(),
                p.value.into(),
                (p.starts_segment != 0).into(),
            ];
            // A previous plain JSON frame may have used a different shape.
            if let Value::Array(triple) = row {
                triple.clear();
                triple.extend(values);
            } else {
                *row = Value::Array(values.into());
            }
        }
        let series = keys
            .into_iter()
            .zip(lines)
            .map(|(name, line)| (name.to_owned(), Value::Array(line)))
            .collect();
        input.insert("lines".into(), Value::Object(series));
    }
    *previous = next;
    Some(())
}

impl Scene {
    pub(super) fn rendered(&self) -> (&Ui, usize, usize, usize) {
        let [width, height, scale] = self.size;
        (&self.ui, width, height, scale)
    }

    fn result(&mut self, s: String) -> *const c_char {
        self.result = CString::new(s).unwrap_or_default();
        self.result.as_ptr()
    }
}

/// # Safety
/// Exclusive handle. Kind and text are borrowed NUL-terminated UTF-8 strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_event_v1(
    scene: &mut Scene,
    kind: *const c_char,
    x: i32,
    y: i32,
    text: *const c_char,
    now: u64,
) -> *const c_char {
    let kind = unsafe { CStr::from_ptr(kind) }.to_str().unwrap_or_default();
    let text = unsafe { CStr::from_ptr(text) }.to_str().unwrap_or_default();
    let command = scene.ui.event(kind, x, y, text, now);
    scene.result(command)
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_scene_hits_v1(scene: &mut Scene) -> *const c_char {
    scene.result(regions(scene.ui.hits()))
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_scene_readouts_v1(scene: &mut Scene) -> *const c_char {
    scene.result(regions(scene.ui.readouts()))
}

fn regions(items: &[peakmon_ui::scene::Hit]) -> String {
    let data: Vec<_> = items
        .iter()
        .map(|h| json!({"bounds":h.rect,"action":h.action,"label":h.label}))
        .collect();
    Value::Array(data).to_string()
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_scene_query_v1(scene: &mut Scene) -> *const c_char {
    scene.result(scene.ui.query().to_owned())
}

#[cfg(test)]
mod snapshot_tests {
    use super::*;

    #[test]
    fn live_points_match_json_and_survive_a_redraw() {
        let mut scene = Scene::default();
        let input = br#"{"page":"quick","quick":"standard","native":true}"#;
        let mut points = [
            ActivityPoint {
                age_seconds: 41.0,
                value: 12.0,
                series: 0,
                starts_segment: 1,
            },
            ActivityPoint {
                age_seconds: 38.5,
                value: 72.0,
                series: 0,
                starts_segment: 0,
            },
            ActivityPoint {
                age_seconds: 0.0,
                value: 0.0,
                series: 0,
                starts_segment: 1,
            },
            ActivityPoint {
                age_seconds: 0.5,
                value: 32.5,
                series: 2,
                starts_segment: 1,
            },
        ];
        let render = |s: &mut Scene, pts: &[ActivityPoint]| unsafe {
            peakmon_scene_render_activity_v1(
                s,
                input.as_ptr(),
                input.len() as u32,
                336,
                360,
                2,
                0,
                pts.as_ptr(),
                pts.len() as u32,
            )
        };
        assert!(!render(&mut scene, &points).rgba.is_null());
        let snapshot = scene.snapshot.clone();
        assert_eq!(
            snapshot["lines"],
            json!({
                "cpu":[[41.0,12.0,true],[38.5,72.0,false],[0.0,0.0,true]],
                "gpu":[], "power":[[0.5,32.5,true]]
            })
        );
        let expected = scene.ui.pixels().to_vec();
        let point = scene.snapshot["lines"]["cpu"][0]
            .as_array()
            .unwrap()
            .as_ptr();
        assert!(!render(&mut scene, &points[..2]).rgba.is_null());
        let cpu = &scene.snapshot["lines"]["cpu"];
        assert_eq!(cpu[0].as_array().unwrap().as_ptr(), point);
        assert_eq!(cpu.as_array().unwrap().len(), 2);
        assert_eq!(scene.snapshot["lines"]["power"], json!([]));
        assert!(!render(&mut scene, &points).rgba.is_null());
        assert_eq!(scene.ui.pixels(), expected);
        points[0].series = 3;
        assert!(render(&mut scene, &points).rgba.is_null());
        points[0].series = 1;
        points[0].value = f64::NAN;
        assert!(render(&mut scene, &points).rgba.is_null());
        assert_eq!(scene.snapshot, snapshot);
        unsafe {
            let redraw = peakmon_scene_render_v1(&mut scene, std::ptr::null(), 0, 336, 360, 2, 0);
            assert!(!redraw.rgba.is_null());
            assert!(scene.ui.pixels() == expected);
            let invalid = peakmon_scene_render_activity_v1(
                &mut scene,
                input.as_ptr(),
                input.len() as u32,
                336,
                360,
                2,
                0,
                std::ptr::null(),
                1,
            );
            assert!(invalid.rgba.is_null());
        }
    }

    #[test]
    fn typed_rows_check_names_and_keep_zero_distinct_from_missing() {
        let mut input = json!({"page":"overview","processes":[]});
        let rows = [
            ProcessRow {
                pid: 1,
                name_length: 3,
                has_gpu: 1,
                ..Default::default()
            },
            ProcessRow {
                pid: 2,
                name_length: 1,
                has_cpu: 1,
                has_bytes: 1,
                has_disk: 1,
                written: u64::MAX,
                has_write_rate: 1,
                ..Default::default()
            },
        ];
        for names in [&b"a"[..], b"too long", b"\xffxyz"] {
            assert!(fill_processes(&mut input.clone(), &rows, names).is_none());
        }
        let names = "猫A".as_bytes();
        fill_processes(&mut input, &rows, names).unwrap();
        assert_eq!(
            input["processes"],
            json!([
                {"pid":1,"name":"猫","gpu":0.0},
                {"pid":2,"name":"A","cpu":0.0,"bytes":0,"read":0,"written":u64::MAX,"writeRate":0.0}
            ])
        );
        assert!(fill_processes(&mut input, &rows, names).is_none());
    }

    #[test]
    fn delta_keeps_unchanged_processes_and_replaces_whole_rows() {
        let mut snapshot = json!({"page":"overview","clock":1,"processes":[
            {"pid":1,"name":"keep"},{"pid":2,"gpu":1.1},{"pid":3}
        ]});
        let delta = json!({"page":"overview","clock":2,"processDelta":{
            "remove":[3],"set":[{"pid":2,"cpu":0},{"pid":4,"name":"new"}]
        }});
        replace_snapshot(&mut snapshot, delta, &[]).unwrap();
        assert_eq!(
            snapshot,
            json!({"page":"overview","clock":2,"processes":[
                {"pid":1,"name":"keep"},{"pid":2,"cpu":0},{"pid":4,"name":"new"}
            ]})
        );
        let same = snapshot.clone();
        let nop = json!({"page":"overview","clock":2,"processDelta":{"remove":[],"set":[]}});
        replace_snapshot(&mut snapshot, nop, &[]).unwrap();
        assert_eq!(snapshot, same);
    }

    #[test]
    fn bad_process_deltas_leave_the_last_snapshot_usable() {
        let first = json!({"page":"overview","processes":[{"pid":1}]});
        let mut snapshot = first.clone();
        for delta in [
            json!({"remove":[1],"set":[{}]}),
            json!({"remove":[1],"set":[{"pid":1}]}),
            json!({"remove":[],"set":[{"pid":2},{"pid":2}]}),
        ] {
            let input = json!({"page":"overview","processDelta":delta});
            assert!(replace_snapshot(&mut snapshot, input, &[]).is_none());
            assert_eq!(snapshot, first);
        }
        let history = json!({"page":"history"});
        replace_snapshot(&mut snapshot, history.clone(), &[]).unwrap();
        let stale = json!({"page":"overview","processDelta":{"remove":[],"set":[]}});
        assert!(replace_snapshot(&mut snapshot, stale, &[]).is_none());
        assert_eq!(snapshot, history);
        replace_snapshot(&mut snapshot, first.clone(), &[]).unwrap();
        assert_eq!(snapshot, first);
    }
}
