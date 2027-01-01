#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#include "capacity.h"
#include "layout.h"
#include "scene.h"

typedef struct PeakmonCPU PeakmonCPU;

// Relative luminance contrast of two packed 0xRRGGBB values.
double peakmon_contrast_v1(uint32_t a, uint32_t b);
// 0 means accepted. Otherwise returns the field error code from peakmon-theme.
uint32_t peakmon_theme_validate_v1(const uint8_t *bytes, uint32_t count);
// Semantic workspace version including the release channel. Static storage.
const char *peakmon_version_v1(void);
// Returns the byte count of the newer tag, 0 for no update, -1 on error.
int32_t peakmon_update_tag_v1(const char *current, const uint8_t *json, uint32_t count,
                             uint8_t *tag, uint32_t capacity);
typedef struct { uint64_t at_ms, rx, tx; } PeakmonNetwork;
typedef struct { double used_percent, down, up; } PeakmonResources;
// Rates are bytes per second. NaN denotes an unavailable value.
PeakmonResources peakmon_resources_v1(uint64_t used, uint64_t total, PeakmonNetwork before, PeakmonNetwork now);
typedef struct { uint64_t poll, sensors, processes, fps; } PeakmonIntervals;
PeakmonIntervals peakmon_intervals_v1(uint32_t detail, uint32_t processes, uint32_t fps, uint32_t low_power);

typedef struct {
    uint64_t user, system, idle, nice;
    uint32_t available;
} PeakmonCPUTicks;

#define PEAKMON_CPU_WARMING_UP 0u
#define PEAKMON_CPU_READY 1u
#define PEAKMON_CPU_UNAVAILABLE 2u
#define PEAKMON_CPU_STALE 3u

typedef struct {
    uint64_t revision;
    uint64_t sampled_at_ms;  // UINT64_MAX when warming up.
    double percent;          // Only valid in PEAKMON_CPU_READY.
    uint32_t state;
    // Owned, NUL-terminated UTF-8 strings, all from the same revision.
    uint8_t menu[16], popcover[16], dashboard[16];
} PeakmonCPUFrame;

#define PEAKMON_CPU_TREND_MS 60000u
#define PEAKMON_CPU_TREND_CAPACITY 61u
typedef struct {
    uint64_t at_ms;
    double percent;
    uint32_t starts_segment;
} PeakmonCPUPoint;

typedef struct {
    PeakmonCPUPoint sample;
    double user, system, idle;  // Percentages. User includes nice time.
} PeakmonCPUPointV2;

typedef struct {
    uint32_t count;
    double minimum, maximum, average;  // Valid only when count > 0.
} PeakmonCPUTrendV2;

// One owner per stream. Serialize calls and release exactly once.
PeakmonCPU *peakmon_cpu_new_v1(uint64_t max_age_ms);
PeakmonCPUFrame peakmon_cpu_push_v1(PeakmonCPU *stream, uint64_t at_ms, PeakmonCPUTicks ticks);
// Copy the current revision's points, oldest first. Returns the required
// count without writing if capacity is insufficient or out is null.
PeakmonCPUTrendV2 peakmon_cpu_trend_v2(const PeakmonCPU *stream, PeakmonCPUPointV2 *out, uint32_t capacity);
void peakmon_cpu_reset_v1(PeakmonCPU *stream);
void peakmon_cpu_free_v1(PeakmonCPU *stream);

// Relative ages in the borrowed CPUFrame, oldest first. Unlike at_ms in
// PeakmonCPUPoint these are measured back from the right edge of the plot.
typedef struct {
    uint64_t age_ms;
    double percent;
    uint32_t starts_segment;
} PeakmonCPUPlotPoint;

typedef struct {
    uint32_t width, height, scale, dark;
    uint32_t maximum, count;
    const PeakmonCPUPlotPoint *points;
} PeakmonCPUPlot;

// Top-down straight RGBA8 sRGB. Discard the output on zero. Tint is 0xRRGGBB.
// 60-second activity traces. For non-percent units, normalize to the host's
// own scale before calling. Set live to zero to suppress endpoint highlighting.
uint32_t peakmon_mirui_trend_v2(PeakmonCPUPlot plot, uint32_t tint, uint32_t live, uint8_t *out, uint32_t capacity);

// History and dashboard share the same trace renderer as PopCover. Values
// and bucket extrema use the normalized 0...100 axis, in oldest-first order.
#define PEAKMON_TIMELINE_LIMIT 8192u
typedef struct {
    uint64_t age_ms;
    double value, low, high;
    uint32_t starts_segment;
} PeakmonTimelinePoint;
typedef struct {
    uint64_t window_ms;
    uint32_t width, height, scale, dark, tint, live, stepped, count;
    const PeakmonTimelinePoint *points;
} PeakmonTimeline;
uint32_t peakmon_mirui_timeline_v1(PeakmonTimeline plot, uint8_t *out, uint32_t capacity);

#ifdef __cplusplus
}
#endif
