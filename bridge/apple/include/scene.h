#pragma once
#include <stdint.h>
#include <stddef.h>
typedef struct PeakmonScene PeakmonScene;
uint64_t peakmon_dashboard_seconds_v1(void);
typedef struct {
    const uint8_t *rgba;
    int32_t status_width, x, y, width, height;
    uint32_t animating, searching, caret, selection;
} PeakmonSceneFrame;
// Access only from the owning UI thread. All results are borrowed until the
// next call on this handle. Zero-length input redraws the previous snapshot.
PeakmonScene *peakmon_scene_new_v1(void);
void peakmon_scene_free_v1(PeakmonScene *);
PeakmonSceneFrame peakmon_scene_render_v1(PeakmonScene *, const uint8_t *, uint32_t length, int32_t width, int32_t height, int32_t scale, uint64_t now_ms);
// Live plots in display order, oldest first within each series. Both buffers
// are borrowed for the duration of this call. Do not also supply JSON lines.
typedef struct {
    double age_seconds, value;
    uint32_t series, starts_segment; // CPU = 0, GPU = 1, system power = 2
} PeakmonActivityPoint;
PeakmonSceneFrame peakmon_scene_render_activity_v1(PeakmonScene *, const uint8_t *, uint32_t length,
    int32_t width, int32_t height, int32_t scale, uint64_t now_ms,
    const PeakmonActivityPoint *points, uint32_t count);
// Changed processes fill the empty processes or processDelta.set array.
// Read names consecutively from the borrowed UTF-8 buffer, without terminators.
typedef struct {
    int32_t pid;
    uint32_t name_length;
    uint64_t bytes, read, written;
    int64_t threads;
    double cpu, energy, gpu, read_rate, write_rate;
    uint8_t has_cpu, has_threads, has_energy, has_gpu, has_disk, has_read_rate, has_write_rate, has_bytes;
} PeakmonProcessRow;
PeakmonSceneFrame peakmon_scene_render_live_v1(PeakmonScene *, const uint8_t *, uint32_t length,
    int32_t width, int32_t height, int32_t scale, uint64_t now_ms,
    const PeakmonActivityPoint *points, uint32_t count, const PeakmonProcessRow *rows, uint32_t row_count,
    const uint8_t *names, uint32_t name_bytes);
// Present the last successful render to an exclusively writable BGRA buffer.
// This read-only call does not invalidate the borrowed RGBA frame.
// Pass zero on first use and on resize; otherwise reuse the generation returned
// for this exact scene and buffer. A zero return means the write failed.
uint64_t peakmon_scene_present_bgra_v1(const PeakmonScene *, uint8_t *base, size_t capacity, size_t stride, uint64_t generation);
const char *peakmon_scene_event_v1(PeakmonScene *, const char *kind, int32_t x, int32_t y, const char *text, uint64_t now_ms);
const char *peakmon_scene_hits_v1(PeakmonScene *);
const char *peakmon_scene_readouts_v1(PeakmonScene *);
const char *peakmon_scene_query_v1(PeakmonScene *);
