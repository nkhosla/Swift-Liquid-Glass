// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
struct SurfaceUniforms {
    float4 uSize;
    float4 uCenter;
    float4 uHalf;
    float4 uLightDir;
    float4 uUnit;
    float4 uDevicePx;
    float4 uRadius;
    float4 uBevel;
    float4 uBodyX;
    float4 uBand;
    float4 uFieldRadius;
    float4 uCorners;
    float4 uFieldCorners;
    float4 uDrop;
    float4 uDrops[4];
    float4 uDropCount;
    float4 uBlob;
    float4 uBlobShape;
    float4 uBlobNeck;
    float4 uBlobFade;
    float4 uRim;
    float4 uCaustic;
    float4 uInner;
    float4 uTopRefl;
    float4 uTopBase;
    float4 uRimWidth;
    float4 uFresnel;
    float4 uShadow;
    float4 uShadowSoft;
    float4 uShadowOffset;
    float4 uShadowFlush;
    float4 uLightMix;
    float4 uEdgeClear;
    float4 uSurface;
    float4 uColor;
    float4 uBorder;
    float4 uBorderWidth;
    float4 uBorderAlpha;
    float4 uOutline;
    float4 uOutlineWidth;
    float4 uTextured;
    float4 uRefract;
    float4 uMag;
    float4 uDisp;
    float4 uBlurCenter;
    float4 uBlurEdge;
    float4 uBlurShift;
    float4 uFrost;
    float4 uFrostBlur;
    float4 uFrostMix;
    float4 uFrostEdge;
    float4 uSaturation;
    float4 uBendCurve;
    float4 uEdgeBand;
    float4 uRadial;
    float4 uBezel;
    float4 uBezelShine;
    float4 uGlow;
    float4 uGlowHalo;
    float4 uGlowBlob;
    float4 uLight;
    float4 uBlobMat;
    float4 uBlobLine;
    float4 uBlobLook;
    float4 uFrostPass;
    float4 uBackSkip;
    float4 uCssPx;
    float4 uAroundBox;
    float4 uAroundScale;
    float4 uReach;
    float4 uMirror;
    float4 uSeen;
    float4 uBounce;
    float4 uFall;
    float4 uSoft;
    float4 uUnder;
    float4 uNearCount;
    float4 uNear[4];
    float4 uNearShape[4];
    float4 uNearTint[4];
    float4 uNearLine[4];
    float4 uNearLook[4];
    float4 uNearShade[4];
    float4 uNearMirror[4];
    float4 uNearGlow[4];
    float4 uNearLight[4];
    float4 uNearPair[4];
    float4 uNearFade;
    float4 uUV;
};

struct SurfaceShader {
    constant SurfaceUniforms &u;
    texture2d<float> uBack;
    texture2d<float> uFront;
    texture2d<float> uAround; texture2d<float> uFrostPic;


float2 toUv(float2 d) {
  float2 q = d * u.uUnit.x;
  return clamp(float2(q.x / u.uSize.xy.x, 1.0 - q.y / u.uSize.xy.y), float2(0.0005), float2(0.9995));
}
float3 backdrop(float2 st, float lod) {
  float4 c = readLevel(uBack, st * u.uUV.xy + u.uUV.zw, max(lod - u.uBackSkip.x, 0.0));
  return c.rgb + (1.0 - c.a) * u.uSurface.xyz;
}

float3 around(float2 d, float spread) {
  float2 st = clamp((d - u.uAroundBox.xy) / u.uAroundBox.zw, float2(0.002), float2(0.998));
  float4 c = readLevel(uAround, float2(st.x, 1.0 - st.y), log2(max(spread * u.uAroundScale.x, 1.0)));
  return c.rgb + (1.0 - c.a) * u.uSurface.xyz;
}

float3 frosted(float2 p, float sigma) {
  float lod = max(log2(sigma * 0.8 * u.uUnit.x) - 0.5, 0.0);
  float3 sum = float3(0.0);
  float total = 0.0;
  for (int i = 0; i < 32; i++) {
    float f = float(i) + 0.5;
    float r = sqrt(f / 32.0) * 2.5 * sigma;
    float a = f * 2.39996323;
    float w = exp(-0.5 * r * r / (sigma * sigma));
    sum += backdrop(toUv(p + r * float2(cos(a), sin(a))), lod) * w;
    total += w;
  }
  return sum / total;
}

float3 bent(float2 p, float2 bend, float split, float lod) {
  return float3(
    backdrop(toUv(p + bend * (1.0 + split)), lod).r,
    backdrop(toUv(p + bend), lod).g,
    backdrop(toUv(p + bend * (1.0 - split)), lod).b);
}
float roundRect(float2 p, float2 b, float r) {
  float2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float bodyRect(float2 p, float4 r) {
  return roundRect(p, u.uHalf.xy, p.x < 0.0 ? (p.y < 0.0 ? r.x : r.w) : (p.y < 0.0 ? r.y : r.z));
}
float melt(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0);
  return mix(a, b, h) - k * h * (1.0 - h);
}

float bodyShape(float2 p) {
  float body = bodyRect(p - float2(u.uBodyX.x, 0.0), u.uCorners);
  if (u.uDrop.xyz.y > 0.0) {
    float d = length(p - float2(u.uDrop.xyz.x, 0.0)) - u.uDrop.xyz.y;
    float k = max(u.uDrop.xyz.z, 1e-3);
    float h = clamp(0.5 + 0.5 * (d - body) / k, 0.0, 1.0);
    body = mix(d, body, h) - k * h * (1.0 - h);
  }

  for (int i = 0; i < 4; i++) {
    if (float(i) >= u.uDropCount.x) break;
    body = melt(length(p - u.uDrops[i].xy) - u.uDrops[i].z, body, max(u.uDrops[i].w, 1e-3));
  }
  return body;
}

float blobSoft(float2 p) {
  float k = u.uBlobShape.xy.y;
  if (u.uBlobNeck.xy.y > 0.0) {
    float n = (p.x - u.uBlobNeck.xy.x) / u.uBlobNeck.xy.y;

    k *= exp(0.2 - sqrt(n * n + 0.04));
  }

  if (u.uBlobFade.xy.x > 0.0) {
    float back = smoothstep(-u.uHalf.xy.y, -u.uHalf.xy.y + 2.0 * u.uHalf.xy.y * max(u.uBlobFade.xy.y, 0.01), p.y * sign(u.uBlob.y));
    k *= mix(1.0, back, u.uBlobFade.xy.x);
  }
  return max(k, 1e-3);
}

float selfShape(float2 p) {
  float s = bodyShape(p);
  if (u.uBlobShape.xy.y <= 0.0) return s;
  return melt(roundRect(p - u.uBlob.xy, u.uBlob.zw, u.uBlobShape.xy.x), s, blobSoft(p));
}

float nearBox(int i, float2 p) {
  return roundRect(p - u.uNear[i].xy, u.uNear[i].zw, u.uNearShape[i].x);
}

float shape(float2 p) {
  float s = selfShape(p);
  for (int i = 0; i < 4; i++) {
    if (float(i) >= u.uNearCount.x) break;
    s = melt(nearBox(i, p), s, max(u.uNearShape[i].z, 1e-3));
  }
  return s;
}

float caster(float2 p) {
  return u.uBlobShape.xy.y > 0.0 && u.uBlobLine.z > 0.5 ? bodyShape(p) : shape(p);
}

float field(float2 p) {
  float f = bodyRect(p - float2(u.uBodyX.x, 0.0), u.uFieldCorners);
  if (u.uBlobShape.xy.y > 0.0) f = melt(roundRect(p - u.uBlob.xy, u.uBlob.zw, u.uBlobShape.xy.x), f, blobSoft(p));
  for (int i = 0; i < 4; i++) {
    if (float(i) >= u.uNearCount.x) break;
    f = melt(roundRect(p - u.uNear[i].xy, u.uNear[i].zw, u.uNearShape[i].y), f, max(u.uNearShape[i].z, 1e-3));
  }
  return f;
}

float dim(float k) { return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2); }
float3 dim(float3 k) { return pow(clamp(k, 0.0, 1.0), float3(1.0 / 2.2)); }
float height(float2 p, float bevel) {
  float t = pow(clamp(-shape(p) / bevel, 0.0, 1.0), 1.0 / 1.4);
  return sqrt(1.0 - (1.0 - t) * (1.0 - t));
}

float radialRatio(float d) {
  return clamp(1.0 - abs(d) / (min(u.uHalf.xy.x, u.uHalf.xy.y) * u.uEdgeBand.x / 0.35), 0.0, 1.0);
}

float2 radialBend(float2 q, float d) {
  float2 c = q - float2(u.uBodyX.x, 0.0);
  float k = pow(radialRatio(d), u.uBendCurve.x) * smoothstep(1.5 * u.uCssPx.x, -0.5 * u.uCssPx.x, d);
  return -c / max(length(c), 1e-4) * k * u.uRadial.xy;
}

float3 frostedRadial(float2 q, float dq, float sigma) {
  float lod = max(log2(sigma * 0.8 * u.uUnit.x) - 0.5, 0.0);
  float3 sum = float3(0.0);
  float total = 0.0;
  for (int i = 0; i < 32; i++) {
    float f = float(i) + 0.5;
    float r = sqrt(f / 32.0) * 2.5 * sigma;
    float a = f * 2.39996323;
    float2 t = q + r * float2(cos(a), sin(a));

    float dt = shape(t);
    float w = exp(-0.5 * r * r / (sigma * sigma)) * step(dt, 0.0);
    sum += backdrop(toUv(u.uCenter.xy + t + radialBend(t, dt)), lod) * w;
    total += w;
  }
  return total > 1e-4 ? sum / total : backdrop(toUv(u.uCenter.xy + q + radialBend(q, dq)), lod);
}

float frostDeep(float d) {
  if (u.uFrostPass.x < 1.5) return 0.0;
  float band = 4.0 * u.uFrostPass.y * u.uDevicePx.x;
  return 1.0 - smoothstep(-band, -0.5 * band, d);
}
float3 frostPicture(float2 gl_FragCoord) {
  return readLevel(uFrostPic, gl_FragCoord.xy * u.uFrostPass.zw).rgb;
}

float4 shade(float2 position) {
  float4 outColor;
  float2 gl_FragCoord = float2(position.x, u.uSize.xy.y - position.y);

  bool pre = u.uFrostPass.x > 0.5 && u.uFrostPass.x < 1.5;
  float2 fc = pre ? gl_FragCoord.xy * u.uFrostPass.y : gl_FragCoord.xy;
  float frostReach = pre ? 1.0 + 2.0 * u.uFrostPass.y * u.uDevicePx.x : 1.0;
  float2 px = float2(fc.x, u.uSize.xy.y - fc.y);
  float2 local = px / u.uUnit.x - u.uCenter.xy;
  float dist = shape(local);

  float side = -1.0;
  float share = 1.0;
  float mine = dist;
  float nearTotal = 1.0;
  float nearT[4] = {};
  float nearD[4] = {};
  float scale = 1.0;
  float bevel = u.uBevel.x;
  float refract = u.uRefract.x;
  float blurShift = u.uBlurShift.x;
  float shadowAmount = u.uShadow.x;
  float shadowSoft = u.uShadowSoft.x;
  float shadowOffset = u.uShadowOffset.x;
  float ny = local.y / u.uHalf.xy.y;
  float nx = (local.x - u.uBodyX.x) / u.uHalf.xy.x;
  float ly = local.y;
  float2 lightDir = u.uLightDir.xy;
  float3 lineColor = u.uBorder.xyz;
  float lineAlpha = step(1e-4, u.uBorderWidth.x) * u.uBorderAlpha.x;
  float lineWidth = u.uBorderWidth.x;
  float3 mirrorShape = float3(u.uMirror.z, u.uReach.x, u.uSoft.x);
  float glowNear = 0.0;
  float lightNear = 0.0;
  float ownLight = 1.0;
  if (u.uNearCount.x > 0.0) {
    mine = selfShape(local);
    float nearest = 1e9;
    float sumScale = 1.0;
    float sumBevel = u.uBevel.x;
    float sumRefract = u.uRefract.x;
    float3 sumShadow = float3(u.uShadow.x, u.uShadowSoft.x, u.uShadowOffset.x);
    float3 sumPlace = float3(ny, nx, ly);
    float2 sumDir = u.uLightDir.xy;
    float3 sumLine = u.uBorder.xyz * lineAlpha;
    float sumAlpha = lineAlpha;
    float sumWidth = u.uBorderWidth.x * lineAlpha;
    float3 sumMirror = mirrorShape;
    float apartAll = 0.0;
    float glowJoined = 0.0;
    float lightJoined = 0.0;
    for (int i = 0; i < 4; i++) {
      if (float(i) >= u.uNearCount.x) break;
      float d = nearBox(i, local);
      nearD[i] = d;
      nearest = min(nearest, d);

      float t = clamp(0.5 + (mine - d) / max(u.uNearShape[i].z, 1e-3), 0.0, 1.0);
      nearT[i] = t;
      float r = t / max(1.0 - t, 1e-4);
      nearTotal += r;
      float4 n = u.uNear[i];
      sumScale += r * u.uNearShade[i].w;
      sumBevel += r * u.uNearShape[i].w;
      sumRefract += r * u.uNearLook[i].x;
      sumShadow += r * u.uNearShade[i].xyz;
      sumPlace += r * float3((local.y - n.y) / n.w, (local.x - n.x) / n.z, local.y - n.y);
      sumDir += r * float2(cos(u.uNearLook[i].w), sin(u.uNearLook[i].w));
      float a = u.uNearLine[i].w;
      sumLine += r * a * u.uNearLine[i].rgb;
      sumAlpha += r * a;
      sumWidth += r * a * u.uNearLook[i].z;
      sumMirror += r * u.uNearMirror[i].xyz;

      float join = u.uNearPair[i].xy.y * exp(-max(d - mine, 0.0) / max(u.uHalf.xy.y * u.uNearFade.x, 0.5));
      float apart = r * (1.0 - join);
      apartAll += apart;
      float2 gd = (local - u.uNearGlow[i].xy) / max(u.uNearGlow[i].z, 1.0);
      float glow = u.uNearGlow[i].w * exp(-dot(gd, gd));
      float light = u.uNearLight[i].w * max(1.0 - length(local - u.uNearLight[i].xy) / max(u.uNearLight[i].z, 1e-3), 0.0);
      glowNear += apart * glow;
      lightNear += apart * light;
      glowJoined += join * glow;
      lightJoined += join * light;
    }
    side = mine - nearest;
    share = clamp(0.5 - side / (4.0 * u.uDevicePx.x), 0.0, 1.0);

    scale = sumScale / nearTotal;
    bevel = sumBevel / nearTotal;
    refract = sumRefract / nearTotal;
    blurShift = u.uBlurShift.x + log2(max(scale, 1e-3));
    shadowAmount = sumShadow.x / nearTotal;
    shadowSoft = sumShadow.y / nearTotal;
    shadowOffset = sumShadow.z / nearTotal;
    ny = sumPlace.x / nearTotal;
    nx = sumPlace.y / nearTotal;
    ly = sumPlace.z / nearTotal;
    if (dot(sumDir, sumDir) > 1e-6) lightDir = normalize(sumDir);
    lineAlpha = sumAlpha / nearTotal;
    if (sumAlpha > 1e-4) {
      lineColor = sumLine / sumAlpha;
      lineWidth = sumWidth / sumAlpha;
    }
    mirrorShape = sumMirror / nearTotal;
    glowNear = glowNear / nearTotal + glowJoined;
    lightNear = lightNear / nearTotal + lightJoined;
    ownLight = 1.0 - apartAll / nearTotal;
  }

  float vFade = smoothstep(-0.1, 0.9, ny) * 0.92 + 0.08;

  float outside = mix(smoothstep(-4.0 * scale, 14.0 * scale, dist), 1.0, u.uShadowFlush.x);
  float near = 1.0 - smoothstep(-6.0 * scale, shadowSoft, caster(local - float2(0.0, shadowOffset)));
  float far = 1.0 - smoothstep(-10.0 * scale, shadowSoft * 1.5, caster(local - float2(0.0, shadowOffset * 1.6)));
  float border = min(min(px.x, px.y), min(u.uSize.xy.x - px.x, u.uSize.xy.y - px.y));
  float sh = clamp((near + far) * shadowAmount * vFade * outside, 0.0, 0.85) * smoothstep(0.0, 14.0, border);

  float stacked = 0.0;
  if (u.uNearCount.x > 0.0) {
    for (int i = 0; i < 4; i++) {
      if (float(i) >= u.uNearCount.x) break;
      float4 n = u.uNear[i];
      float gapX = abs(n.x - u.uBodyX.x) - u.uHalf.xy.x - n.z;
      float gapY = abs(n.y) - u.uHalf.xy.y - n.w;
      stacked = max(stacked, smoothstep(0.0, 1.0, (gapY - gapX) / max(min(u.uHalf.xy.y, n.w), 1e-3)));
    }
    if (stacked > 0.0) {
      bool alone = u.uBlobShape.xy.y > 0.0 && u.uBlobLine.z > 0.5;
      float2 nearAt = local - float2(0.0, u.uShadowOffset.x);
      float2 farAt = local - float2(0.0, u.uShadowOffset.x * 1.6);
      float ownNear = 1.0 - smoothstep(-6.0, u.uShadowSoft.x, alone ? bodyShape(nearAt) : selfShape(nearAt));
      float ownFar = 1.0 - smoothstep(-10.0, u.uShadowSoft.x * 1.5, alone ? bodyShape(farAt) : selfShape(farAt));
      float ownFade = smoothstep(-0.1, 0.9, local.y / u.uHalf.xy.y) * 0.92 + 0.08;
      float ownOutside = mix(smoothstep(-4.0, 14.0, mine), 1.0, u.uShadowFlush.x);
      float own = clamp((ownNear + ownFar) * u.uShadow.x * ownFade * ownOutside, 0.0, 0.85) * smoothstep(0.0, 14.0, border);
      sh = mix(sh, own, stacked);
    }
  }
  float4 outsideCol = float4(0.0, 0.0, 0.0, 1.0 - dim(1.0 - sh));

  float glowAt = 0.0;
  if (u.uGlow.w > 0.0) {
    float2 gd = (local - u.uGlow.xy) / max(u.uGlow.z, 1.0);
    glowAt = u.uGlow.w * exp(-dot(gd, gd));
    if (u.uGlowHalo.xy.x > 0.5) {

      float edgeDist = u.uGlowHalo.xy.x > 1.5 ? roundRect(local - u.uBlob.xy, u.uBlob.zw, u.uBlobShape.xy.x) : bodyRect(local - float2(u.uBodyX.x, 0.0), u.uCorners);
      float halo = glowAt * u.uGlowHalo.xy.y * exp(-max(edgeDist, 0.0) / 28.0) * smoothstep(0.0, 14.0, border);
      float pageL = max(dot(u.uSurface.xyz, float3(0.2126, 0.7152, 0.0722)), 1e-4);
      float pageMax = max(max(u.uSurface.xyz.r, u.uSurface.xyz.g), u.uSurface.xyz.b);
      float cover = clamp((pow(pageL, 1.0 / (1.0 + halo)) / pageL - 1.0) * pageMax / max(1.0 - pageMax, 1e-3), 0.0, 1.0);
      outsideCol = float4(u.uSurface.xyz / max(pageMax, 1e-3) * cover, cover + outsideCol.a * (1.0 - cover));
    }
  }

  float aa = max(fwidth(dist), 1e-4);
  float mask = 1.0 - smoothstep(-aa, aa, dist);

  float cover = 1.0;
  if (u.uNearCount.x > 0.0) {

    outsideCol *= stacked > 0.0 ? mix(share, 1.0, stacked) : share;
    float fade = 4.0 * u.uCssPx.x;
    for (int i = 0; i < 4; i++) {
      if (float(i) >= u.uNearCount.x) break;
      float s = mine - nearD[i];
      if (u.uNearPair[i].xy.x > 0.5) cover *= step(s, fade + 2.0 * u.uDevicePx.x);
      else cover *= smoothstep(fade, -fade, s);
    }
    if (cover <= 0.0 && !pre) {
      outColor = outsideCol * (1.0 - mask);
      return outColor;
    }
  }
  if (mask <= 0.0 && !pre) {
    outColor = outsideCol;
    return outColor;
  }

  float lit = 1.0;
  if (u.uBlobShape.xy.y > 0.0) lit = 1.0 - smoothstep(-2.0, 8.0, bodyRect(local - float2(u.uBodyX.x, 0.0), u.uCorners));

  float own = (1.0 - lit) * u.uBlobLine.z;
  float frostCover = mix(u.uFrost.x, u.uBlobMat.x, own);
  float frostBlur = mix(u.uFrostBlur.x, u.uBlobMat.y, own);
  float bendCurve = mix(u.uBendCurve.x, u.uBlobMat.z, own);
  float edgeBand = mix(u.uEdgeBand.x, u.uBlobMat.w, own);

  float e = 1.25 * scale;
  float h = height(local, bevel);
  float2 grad = float2(height(local + float2(e, 0.0), bevel) - h, height(local + float2(0.0, e), bevel) - h) / e;
  float3 normal = normalize(float3(-grad * 42.0 * scale, 1.0));
  float depth = clamp(1.0 - h, 0.0, 1.0);
  float edge = 1.0 - smoothstep(0.0, bevel * edgeBand, -dist);
  float2 dir = normalize(float2(shape(local + float2(e, 0.0)) - dist, shape(local + float2(0.0, e)) - dist) + 1e-6);

  float3 glass;
  if (u.uTextured.x > 0.5 && u.uBezel.x > 0.0) {

    float fd = field(local);
    float2 way = normalize(float2(field(local + float2(e, 0.0)) - fd, field(local + float2(0.0, e)) - fd) + 1e-6);
    float x = clamp(-dist / u.uBezel.x, 0.0, 1.0);
    float pull = u.uBezel.y * (1.0 - sqrt((2.0 - x) * x));
    float2 middle = u.uCenter.xy + float2(u.uBodyX.x, 0.0);
    float2 base = middle + (local - float2(u.uBodyX.x, 0.0)) / u.uBezel.z - way * pull;
    float2 spread = way * pull * u.uBezel.w;

    bool split = dot(spread, spread) * u.uUnit.x * u.uUnit.x >= 0.04;
    if (frostBlur > 0.0 && dist < frostReach) {

      float deep = frostDeep(dist);
      float3 frost = deep > 0.0 ? frostPicture(gl_FragCoord) : float3(0.0);
      if (deep < 1.0) {
        float3 here = split
          ? float3(frosted(base + spread * 0.7778, frostBlur).r, frosted(base, frostBlur).g, frosted(base - spread * 0.7778, frostBlur).b)
          : frosted(base, frostBlur);
        frost = mix(here, frost, deep);
      }
      if (pre) {
        outColor = float4(frost, 1.0);
        return outColor;
      }
      glass = frost;
    } else if (split) {

      float wide = max(log2(max(length(spread) * u.uUnit.x / 3.0, 1.0)), 0.0);
      float3 a = backdrop(toUv(base + spread), wide);
      float3 b = backdrop(toUv(base + spread * 0.6667), wide);
      float3 c = backdrop(toUv(base + spread * 0.3333), wide);
      float3 d = backdrop(toUv(base), wide);
      float3 f = backdrop(toUv(base - spread * 0.3333), wide);
      float3 g = backdrop(toUv(base - spread * 0.6667), wide);
      float3 k = backdrop(toUv(base - spread), wide);
      glass = float3(
        (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
        (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + g.g * 0.3333) / 3.0,
        (f.b * 0.3333 + g.b * 0.6667 + k.b) * 0.5);
    } else {
      glass = backdrop(toUv(base), 0.0);
    }
    if (u.uSaturation.x != 1.0) glass = max(mix(float3(dot(glass, float3(0.2126, 0.7152, 0.0722))), glass, u.uSaturation.x), 0.0);
  } else if (u.uTextured.x > 0.5 && (u.uRadial.xy.x > 0.0 || u.uRadial.xy.y > 0.0)) {

    float ratio = radialRatio(dist);
    float sharpLod = max(u.uBlurShift.x, 0.0);
    if (u.uFrostBlur.x > 0.0 && dist < frostReach) {
      float deep = frostDeep(dist);
      float3 frost = deep > 0.0 ? frostPicture(gl_FragCoord) : float3(0.0);
      if (deep < 1.0) frost = mix(frostedRadial(local, dist, u.uFrostBlur.x * mix(1.0, u.uFrostEdge.x, pow(ratio, 1.3))), frost, deep);
      if (pre) {
        outColor = float4(frost, 1.0);
        return outColor;
      }
      glass = u.uFrostMix.x < 1.0 ? mix(bent(u.uCenter.xy + local, radialBend(local, dist), u.uDisp.x * 0.35, sharpLod), frost, u.uFrostMix.x) : frost;
    } else {
      glass = bent(u.uCenter.xy + local, radialBend(local, dist), u.uDisp.x * 0.35, sharpLod);
    }
    if (u.uSaturation.x != 1.0) glass = max(mix(float3(dot(glass, float3(0.2126, 0.7152, 0.0722))), glass, u.uSaturation.x), 0.0);
  } else if (u.uTextured.x > 0.5) {

    float bendEdge = edge;
    float2 bendDir = dir;
    if (u.uBand.x > 0.0) {
      float fd = field(local);
      bendDir = normalize(float2(field(local + float2(e, 0.0)) - fd, field(local + float2(0.0, e)) - fd) + 1e-6);
      bendEdge = 1.0 - smoothstep(0.0, u.uBand.x, -fd);
    }
    float2 magnified = local / (u.uMag.x * h + 1.0);
    float2 bend = -bendDir * refract * pow(bendEdge, bendCurve);
    float split = u.uDisp.x * 0.35 * (1.0 - own);
    float lod = max(mix(u.uBlurCenter.x, u.uBlurEdge.x, pow(bendEdge, 1.3)) + blurShift, 0.0);
    float2 at = u.uCenter.xy + magnified;
    if (frostBlur > 0.0 && dist < frostReach) {

      float deep = frostDeep(dist);
      float3 frost = deep > 0.0 ? frostPicture(gl_FragCoord) : float3(0.0);
      if (deep < 1.0) frost = mix(frosted(at + bend, frostBlur * mix(1.0, u.uFrostEdge.x, pow(bendEdge, 1.3))), frost, deep);
      if (pre) {
        outColor = float4(frost, 1.0);
        return outColor;
      }
      glass = u.uFrostMix.x < 1.0 ? mix(bent(at, bend, split, lod), frost, u.uFrostMix.x) : frost;
    } else {
      glass = bent(at, bend, split, lod);
    }

    float vivid = mix(u.uSaturation.x, u.uBlobLook.w, own);
    if (vivid != 1.0) glass = max(mix(float3(dot(glass, float3(0.2126, 0.7152, 0.0722))), glass, vivid), 0.0);
  } else {

    glass = mix(u.uSurface.xyz, u.uColor.xyz, 1.0 - edge * u.uEdgeClear.x);
  }

  if (pre) {
    outColor = float4(0.0);
    return outColor;
  }

  float top = ((1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * u.uTopRefl.x * 0.6 + u.uTopBase.x) * lit;
  float3 topDim = dim(1.0 - float3(1.0, 1.0, 0.72) * top);
  glass *= topDim;
  float3 seenThrough = glass;

  glass = mix(glass, mix(u.uColor.xyz, u.uBlobLook.rgb, own), frostCover * step(0.5, u.uTextured.x));

  float mirrorShare = 1.0;
  if (u.uNearCount.x > 0.0) {
    float3 sumLook = glass;
    float sumW = 1.0;
    float sumMirrors = 1.0;
    for (int i = 0; i < 4; i++) {
      if (float(i) >= u.uNearCount.x) break;
      bool clearNear = u.uNearLook[i].y > 0.5;
      float t = clearNear == (u.uTextured.x > 0.5) ? nearT[i] : (clearNear ? 0.0 : min(1.0, 2.0 * nearT[i]));
      float w = t / max(1.0 - t, 1e-4);
      float3 look = clearNear ? mix(seenThrough, u.uNearTint[i].rgb, u.uNearTint[i].a) : mix(u.uSurface.xyz, u.uNearTint[i].rgb, 1.0 - edge * u.uEdgeClear.x) * topDim;
      sumLook += w * look;
      sumW += w;
      sumMirrors += w * u.uNearMirror[i].w;
    }
    glass = sumLook / sumW;

    mirrorShare = sumMirrors / sumW;
    for (int i = 0; i < 4; i++) {
      if (float(i) >= u.uNearCount.x) break;
      mirrorShare *= 1.0 - 4.0 * nearT[i] * (1.0 - nearT[i]);
    }
  }

  float up = clamp(-dir.y, 0.0, 1.0);
  float right = clamp(dir.x, 0.0, 1.0);
  float left = clamp(-dir.x, 0.0, 1.0);
  float down = clamp(dir.y, 0.0, 1.0);
  float inner = u.uInner.x * lit;
  float innerBand = smoothstep(bevel * -0.19, bevel * -0.024, dist);
  glass *= dim(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2);
  float deepBand = smoothstep(bevel * -0.73, bevel * -0.13, dist);
  glass *= dim(1.0 - deepBand * left * inner * 2.0);
  float hx = (dist + bevel * 0.45) / (bevel * 0.26);
  float ring = exp(-hx * hx);
  glass *= dim(1.0 - ring * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5);

  float fresnel = pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0);
  float rimW = max(u.uDevicePx.x * 1.1, scale) * u.uRimWidth.x;
  float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
  float fall = exp(-(ly / (30.0 * scale)) * (ly / (30.0 * scale)));
  float studio = right * right * fall * 0.9 + down * down * 0.2 + left * left * 0.55;
  float lightCos = dot(dir, lightDir);
  float facing = clamp(lightCos, 0.0, 1.0);
  float away = clamp(-lightCos, 0.0, 1.0);
  float aimed = facing * facing * 0.9 + away * away * 0.55;
  float lean = u.uLightMix.x * 0.4;
  float rimDir = mix(studio, aimed, lean);
  float front = mix(right, facing, lean);
  float back = mix(left, away, lean);

  float into = clamp(-dist / mirrorShape.x, 0.0, 1.0);
  float look = mirrorShape.y * (1.0 - into);
  float2 rimAt = u.uCenter.xy + local - dir * dist;
  float2 across = float2(-dir.y, dir.x) * mirrorShape.z * 0.7;
  bool mirrors = u.uMirror.x + u.uMirror.y > 0.0 && into < 1.0;
  float inside = min(u.uHalf.xy.x, u.uHalf.xy.y);
  float3 seen = float3(0.0);
  float3 under = mirrors ? float3(0.0) : u.uSurface.xyz;
  for (int i = 0; i < 3; i++) {
    float ahead = look * (0.4 + 0.3 * float(i));
    float2 at = rimAt + dir * ahead;
    seen += (around(at, mirrorShape.z) * 0.4 + around(at + across, mirrorShape.z) * 0.3 + around(at - across, mirrorShape.z) * 0.3) * u.uSeen[i];
    if (mirrors) {
      float2 below = rimAt - dir * min(ahead, inside);
      under += (around(below, mirrorShape.z) * 0.4 + around(below + across, mirrorShape.z) * 0.3 + around(below - across, mirrorShape.z) * 0.3) * u.uSeen[i];
    }
  }
  float3 lies = abs(under - u.uSurface.xyz);
  under = mix(u.uSurface.xyz, under, smoothstep(u.uUnder.xy.x, u.uUnder.xy.y, max(max(lies.r, lies.g), lies.b)));

  float seenMax = max(max(seen.r, seen.g), seen.b);
  float3 bounce = mix(float3(1.0), seen / max(seenMax, 1e-3), smoothstep(0.08, 0.5, seenMax) * u.uBounce.xy.y);
  float3 rimCol = mix(float3(1.0), bounce, down * 0.6);
  rimCol = mix(rimCol, bounce * u.uBounce.xy.x, back * 0.85);
  glass += rimCol * (rimLine * rimDir * u.uRim.x + fresnel * front * u.uFresnel.x * step(0.001, u.uRim.x)) * lit;

  float3 differs = (seen - under) * u.uSeen.w;
  float much = max(max(abs(differs.r), abs(differs.g)), abs(differs.b));
  float3 hue = differs / max(much, 1e-4);
  much = min(much, 1.0);

  float band = pow(1.0 - into, u.uFall.x) * u.uMirror.y * smoothstep(0.0, rimW * 1.8, -dist);
  float mirror = min(lit * max(rimLine * u.uMirror.x, band), 1.0) * much * mirrorShare;

  glass *= 1.0 - max(-hue, 0.0) * mirror * u.uMirror.w;
  glass += max(clamp(under + hue, 0.0, 1.0) - glass, 0.0) * mirror;

  float glassL = max(dot(glass, float3(0.2126, 0.7152, 0.0722)), 1e-4);
  float glowHere = glowAt * mix(u.uGlowBlob.x, 1.0, lit);
  if (u.uNearCount.x > 0.0) glowHere = glowHere * ownLight + glowNear;
  glass *= pow(glassL, 1.0 / (1.0 + glowHere)) / glassL;

  float white = u.uLight.w > 0.0 ? u.uLight.w * max(1.0 - length(local - u.uLight.xy) / max(u.uLight.z, 1e-3), 0.0) : 0.0;
  if (u.uNearCount.x > 0.0) white = white * ownLight + lightNear;
  if (white > 0.0) glass = mix(glass, float3(1.0), min(white, 1.0));

  glass += float3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * u.uCaustic.x * lit;

  glass = mix(glass, lineColor, smoothstep(-lineWidth - aa, -lineWidth + aa, dist) * lineAlpha);

  if (u.uOutlineWidth.x > 0.0) glass = mix(glass, u.uOutline.rgb, smoothstep(-u.uOutlineWidth.x - aa, -u.uOutlineWidth.x + aa, dist) * u.uOutline.a);

  if (u.uBezelShine.x > 0.0) {
    float toLight = abs(dir.x + dir.y);
    float along = max(-dist, 0.0) / (1.22 * u.uCssPx.x * sqrt(max(1.0, toLight)));
    if (along < 1.0) glass = mix(glass, float3(1.0), u.uBezelShine.x * pow(min(1.0, toLight), 1.5) * (1.0 - pow(along, 1.5)));
  }

  glass = mix(glass, float3(u.uBlobLine.w), smoothstep(-u.uBlobLine.x - aa, -u.uBlobLine.x + aa, dist) * u.uBlobLine.y * own);
  float4 col = mix(outsideCol, float4(clamp(glass, 0.0, 1.0), 1.0), mask * cover);

  float4 fg = readLevel(uFront, gl_FragCoord.xy / u.uSize.xy) * mask * cover * u.uFrost.x * step(0.5, u.uTextured.x);
  outColor = fg + col * (1.0 - fg.a);
  // A SwiftUI popup already owns a live trigger and its label. Preserve the
  // trigger under this overlay, including when AppKit flattens the hierarchy.
  if (u.uBlobShape.z > 0.5) {
    float cut = bodyRect(local - float2(u.uBodyX.x, 0.0), u.uCorners);
    outColor *= smoothstep(-aa, aa, cut);
  }
  return outColor;
}
};

fragment float4 glassSurface(float4 coord [[position]], constant SurfaceUniforms &u [[buffer(0)]],
    texture2d<float> uBack [[texture(0)]],
    texture2d<float> uFront [[texture(1)]],
    texture2d<float> uAround [[texture(2)]], texture2d<float> uFrostPic [[texture(3)]]) {
    SurfaceShader shader {u, uBack, uFront, uAround, uFrostPic};
    return shader.shade(coord.xy);
}
