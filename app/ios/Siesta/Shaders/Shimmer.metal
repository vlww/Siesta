#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Heat shimmer: horizontal wobble that grows toward the ground, like air over hot asphalt.
[[ stitchable ]] float2 heatShimmer(float2 position, float time, float2 size, float strength) {
    float k = clamp(position.y / size.y, 0.0, 1.0);
    float amp = strength * k * k;
    float dx = sin(position.y * 0.085 + time * 3.1) * amp + sin(position.y * 0.21 - time * 2.2) * amp * 0.45;
    float dy = cos(position.x * 0.045 + time * 1.6) * amp * 0.3;
    return float2(position.x + dx, position.y + dy);
}
