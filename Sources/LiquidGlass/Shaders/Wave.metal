// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.


constant float coverZone = 60.0;
constant float PI = 3.14159265;

constant float3 spectrum[5] = {
  float3(0.571, 0.0, 0.0), float3(0.343, 0.206, 0.0), float3(0.086, 0.588, 0.086), float3(0.0, 0.206, 0.343), float3(0.0, 0.0, 0.571)
};

struct WaveUniforms {
    float4 uSize;
    float4 uPx;
    float4 uF[19];
    float4 uContent;
    float4 uRevealed;
    float4 uLens;
    float4 uLive;
    float4 uSame;
    float4 uRound;
    float4 uFloor;
    float4 uRelease;
    float4 uAmplitude;
    float4 uLensWidth;
    float4 uAberration;
    float4 uBlur;
    float4 uBlurAhead;
    float4 uBlurBehind;
    float4 uNear;
    float4 uPal[9];
    float4 uPalCount;
    float4 uAhead;
    float4 uBehind;
    float4 uLead;
    float4 uTail;
    float4 uStrength;
    float4 uRimWidth;
    float4 uRimSoftness;
    float4 uCorner;
    float4 uUneven;
    float4 uPulse;
    float4 uHairW;
    float4 uHairO;
    float4 uHairWhite;
    float4 uLumps[7];
    float4 uFlip;
};

struct WaveShader {
    constant WaveUniforms &data;
    texture2d<float> uC0;
    texture2d<float> uC1;
    texture2d<float> uC2;
    texture2d<float> uR0;
    texture2d<float> uR1;
    texture2d<float> uR2;
float4 sampleWave(texture2d<float> image,float2 uv,float lod) {
  return image.sample(tri,mix(uv,1.0-uv,data.uFlip.xy),level(lod));
}
struct Field { float d; float2 n; float2 q; float2 raw; float g; };

float heldAt(float2 p) {
  if (data.uF[16].x <= 0.0) return 1.0;
  return smoothstep(data.uF[16].x * 0.9, data.uF[16].x * 1.8, length(p - float2(data.uF[0].x, data.uF[1].x)));
}

Field fieldAt(float2 p) {
  float2 raw = p - float2(data.uF[0].x, data.uF[1].x);
  float cs = cos(data.uF[14].x), sn = sin(data.uF[14].x);
  float2 q = float2(cs * raw.x + sn * raw.y, -sn * raw.x + cs * raw.y);
  float spine = data.uF[2].x, radius = data.uF[3].x, squash = data.uF[4].x, time = data.uF[5].x, swell = data.uF[7].x;
  float mx = q.x * squash;
  float2 v = float2(max(abs(mx) - spine, 0.0), q.y);
  float l = max(length(v), 1e-3);
  float2 grad = float2(v.x * sign(q.x) * squash, v.y) / l;
  float g = max(length(grad), 1e-3);
  float bend;
  if (data.uF[15].x > 0.5) {
    float a = atan2(q.y, q.x);
    bend = 0.62 * sin(2.0 * a + time * 1.1) + 0.38 * sin(3.0 * a - time * 1.5 + 1.7);
  } else {
    float s = mx * 0.0058;
    bend = 0.62 * sin(s + time * 1.1) + 0.38 * sin(s * 2.1 - time * 1.5 + 1.7);
  }
  float2 n = grad / g;
  Field o;
  o.d = (l - radius) / g + swell * bend;
  o.n = float2(cs * n.x - sn * n.y, sn * n.x + cs * n.y);
  o.q = q;
  o.raw = raw;
  o.g = g;
  return o;
}

float3 side(texture2d<float> a, texture2d<float> b, texture2d<float> c, float2 s, float tn, float tf) {
  float2 uv = clamp(s, float2(0.5), data.uSize.xy - 0.5) / data.uSize.xy;
  float3 col = sampleWave(a, uv, 0.0).rgb;
  if (tn > 0.0) col = mix(col, sampleWave(b, uv, 0.0).rgb, tn);
  if (tf > 0.0) col = mix(col, sampleWave(c, uv, 0.0).rgb, tf);
  return col;
}

float3 lensed(int which, float2 s, float2 split, float tn, float tf) {
  if (dot(split, split) < 0.0625) {
    return which == 0 ? side(uC0, uC1, uC2, s, tn, tf) : side(uR0, uR1, uR2, s, tn, tf);
  }
  float3 o = float3(0.0);
  for (int i = 0; i < 5; i++) {
    float along = float(i) / 4.0 * 2.0 - 1.0;
    float3 c = which == 0 ? side(uC0, uC1, uC2, s + split * along, tn, tf) : side(uR0, uR1, uR2, s + split * along, tn, tf);
    o += c * spectrum[i];
  }
  return o;
}

float continuousRectSDF(float2 p, float2 halfSize, float radius) {
  float a = min(radius * 1.528665, min(halfSize.x, halfSize.y));
  float2 q = abs(p) - (halfSize - a);
  if (q.x <= 0.0 || q.y <= 0.0) return max(abs(p.x) - halfSize.x, abs(p.y) - halfSize.y);
  const float n = 3.26;
  float2 u = q / a;
  float norm = pow(pow(u.x, n) + pow(u.y, n), 1.0 / n);
  float2 gg = pow(u / max(norm, 1e-4), float2(n - 1.0));
  return (norm - 1.0) * a / max(length(gg), 1e-3);
}

float edgeSDF(float2 p, float2 halfSize, float radius) {
  if (int(data.uRound.x) == 0) return continuousRectSDF(p, halfSize, radius);
  float r = min(radius, min(halfSize.x, halfSize.y));
  float2 q = abs(p) - (halfSize - r);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float2 perimeterAt(float2 p, float2 halfSize, float r) {
  float ex = max(halfSize.x - r, 0.0);
  float ey = max(halfSize.y - r, 0.0);
  float arc = 0.5 * PI * r;
  float P = 4.0 * (ex + ey + arc);
  float ax = abs(p.x), ay = abs(p.y);
  if (ax > ex && ay > ey) {
    float2 v = p - float2(sign(p.x) * ex, sign(p.y) * ey);
    float a, base;
    if (p.x >= 0.0 && p.y < 0.0) { a = atan2(v.x, -v.y); base = ex; }
    else if (p.x >= 0.0) { a = atan2(v.y, v.x); base = ex + arc + 2.0 * ey; }
    else if (p.y >= 0.0) { a = atan2(-v.x, v.y); base = 3.0 * ex + 2.0 * arc + 2.0 * ey; }
    else { a = atan2(-v.y, -v.x); base = 3.0 * ex + 3.0 * arc + 4.0 * ey; }
    return float2(base + r * clamp(a, 0.0, 0.5 * PI), P);
  }
  bool sideHit = ax > ex ? true : (ay > ey ? false : (halfSize.x - ax) < (halfSize.y - ay));
  if (sideHit) return float2(p.x >= 0.0 ? ex + arc + (p.y + ey) : 3.0 * ex + 3.0 * arc + 2.0 * ey + (ey - p.y), P);
  return float2(p.y < 0.0 ? (p.x >= 0.0 ? p.x : P + p.x) : ex + 2.0 * arc + 2.0 * ey + (ex - p.x), P);
}

float rimThickness(float s, float P) {
  float t = 0.08;
  for (int i = 0; i < 7; i++) {
    float ds = s - data.uLumps[i].xyz.x;
    ds -= P * floor(ds / P + 0.5);
    float k = ds / data.uLumps[i].xyz.y;
    t += data.uLumps[i].xyz.z * exp(-k * k);
  }
  return t / 1.0498;
}

float dither(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))) - 0.5; }

float3 paletteAt(float u) {
  float x = fract(u) * float(int(data.uPalCount.x));
  int i = min(int(x), int(data.uPalCount.x) - 1);
  int j = i + 1 == int(data.uPalCount.x) ? 0 : i + 1;
  float m = fract(x);
  m = m * m * (3.0 - 2.0 * m);
  return mix(data.uPal[i].xyz, data.uPal[j].xyz, m);
}

float3 oklabToSRGB(float3 c) {
  float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
  float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
  float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
  l = l * l * l; m = m * m * m; s = s * s * s;
  float3 lin = clamp(float3(
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  ), 0.0, 1.0);
  return mix(12.92 * lin, 1.055 * pow(lin, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), lin));
}

float4 shade(float2 position) {
  float4 outColor;
  float2 pos = mix(position, data.uPx.xy - position, data.uFlip.xy); float2 gl_FragCoord = float2(pos.x, data.uPx.xy.y-pos.y);
  float2 p = float2(gl_FragCoord.x, data.uPx.xy.y - gl_FragCoord.y) * (data.uSize.xy.x / data.uPx.xy.x);

  if (int(data.uLive.x) == 0) {
    outColor = float4(int(data.uRevealed.x) == 1 ? sampleWave(uR0, p / data.uSize.xy, 0.0).rgb : sampleWave(uC0, p / data.uSize.xy, 0.0).rgb, 1.0);
    return outColor;
  }

  Field w = fieldAt(p);
  float energy = data.uF[6].x, gravity = data.uF[10].x;
  float held = heldAt(p);

  float2 s = p;
  float2 split = float2(0.0);
  if (int(data.uLens.x) == 1) {
    float u = w.d / (data.uLensWidth.x * (w.d > 0.0 ? 0.85 : 1.5));
    float lift = exp(-u * u);
    float r = max(length(w.raw), 1.0);
    float2 swollen = w.n * energy * data.uAmplitude.x * lift * held;
    float2 inward = w.raw / r;
    s = p - swollen + inward * gravity * exp(-r / 900.0) * held;
    split = (swollen - inward * gravity * exp(-r / 240.0) * held) * data.uAberration.x;
  }

  float bu = w.d / (w.d > 0.0 ? data.uBlurAhead.x : data.uBlurBehind.x);
  float radius = energy * data.uBlur.x * exp(-bu * bu) * held;
  float tn = clamp(radius / max(data.uNear.x, 1e-3), 0.0, 1.0);
  tn = tn * tn * (3.0 - 2.0 * tn);
  float tf = clamp((radius - data.uNear.x) / max(data.uBlur.x - data.uNear.x, 1e-3), 0.0, 1.0);
  tf = tf * tf * (3.0 - 2.0 * tf);

  float cover = 1.0;
  if (int(data.uContent.x) == 1 && data.uF[17].x > 0.5) cover = smoothstep(-coverZone, coverZone, w.d);
  if (int(data.uContent.x) == 0) cover = 0.0;

  float own = data.uFloor.x;
  if (own < 1.0) {
    float moved = max(smoothstep(0.03, 0.4, length(s - p)), smoothstep(0.03, 0.4, length(split)));
    own = max(own, max(moved, smoothstep(0.0, 0.6, radius)));

    float kept = data.uRelease.x > 0.0 ? smoothstep(-data.uRelease.x - 40.0, -data.uRelease.x, w.d) : 1.0;
    if (int(data.uSame.x) == 0 && int(data.uContent.x) == 1) own = max(own, (1.0 - smoothstep(0.9, 1.0, cover)) * kept);
  }

  float3 col = float3(0.0);
  if (own > 0.0) {
    if (int(data.uSame.x) == 1) {
      col = lensed(0, s, split, tn, tf);
    } else {
      bool showRevealed = int(data.uRevealed.x) == 1 && w.d <= coverZone + 6.0 && cover < 1.0;
      if (showRevealed) col = lensed(1, s, split, tn, tf);
      if (cover > 0.0) col = mix(col, lensed(0, s, split, tn, tf), cover);
    }
  }

  float d = w.d, time = data.uF[5].x, glow = data.uF[11].x, rim = data.uF[13].x;
  float2 c = p - data.uSize.xy * 0.5;
  float inset = max(-edgeSDF(c, data.uSize.xy * 0.5, data.uCorner.x), 0.0);
  bool nearEdge = rim > 0.0 && inset < max(data.uRimWidth.x * 2.2 * (1.0 + 1.9 * data.uUneven.x), data.uHairW.x * 0.5 + 0.75);
  if (glow <= 0.0 && !nearEdge) {
    outColor = float4((col + dither(gl_FragCoord.xy) / 255.0) * own, own);
    return outColor;
  }
  bool ring = data.uF[15].x > 0.5;
  float turn = atan2(w.q.y, w.q.x);
  float along = w.q.x * 0.0068;
  float lobes = ring
    ? 0.5 + 0.5 * sin(2.0 * turn + time * 1.4) * cos(turn - time * 0.7 + 1.2)
    : 0.5 + 0.5 * sin(along * 1.3 + time * 1.4) * cos(along * 0.6 - time * 0.7 + 1.2);
  float bandA = 0.0;
  if (glow > 0.0 && d < data.uLead.x) {
    if (d >= 0.0) {
      float k = 1.0 - d / data.uLead.x;
      bandA = k * k * k * (k * (k * 6.0 - 15.0) + 10.0);
    } else {
      bandA = pow(1.0 - clamp(-d / (data.uTail.x * mix(0.6, 1.3, lobes)), 0.0, 1.0), 2.3);
    }
    bandA *= glow * data.uStrength.x * mix(0.6, 1.0, exp(-inset / 140.0)) * held;
  }
  float aroundA = atan2(c.y / data.uSize.xy.y, c.x / data.uSize.xy.x);
  float rimA = 0.0;
  float hairA = 0.0;
  float shimmer = 0.5;
  if (nearEdge) {
    float2 edge = perimeterAt(c, data.uSize.xy * 0.5, data.uCorner.x);
    float thickness = 1.0;
    if (data.uUneven.x > 0.0) thickness = max(1.0 + (rimThickness(edge.x, edge.y) - 1.0) * data.uUneven.x, 0.04);
    float hk = inset / (data.uRimWidth.x * thickness);
    float hug = exp(-hk * hk);
    float reached = 1.0 - smoothstep(-data.uLead.x * 0.7, data.uLead.x * 0.5, d);
    float kept = smoothstep(-data.uRimSoftness.x, data.uRimSoftness.x, d + (data.uF[3].x - data.uF[12].x) / w.g);
    shimmer = 0.5 + 0.5 * sin(time * 3.4 - edge.x / edge.y * 4.0 * PI);
    rimA = hug * reached * kept * rim * mix(1.0, 0.7 + 0.3 * shimmer, data.uPulse.x);
    if (data.uHairW.x > 0.0) {
      float line = 1.0 - smoothstep(data.uHairW.x * 0.5, data.uHairW.x * 0.5 + 0.75, inset);
      float hairKept = smoothstep(-data.uRimSoftness.x, data.uRimSoftness.x, d + (data.uF[3].x - data.uF[18].x) / w.g);
      hairA = line * reached * hairKept * rim * data.uHairO.x
        * mix(0.5, 1.0, smoothstep(0.1, 1.5, thickness))
        * mix(1.0, 0.55 + 0.45 * shimmer, data.uPulse.x);
    }
  }
  float a = 1.0 - (1.0 - bandA) * (1.0 - rimA);
  float total = 1.0 - (1.0 - a) * (1.0 - hairA);
  if (total <= 0.0005) {
    outColor = float4((col + dither(gl_FragCoord.xy) / 255.0) * own, own);
    return outColor;
  }
  float flow = 0.62 + (ring ? turn / (2.0 * PI) : along * 0.2) + time * 0.13 + d * 0.0015 + (ring ? 0.0 : 0.05 * sin(w.q.y * 0.009 + time));
  float3 lab = paletteAt(flow);
  lab = mix(lab, data.uAhead.xyz, 0.5 * exp(-pow(abs((d - 30.0) / 50.0), 2.0)));
  lab = mix(lab, data.uBehind.xyz, 0.5 * exp(-pow(abs((d + 84.0) / 72.0), 2.0)));
  lab.yz *= 1.22;
  lab = mix(lab, float3(0.99, 0.0, 0.0), 0.7 * exp(-pow(abs((d + 8.0) / 26.0), 2.0)));
  float3 rimLab = paletteAt(aroundA / (2.0 * PI) + time * (0.12 + 0.25 * data.uPulse.x) + inset * 0.0012);
  rimLab.yz *= 1.1;
  lab = mix(lab, rimLab, rimA / (rimA + bandA + 1e-4));
  float3 rgb = oklabToSRGB(lab);
  if (hairA > 0.0) {
    float3 hair = mix(oklabToSRGB(rimLab), float3(1.0), data.uHairWhite.x * (0.5 + 0.5 * shimmer));
    rgb = (rgb * a * (1.0 - hairA) + hair * hairA) / total;
  }
  float noise = dither(gl_FragCoord.xy) * 2.0 / 255.0;

  float over = clamp(total + noise, 0.0, 1.0);
  outColor = float4(col * own * (1.0 - over) + clamp(rgb + noise, 0.0, 1.0) * over, 1.0 - (1.0 - own) * (1.0 - over));
  return outColor;
}
};

fragment float4 glassWave(float4 coord [[position]], constant WaveUniforms &u [[buffer(0)]],
    texture2d<float> uC0 [[texture(0)]],
    texture2d<float> uC1 [[texture(1)]],
    texture2d<float> uC2 [[texture(2)]],
    texture2d<float> uR0 [[texture(3)]],
    texture2d<float> uR1 [[texture(4)]],
    texture2d<float> uR2 [[texture(5)]]) {
    WaveShader shader {u, uC0, uC1, uC2, uR0, uR1, uR2};
    return shader.shade(coord.xy);
}

// Distortion Waves DOT_VERT and DOT_FRAG, adapted for premultiplied Metal
// point sprites. Copyright (c) 2026 Jakub Antalik, MIT. See ThirdPartyNotices.
struct GlassParticleVertex {
    float4 position [[position]];
    float pointSize [[point_size]];
    float3 data;
};

vertex GlassParticleVertex glassDotVertex(uint i [[vertex_id]],
                                          constant float4 &geometry [[buffer(0)]],
                                          device const float4 *dots [[buffer(1)]]) {
    float3 dot = dots[i].xyz;
    float2 p = dot.xy / geometry.xy;
    GlassParticleVertex out;
    out.position = float4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    out.pointSize = geometry.w;
    out.data = float3(dot.z, geometry.z, geometry.w);
    return out;
}

fragment float4 glassDotFragment(GlassParticleVertex in [[stage_in]], float2 uv [[point_coord]]) {
    float alpha = fract(in.data.x);
    float diameter = floor(in.data.x) / 10.0;
    float radius = length(uv - 0.5) * in.data.z;
    float edge = diameter * in.data.y * 0.5;
    return float4(alpha * saturate(edge - radius + 0.5));
}
