// The edge pass from glass-carousel.tsx. Coordinates are top-down in Metal.
struct BendUniforms {
    float4 window;  // along, across, ratio, vertical
    float4 atlas;   // total width, height, cell width, height
    float4 optics;  // depth, meet, push, reach
    float4 lens;    // swell, swellReach, bow, split
    float4 count;   // columns, slides, origin.x, origin.y
    float4 box[16];
    float4 look[16];
    float4 composite;
};
inline float fall(float d, float l, float depth) {
    float e=exp(-depth/l);
    return max(0.f,(exp(-d/l)-e)/(1.f-e));
}
inline float4 sampleSlide(float2 s, float2 gx, float2 gy, constant BendUniforms& u, texture2d<float> pics) {
    for(int i=0;i<16;i++) {
        if (i>=int(u.count.y)) break;
        float4 b=u.box[i];
        float2 l=(s-b.xy)/b.zw;
        if(abs(l.x)<1.f && abs(l.y)<1.f) {
            float n=u.look[i].y;
            float2 cell=float2(fmod(n,u.count.x),floor(n/u.count.x))*(u.atlas.zw+16.f)+8.f;
            float2 k=u.atlas.zw/(2.f*b.zw)/u.atlas.xy;
            return pics.sample(tri,(cell+(l*.5f+.5f)*u.atlas.zw)/u.atlas.xy,gradient2d(gx*k,gy*k))*u.look[i].x;
        }
    }
    return float4(0);
}
fragment float4 glassBend(float4 position [[position]],constant BendUniforms& u [[buffer(0)]],texture2d<float> pictures [[texture(0)]]) {
    bool vertical=u.window.w>.5f;
    float2 at=u.count.zw+position.xy/u.window.z;
    if(vertical) at=at.yx;
    if (u.optics.y < 0.f) {
        float2 native=position.xy/u.window.z;
        return sampleSlide(native,dfdx(native),dfdy(native),u,pictures);
    }
    float left=at.x,right=u.window.x-at.x,mid=u.window.y*.5f;
    float yn=clamp((at.y-mid)/(mid*1.3f),-1.f,1.f);
    float push=u.optics.z*(1.f+u.lens.z*(1.f-yn*yn))*(fall(left,u.optics.w,u.optics.x)-fall(right,u.optics.w,u.optics.x));
    float swell=1.f+u.lens.x*(fall(left,u.lens.y,u.optics.x)+fall(right,u.lens.y,u.optics.x));
    float2 s=float2(at.x+push,mid+(at.y-mid)/swell);
    if(vertical) s=s.yx;
    float2 gx=dfdx(s),gy=dfdy(s);
    float m=clamp((min(left,right)-u.optics.x)/max(u.optics.y-u.optics.x,1.f),0.f,1.f);
    float2 physical=position.xy/u.window.z;
    float4 native=u.composite.x>0.f ? sampleSlide(physical,dfdx(physical),dfdy(physical),u,pictures) : float4(0);
    if (m>=1.f) return native;
    float4 c=sampleSlide(s,gx,gy,u,pictures);
    if(u.lens.w>0.f) {
        float2 farOffset=float2(push*u.lens.w,0.f);
        if(vertical) farOffset=farOffset.yx;
        float4 r=sampleSlide(s+farOffset,gx,gy,u,pictures),b=sampleSlide(s-farOffset,gx,gy,u,pictures);
        if(c.a>0.f)c=float4(r.a>0.f?r.r/r.a*c.a:c.r,c.g,b.a>0.f?b.b/b.a*c.a:c.b,c.a);
    }
    if (u.composite.x>0.f) return mix(c,native,m);
    return c*((1.f-m)/max(1.f-c.a*m,1e-4f));
}
