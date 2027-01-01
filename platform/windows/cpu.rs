use peakmon_model::CpuTicks;
use windows_sys::Win32::{
    Foundation::FILETIME,
    System::Threading::{GetActiveProcessorGroupCount, GetSystemTimes},
};

pub fn read() -> Option<CpuTicks> {
    let count = unsafe { GetActiveProcessorGroupCount() };
    if count == 1 {
        return read_group();
    }
    if count == 0 {
        return None;
    }
    // Keep thread affinity changes off the event loop, including on failure.
    std::thread::Builder::new()
        .spawn(move || {
            use windows_sys::Win32::System::{
                SystemInformation::GROUP_AFFINITY,
                Threading::{GetCurrentThread, SetThreadGroupAffinity},
            };
            let mut total = CpuTicks {
                user: 0,
                system: 0,
                idle: 0,
                nice: 0,
            };
            for group in 0..count {
                let affinity = GROUP_AFFINITY {
                    Group: group,
                    Mask: 1,
                    ..Default::default()
                };
                if unsafe {
                    SetThreadGroupAffinity(GetCurrentThread(), &affinity, std::ptr::null_mut())
                } == 0
                {
                    return None;
                }
                let next = read_group()?;
                total.user = total.user.checked_add(next.user)?;
                total.system = total.system.checked_add(next.system)?;
                total.idle = total.idle.checked_add(next.idle)?;
            }
            Some(total)
        })
        .ok()?
        .join()
        .ok()?
}
fn read_group() -> Option<CpuTicks> {
    let (mut idle, mut kernel, mut user) = (
        FILETIME::default(),
        FILETIME::default(),
        FILETIME::default(),
    );

    if unsafe { GetSystemTimes(&mut idle, &mut kernel, &mut user) == 0 } {
        return None;
    }
    let ticks = |t: FILETIME| u64::from(t.dwHighDateTime) << 32 | u64::from(t.dwLowDateTime);
    crate::kernel_ticks(ticks(user), ticks(kernel), ticks(idle))
}
