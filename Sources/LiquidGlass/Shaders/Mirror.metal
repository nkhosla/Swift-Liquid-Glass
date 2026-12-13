// Fade between surrounding pictures in premultiplied display space.
// Metal textures already have their origin at top left.
fragment float4 glassMirror(float4 position [[position]],
                            constant float4& blend [[buffer(0)]],
                            texture2d<float> previous [[texture(0)]],
                            texture2d<float> current [[texture(1)]]) {
    float2 st = position.xy / float2(current.get_width(), current.get_height());
    return mix(previous.sample(tri,st + blend.xy,level(0)),
               current.read(uint2(position.xy)),blend.z);
}
