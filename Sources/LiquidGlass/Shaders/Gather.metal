// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
struct GatherUniforms {
    float4 uRes;
    float4 uDpr;
    float4 uO;
    float4 uSpan;
    float4 uReach;
    float4 uScale;
    float4 uGather;
    float4 uHaze;
    float4 uFront;
    float4 uWidth;
    float4 uRing;
    float4 uLean;
    float4 uWave;
    float4 uSplit;
    float4 uKeep;
    float4 uKeepR;
    float4 uKeepSoft;
};

struct GatherShader {
    constant GatherUniforms &data;
    texture2d<float> uPage;


float4 page(float2 p, float lod) {
  return uPage.sample(tri,clamp(p / data.uRes.xy,float2(0),float2(1)),level(lod));
}

float4 soft(float2 p, float r) {
  if (r < 0.4) return page(p, 0.0);
  float lod = max(0.0, log2(r * data.uDpr.x / 5.0));
  float4 acc = page(p, lod);
  for (int i = 1; i < 16; i++) {
    float fi = float(i);
    float a = fi * 2.39996;
    acc += page(p + float2(cos(a), sin(a)) * sqrt(fi / 16.0) * r, lod);
  }
  return acc / 16.0;
}

float4 shade(float2 position) {
  float4 outColor;
  float2 vUV=position/(data.uRes.xy*data.uDpr.x);
  float2 px = vUV * data.uRes.xy;
  float2 d = px - data.uO.xy;
  float dist = length(d);
  float2 dir = dist > 0.001 ? d / dist : float2(0.0);

  float within = 1.0 - smoothstep(0.6 * data.uReach.x, data.uReach.x, dist);

  float near = exp(-dist / (data.uLean.xy.y * data.uSpan.x));
  float2 move = d * data.uGather.x * data.uLean.xy.x * near;
  float blur = data.uHaze.x * data.uWave.x * data.uScale.x * near * near * smoothstep(48.0, 48.0 + 0.22 * data.uSpan.x, dist);

  float u = (dist - data.uFront.x) / data.uWidth.x;
  float crest = exp(-u * u);
  float trough = exp(-pow(abs((u + 2.6) / 1.4), 2.0));
  move -= dir * (crest * data.uWave.y - trough * data.uWave.z) * data.uRing.x * data.uScale.x;

  blur += data.uWave.w * data.uScale.x * data.uRing.x * exp(-pow(abs((u * 0.5 + 0.2) / 0.9), 2.0));

  move *= within;
  blur *= within;

  float shown = smoothstep(0.2, 1.2, length(move) + blur);

  if (data.uKeep.z > 0.0) {
    float2 q = abs(px - data.uKeep.xy) - data.uKeep.zw + data.uKeepR.x;

    shown *= smoothstep(-0.5 - data.uKeepSoft.x, 0.5, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - data.uKeepR.x);
  }

  if (shown <= 0.0) {
    outColor = float4(0.0);
    return outColor;
  }

  float2 sp = px + move;
  float4 col = soft(sp, blur);

  float split = crest * data.uRing.x * data.uSplit.x * data.uScale.x * within;
  if (split > 0.3) {
    float lod = max(0.0, log2(blur * data.uDpr.x / 5.0));
    col.r = page(sp + dir * split, lod).r;
    col.b = page(sp - dir * split, lod).b;
  }

  outColor = float4(col.rgb * shown, shown);
  return outColor;
}
};

fragment float4 glassGather(float4 coord [[position]], constant GatherUniforms &u [[buffer(0)]],
    texture2d<float> uPage [[texture(0)]]) {
    GatherShader shader {u, uPage};
    return shader.shade(coord.xy);
}
