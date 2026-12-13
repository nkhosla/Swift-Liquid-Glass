// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.
struct WaveFilterUniforms {
    float2 reciprocalSize;
    float2 step;
    float sigma;
    float lod;
};

// Like the WebGL copy and two separable Gaussian passes, each draw writes a
// normalized eight-bit attachment. Quantization between passes is deliberate.
fragment float4 glassWaveFilter(float4 coord [[position]],
                               constant WaveFilterUniforms &u [[buffer(0)]],
                               texture2d<float> picture [[texture(0)]]) {
    float2 uv = coord.xy * u.reciprocalSize;
    if (u.sigma == 0.0)
        return picture.sample(tri, uv, level(u.lod));

    int radius = min(int(ceil(3.0 * u.sigma)), 48);
    float4 acc = 0.0;
    float sum = 0.0;
    for (int i = -radius; i <= radius; i++) {
        float x = float(i);
        float w = exp(-0.5 * x * x / (u.sigma * u.sigma));
        acc += picture.sample(tri, uv + u.step * x, level(0.0)) * w;
        sum += w;
    }
    return acc / sum;
}
