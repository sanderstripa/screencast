#pragma once
#include <cstdint>

inline bool needsOnlyPadding(int w, int h, int targetWidth, int targetHeight) {
    return ((w + 1) & ~1) == targetWidth && ((h + 1) & ~1) == targetHeight;
}

// Cover overdue slots with one longer sample. Never cross the ready
// boundary beyond the last frame the regular loop would have written.
inline int64_t windowFrameSpan(int64_t frame, int64_t ready, int fps) {
    constexpr int64_t second = 10000000;
    if (ready - frame * second / fps <= second / 10) return 1;
    return (ready * fps + second - 1) / second - frame;
}
