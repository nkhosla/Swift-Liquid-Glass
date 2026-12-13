// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
constant float PI = 3.14159265359;
struct BandUniforms {
    float4 uRes;
    float4 uTime;
    float4 uProgress;
    float4 uAlpha;
    float4 uTight;
    float4 uTravel;
    float4 uFrom;
    float4 uOrigin;
    float4 uEdge;
    float4 uWake;
    float4 uLine;
    float4 uDots;
    float4 uDpr;
    float4 uLinger;
    float4 uUnder;
    float4 uUnderR;
    float4 uUnderA;
    float4 uDusk;
    float4 uTones;
    float4 uStops;
    float4 uC0;
    float4 uC1;
    float4 uC2;
    float4 uC3;
    float4 uHue;
    float4 uBrightness;
    float4 uSwell;
    float4 uCurve;
    float4 uCenter;
    float4 uPalA;
    float4 uPalB;
    float4 uPalC;
    float4 uPalD;
};

struct BandShader {
    constant BandUniforms &data;


float3 pal(float t) {
  if (data.uStops.x < 0.5) return data.uPalA.xyz + data.uPalB.xyz * cos(2.0 * PI * (data.uPalC.xyz * t + data.uPalD.xyz));

  float f = fract(t) * 4.0;
  float k = smoothstep(0.0, 1.0, fract(f));
  if (f < 1.0) return mix(data.uC0.xyz, data.uC1.xyz, k);
  if (f < 2.0) return mix(data.uC1.xyz, data.uC2.xyz, k);
  if (f < 3.0) return mix(data.uC2.xyz, data.uC3.xyz, k);
  return mix(data.uC3.xyz, data.uC0.xyz, k);
}

float4 dusked(float2 gl_FragCoord, float4 c) {
  if (data.uDusk.x <= 0.0) return c;
  float2 at = float2(gl_FragCoord.x, data.uRes.xy.y - gl_FragCoord.y);
  float near = exp(-distance(at, data.uOrigin.xy) / (0.45 * min(data.uRes.xy.x, data.uRes.xy.y)));
  return float4(c.rgb, c.a + (1.0 - c.a) * data.uDusk.x * (1.0 - near));
}

float4 shade(float2 position) {
  float4 outColor;
  float2 gl_FragCoord = float2(position.x, data.uRes.xy.y-position.y);
  float2 uv = gl_FragCoord.xy / data.uRes.xy;
  float2 s = float2(uv.x, 1.0 - uv.y);   

  float clear = 1.0;
  if (data.uUnder.z > 0.0) {
    float2 q = abs(s * data.uRes.xy - data.uUnder.xy) - data.uUnder.zw + data.uUnderR.x;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - data.uUnderR.x;
    clear = mix(1.0, smoothstep(-0.5 * data.uDpr.x, 0.5 * data.uDpr.x, edge), data.uUnderA.x);
  }
  float pos = data.uTravel.xy.x + data.uProgress.x * (data.uTravel.xy.y - data.uTravel.xy.x);
  float cross = s.x;
  float unit = data.uRes.xy.y;   
  float d;
  if (data.uFrom.x > 3.5) {

    d = distance(s * data.uRes.xy, data.uOrigin.xy) / data.uRes.xy.y - pos;
  } else {

    bool sideways = data.uFrom.x > 1.5;
    float axis = sideways ? s.x : s.y;
    if (sideways) cross = s.y;
    if (fmod(data.uFrom.x, 2.0) > 0.5) axis = 1.0 - axis;
    float shape = sideways ? data.uRes.xy.x / data.uRes.xy.y : data.uRes.xy.y / data.uRes.xy.x;
    if (sideways) unit = data.uRes.xy.x;

    float c = (cross - data.uCenter.x) / 0.5;
    float cc = clamp(c, -1.0, 1.0);
    d = axis - pos + data.uCurve.x * cc * cc;

    float bend = 2.0 * data.uCurve.x * cc / 0.5 * (1.0 - smoothstep(1.0, 1.5, abs(c))) * shape;
    d /= sqrt(1.0 + bend * bend);
  }
  if (data.uWake.x > 0.5 && data.uStops.x > 0.5) {

    float far = d * unit;
    float2 at = s * data.uRes.xy;
    float turn = data.uFrom.x > 3.5 ? atan2(at.y - data.uOrigin.xy.y, at.x - data.uOrigin.xy.x) / (2.0 * PI) : cross;
    float uneven = 1.0 + data.uTones.x * (sin(turn * 2.0 * PI * 3.0 + data.uTime.x * 0.6) * 0.18 + sin(turn * 2.0 * PI * 7.0 - data.uTime.x * 0.4) * 0.08);
    float b = max(-far, 0.0) / (data.uWake.x * uneven);
    float a = max(far, 0.0) / (data.uWake.x * 0.3);
    float3 wakeCol = b < 0.07 ? mix(data.uC3.xyz, data.uC2.xyz, b / 0.07) : b < 0.22 ? mix(data.uC2.xyz, data.uC1.xyz, (b - 0.07) / 0.15) : mix(data.uC1.xyz, data.uC0.xyz, clamp((b - 0.22) / 0.4, 0.0, 1.0));
    float wakeA = step(far, 0.0) * min(0.9 * exp(-b * 4.5) + 0.35 * (1.0 - smoothstep(0.35, 1.0, b)), 1.0);
    float hazeA = step(0.0, far) * 0.45 * exp(-a * a * 1.6);
    float3 rgb = data.uC0.xyz * 0.45 * hazeA + wakeCol * wakeA;
    float alpha = hazeA + wakeA;

    float2 cell = floor(at / (16.0 * data.uDpr.x));
    float h = fract(sin(dot(cell, float2(127.1, 311.7))) * 43758.5453);
    float2 spot = (cell + 0.2 + 0.6 * float2(fract(h * 17.0), fract(h * 71.0))) * 16.0 * data.uDpr.x;
    float speck = step(1.0 - data.uDots.x * 0.35, h) * (1.0 - smoothstep(0.5 * data.uDpr.x, 1.5 * data.uDpr.x, distance(at, spot)));
    speck *= (0.5 + 0.5 * sin(data.uTime.x * 3.0 + h * 40.0)) * step(far, 0.0) * (1.0 - smoothstep(0.1, 1.0, b));
    rgb = rgb * (1.0 - speck) + float3(speck);
    alpha = alpha * (1.0 - speck) + speck;

    float behindIt = max(-d, 0.0);
    float inset = min(min(at.x, data.uRes.xy.x - at.x), min(at.y, data.uRes.xy.y - at.y)) / max(data.uEdge.x, 1.0);
    float age = clamp(behindIt / data.uLinger.x, 0.0, 1.0);
    float3 rimCol = age < 0.12 ? mix(data.uC3.xyz, data.uC2.xyz, age / 0.12) : age < 0.4 ? mix(data.uC2.xyz, data.uC1.xyz, (age - 0.12) / 0.28) : mix(data.uC1.xyz, data.uC0.xyz, (age - 0.4) / 0.6);
    rimCol = mix(rimCol, data.uC0.xyz, clamp(inset * 0.6, 0.0, 1.0));
    float rimA = exp(-inset * inset) * smoothstep(0.0, 0.04, behindIt) * (1.0 - smoothstep(0.55, 1.0, age)) * step(0.5, data.uEdge.x);
    rgb = rgb * (1.0 - rimA) + rimCol * rimA;
    alpha = alpha * (1.0 - rimA) + rimA;

    float line = 0.85 * exp(-far * far / (data.uLine.x * data.uLine.x));
    rgb = rgb * (1.0 - line) + mix(data.uC3.xyz, float3(1.0), 0.6) * line;
    alpha = alpha * (1.0 - line) + line;

    float k = min(data.uAlpha.x, 1.0);
    outColor = dusked(gl_FragCoord, float4(rgb * data.uBrightness.x * k, alpha * k) * clear);
    return outColor;
  }

  float band = exp(-d * d * data.uTight.x);

  float slope = -2.0 * d * data.uTight.x * band;
  float3 N = normalize(float3(0.0, -slope * 0.18, 1.0));

  float behind = max(-d, 0.0);
  float trail = smoothstep(0.0, 0.08, behind) * (1.0 - smoothstep(0.12, 0.65, behind)) * 0.10;
  float halo = exp(-d * d * 2.5) * 0.05 * 4.0 * data.uProgress.x * (1.0 - data.uProgress.x);

  float2 px = s * data.uRes.xy;
  float inset = min(min(px.x, data.uRes.xy.x - px.x), min(px.y, data.uRes.xy.y - px.y)) / max(data.uEdge.x, 1.0);
  float rim = exp(-inset * inset) * smoothstep(0.0, 0.12, behind) * step(0.5, data.uEdge.x);
  float intensity = clamp(max(band, trail) + halo * (1.0 - band) + rim, 0.0, 1.0);

  float ripple = sin(cross * 12.0 + uv.y * 3.0 + data.uTime.x * 0.40) * 0.015;
  float t = N.y * 0.08 + uv.y * 0.90 + cross * 0.16 + ripple + data.uHue.x + data.uTime.x * 0.04;

  float along = data.uFrom.x > 3.5 ? atan2(s.y * data.uRes.xy.y - data.uOrigin.xy.y, s.x * data.uRes.xy.x - data.uOrigin.xy.x) / (2.0 * PI) : cross;
  t += data.uTones.x * (d * 2.4 + sin(along * 2.0 * PI * 2.0 + data.uTime.x * 0.30) * 0.14 + sin(along * 2.0 * PI * 5.0 - data.uTime.x * 0.22) * 0.06);

  float near = mix(0.18, 0.05, clamp(data.uTones.x, 0.0, 1.0));
  float3 col = (pal(t) * 0.50 + pal(t - near) * 0.25 + pal(t + near) * 0.25) * data.uBrightness.x;

  float3 H = normalize(normalize(float3(0.35, 0.55, 0.9)) + float3(0.0, 0.0, 1.0));
  float fresnel = pow(1.0 - clamp(N.z, 0.0, 1.0), 3.0);
  float spec = pow(clamp(dot(N, H), 0.0, 1.0), 80.0);

  float entry = mix(0.2, 1.0, 4.0 * data.uProgress.x * (1.0 - data.uProgress.x));
  float bodyA = intensity * data.uAlpha.x * entry;
  float high = band * data.uAlpha.x * entry * data.uSwell.x;
  float3 emit = (col * fresnel * 0.55 + float3(spec) * 1.1) * high;
  outColor = dusked(gl_FragCoord, float4(col * bodyA + emit, min(bodyA + (fresnel * 0.4 + spec * 0.9) * high, 1.0)) * clear);
  return outColor;
}
};

fragment float4 glassBand(float4 coord [[position]], constant BandUniforms &u [[buffer(0)]]) {
    BandShader shader {u};
    return shader.shade(coord.xy);
}
