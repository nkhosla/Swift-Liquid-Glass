// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
#include <metal_stdlib>
using namespace metal;

vertex float4 glassVertex(uint id [[vertex_id]]) {
    return float4(id == 2 ? 3.0 : -1.0, id == 1 ? 3.0 : -1.0, 0.0, 1.0);
}

constexpr sampler tri(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);

inline float4 readLevel(texture2d<float> image, float2 st, float lod = 0) {
    return image.sample(tri, float2(st.x, 1 - st.y), level(lod));
}
