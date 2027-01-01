#pragma once
#include <stdint.h>

typedef struct { int32_t x, y, width, height; } PeakmonPane;
typedef struct {
    PeakmonPane navigation, tabs[3], content, activity, resources, processes;
    PeakmonPane sidebar, detail, reserved;
    int32_t header_height, gutter;
} PeakmonLayout;

// Logical points. All rectangles are in the same top-left window coordinates.
PeakmonLayout peakmon_mirui_layout_v1(int32_t width, int32_t height, uint32_t chinese);
PeakmonPane peakmon_floating_bounds_v1(uint32_t horizontal, uint32_t fields);
