//! Write directly into the caller's locked BGRA surface. Combine swizzle and
//! premultiplication here, before handing the image to the compositor.
use super::scene::Scene;

fn convert(src: &[u8], dst: &mut [u8], opaque: bool) {
    let pixels = src.chunks_exact(4).zip(dst.chunks_exact_mut(4));
    if opaque {
        for (p, out) in pixels {
            // RGBA -> ARGB -> BGRA. A packed rotate vectorizes across pixels.
            let rgba = u32::from_be_bytes(p.try_into().unwrap());
            out.copy_from_slice(&rgba.rotate_right(8).to_le_bytes());
        }
    } else {
        for (p, out) in pixels {
            let premul = |x| ((u16::from(x) * u16::from(p[3]) + 127) / 255) as u8;
            out.copy_from_slice(&[premul(p[2]), premul(p[1]), premul(p[0]), p[3]]);
        }
    }
}

/// # Safety
/// The handle is exclusively owned. The destination must cover at least
/// capacity initialized bytes, be writable, and not alias scene storage.
/// Zero is an invalid generation. A new target must always supply zero.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_scene_present_bgra_v1(
    scene: &Scene,
    base: *mut u8,
    capacity: usize,
    stride: usize,
    generation: u64,
) -> u64 {
    let (ui, width, height, scale) = scene.rendered();
    let (epoch, rows) = ui.presentation_rows();
    let pitch = width * 4;
    let Some(len) = stride.checked_mul(height) else {
        return 0;
    };
    if epoch == 0
        || base.is_null()
        || pitch == 0
        || stride < pitch
        || len == 0
        || len > capacity
        || len > isize::MAX as usize
        || ui.pixels().len() != pitch * height
    {
        return 0;
    }

    let dirty = if generation == epoch {
        rows.start as usize * scale..rows.end as usize * scale
    } else {
        0..height
    };
    if dirty.end > height || dirty.start > dirty.end {
        return 0;
    }
    let dst = unsafe { std::slice::from_raw_parts_mut(base, len) };
    let src = ui.pixels();
    // Only the navigation cutout in the desktop shell can be translucent.
    let opaque_from = ui.opaque_from() as usize * scale;
    for y in dirty {
        convert(
            &src[y * pitch..(y + 1) * pitch],
            &mut dst[y * stride..y * stride + pitch],
            y >= opaque_from,
        );
    }
    epoch
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scene::peakmon_scene_render_v1;
    use serde_json::json;

    #[test]
    fn alternating_padded_targets_match_full_premultiplied_frames() {
        for (page, w, h) in [("quick", 336, 360), ("overview", 992, 600)] {
            let mut scene = Scene::default();
            let stride = w * 4 + 32;
            let mut targets = [(vec![37; stride * h], 0), (vec![37; stride * h], 0)];
            for i in 0..7 {
                let input = json!({
                    "page":page, "native":true, "zh":true, "quick":"standard",
                    "cpu":10 + i, "dark": i >= 3
                })
                .to_string();
                unsafe {
                    peakmon_scene_render_v1(
                        &mut scene,
                        input.as_ptr(),
                        input.len() as u32,
                        w as i32,
                        h as i32,
                        1,
                        0,
                    )
                };
                assert_eq!(scene.rendered().1, w);
                let (bytes, generation) = &mut targets[i % 2];
                let write = |dst: &mut [u8]| unsafe {
                    peakmon_scene_present_bgra_v1(
                        &scene,
                        dst.as_mut_ptr(),
                        dst.len(),
                        stride,
                        *generation,
                    )
                };
                assert_eq!(write(&mut bytes[..stride]), 0);
                let epoch = write(bytes);
                assert_ne!(epoch, 0);
                if i == 2 || i >= 5 {
                    assert_eq!(epoch, *generation);
                }
                if i == 3 || i == 4 {
                    assert_ne!(epoch, *generation);
                }
                *generation = epoch;
                let mut expected = vec![37; stride];
                for (src, dst) in scene
                    .rendered()
                    .0
                    .pixels()
                    .chunks_exact(w * 4)
                    .zip(bytes.chunks_exact(stride))
                {
                    convert(src, &mut expected[..w * 4], false);
                    assert_eq!(expected, dst);
                }
            }
        }
    }

    #[test]
    fn rejected_resize_keeps_the_last_presentation_valid() {
        let mut scene = Scene::default();
        let input = br#"{"page":"quick","quick":"standard"}"#;
        let stride = 336 * 2 * 4;
        let mut pixels = vec![0; stride * 360 * 2];
        let present = |scene: &Scene, pixels: &mut [u8], epoch| unsafe {
            peakmon_scene_present_bgra_v1(scene, pixels.as_mut_ptr(), pixels.len(), stride, epoch)
        };
        for _ in 0..2 {
            unsafe {
                peakmon_scene_render_v1(
                    &mut scene,
                    input.as_ptr(),
                    input.len() as u32,
                    336,
                    360,
                    2,
                    0,
                )
            };
        }
        let epoch = present(&scene, &mut pixels, 0);
        assert_ne!(epoch, 0);
        let original = pixels.clone();
        for height in [-1, i32::MAX] {
            unsafe { peakmon_scene_render_v1(&mut scene, std::ptr::null(), 0, 336, height, 2, 0) };
            assert_eq!(present(&scene, &mut pixels, epoch), epoch);
            pixels.fill(0);
            assert_eq!(present(&scene, &mut pixels, 0), epoch);
            assert_eq!(pixels, original);
        }
    }

    #[test]
    fn swizzle_preserves_alpha_and_rounds_to_nearest() {
        let mut dst = [0; 12];
        convert(
            &[255, 240, 1, 0, 71, 230, 255, 128, 9, 10, 248, 255],
            &mut dst,
            false,
        );
        assert_eq!(dst, [0, 0, 0, 0, 128, 115, 36, 128, 248, 10, 9, 255]);
    }

    #[test]
    fn opaque_rows_match_premultiplication_at_odd_widths() {
        let src: Vec<_> = (0..=254u8).flat_map(|r| [r, r / 2, 255 - r, 255]).collect();
        let mut expected = vec![0; src.len()];
        let mut actual = vec![0; src.len()];
        convert(&src, &mut expected, false);
        convert(&src, &mut actual, true);
        assert_eq!(actual, expected);
    }
}
