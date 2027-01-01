#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

// Device pixels. Ratio is a unit fraction, NaN denotes unavailable.
// Tint and track use sRGB 0xRRGGBB. The output is straight RGBA8.
typedef struct {
    double ratio;
    uint32_t width, height, scale, segments, tint, track;
} PeakmonCapacity;

uint32_t peakmon_mirui_capacity_v1(PeakmonCapacity bar, uint8_t *out, uint32_t length);

#ifdef __cplusplus
}
#endif
