// The reference stacks Gaussian backdrop filters in successively
// narrower ramps. Blur the output of the previous ramp, then interpolate
// in premultiplied colour space so translucent text never doubles up.
fragment float4 glassEdgeBlend(float4 p [[position]], constant float4 &band [[buffer(0)]],
    texture2d<float> original [[texture(0)]],texture2d<float> softened [[texture(1)]]) {
    uint2 pixel = uint2(p.xy);
    float x=band.w>0.5f ? p.y : p.x;
    float dist=min(x,band.x-x);
    float amount=clamp((band.y-dist)/max(0.001f,band.z),0.f,1.f);
    float4 underneath = original.read(pixel);
    float4 layer = softened.read(pixel) * amount;
    return layer + (1.f-layer.a)*underneath;
}
