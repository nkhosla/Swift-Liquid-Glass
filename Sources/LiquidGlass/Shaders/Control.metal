// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
struct ControlUniforms {
    float4 uSize;
    float4 uUnit;
    float4 uCenter;
    float4 uStretch;
    float4 uHalf;
    float4 uRadius;
    float4 uBevel;
    float4 uRefract;
    float4 uShift;
    float4 uMag;
    float4 uDisp;
    float4 uBlurC;
    float4 uBlurE;
    float4 uBlurShift;
    float4 uSurface;
    float4 uTopRefl;
    float4 uFrostCenter;
    float4 uFrostEdge;
    float4 uFrost;
    float4 uInner;
    float4 uLightDir;
    float4 uLightMix;
    float4 uDevicePx;
    float4 uRim;
    float4 uCaustic;
    float4 uLight;
    float4 uLensOn;
    float4 uFgHide;
    float4 uShSoft;
    float4 uShOff;
    float4 uShOp;
};

struct ControlShader {
    constant ControlUniforms &u;
    texture2d<float> uBack;
    texture2d<float> uFront;
float4 shade(float2 position) {
  float4 outColor;
  float2 gl_FragCoord = float2(position.x, u.uSize.xy.y - position.y);
  float2 vUv = gl_FragCoord.xy / u.uSize.xy;


  float2 px;
  float2 p;
  float2 st;
  float2 stBack;
  float4 baseTexel;
  float4 base;
  float2 local;
  float2 q;
  float dist;
  float2 qH;
  float h;
  float2 qHx;
  float2 qHy;
  float3 normal;
  float depth;
  float edge;
  float2 qDx;
  float2 qDy;
  float2 sdfSlope;
  float2 sdfDir;
  float2 refr;
  float2 origin;
  float2 magnified;
  float2 atG;
  float2 uvG;
  float disp;
  float2 atR;
  float2 uvR;
  float2 stR;
  float lod;
  float4 texelR;
  float2 uvGreen;
  float2 stG;
  float4 texelG;
  float2 atB;
  float2 uvB;
  float2 stB;
  float4 texelB;
  float3 glass;
  float nx;
  float up;
  float left;
  float right;
  float down;
  float lightCos;
  float facing;
  float3 rimCol;
  float away;
  float lean;
  float rimW;
  float aa;
  float mask;
  float2 stFg;
  float2 stFront;
  float4 fgTexel;
  float4 fg;
  float2 qNear;
  float2 qFar;
  float keep;
  float4 col;


  px = ( float2( vUv.x, ( 1.0 - vUv.y ) ) * u.uSize.xy );
  p = ( px / float2( u.uUnit.x ) );
  st = float2( vUv.x, vUv.y );
  stBack = st;
  baseTexel = readLevel( uBack, stBack );
  base = baseTexel;

  local = ( ( p - u.uCenter.xy ) / u.uStretch.xy );
  q = ( ( abs( local ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  dist = ( ( length( max( q, 0.0 ) ) + min( max( q.x, q.y ), 0.0 ) ) - u.uRadius.x );

  qH = ( ( abs( local ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  h = sqrt( ( 1.0 - pow( ( 1.0 - pow( clamp( ( ( - ( ( length( max( qH, 0.0 ) ) + min( max( qH.x, qH.y ), 0.0 ) ) - u.uRadius.x ) ) / u.uBevel.x ), 0.0, 1.0 ), 0.7142857142857143 ) ), 2.0 ) ) );
  qHx = ( ( abs( ( local + float2( 1.25, 0.0 ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  qHy = ( ( abs( ( local + float2( 0.0, 1.25 ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  normal = normalize( float3( ( - ( ( float2( ( sqrt( ( 1.0 - pow( ( 1.0 - pow( clamp( ( ( - ( ( length( max( qHx, 0.0 ) ) + min( max( qHx.x, qHx.y ), 0.0 ) ) - u.uRadius.x ) ) / u.uBevel.x ), 0.0, 1.0 ), 0.7142857142857143 ) ), 2.0 ) ) ) - h ), ( sqrt( ( 1.0 - pow( ( 1.0 - pow( clamp( ( ( - ( ( length( max( qHy, 0.0 ) ) + min( max( qHy.x, qHy.y ), 0.0 ) ) - u.uRadius.x ) ) / u.uBevel.x ), 0.0, 1.0 ), 0.7142857142857143 ) ), 2.0 ) ) ) - h ) ) / float2( 1.25 ) ) * float2( 42.0 ) ) ), 1.0 ) );
  depth = clamp( ( 1.0 - h ), 0.0, 1.0 );
  edge = smoothstep( ( u.uBevel.x * 0.35 ), 0.0, ( - dist ) );
  qDx = ( ( abs( ( local + float2( 1.25, 0.0 ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  qDy = ( ( abs( ( local + float2( 0.0, 1.25 ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );

  sdfSlope = float2( ( ( ( length( max( qDx, 0.0 ) ) + min( max( qDx.x, qDx.y ), 0.0 ) ) - u.uRadius.x ) - dist ), ( ( ( length( max( qDy, 0.0 ) ) + min( max( qDy.x, qDy.y ), 0.0 ) ) - u.uRadius.x ) - dist ) );
  sdfDir = ( dot( sdfSlope, sdfSlope ) > 0.0 ) ? normalize( sdfSlope ) : float2( 0.0 );

  refr = ( - ( ( sdfDir * float2( u.uRefract.x ) ) * float2( pow( edge, 1.6 ) ) ) );
  origin = ( u.uCenter.xy + u.uShift.xy );
  magnified = ( local * float2( ( 1.0 / ( ( u.uMag.x * h ) + 1.0 ) ) ) );
  atG = ( ( ( origin + magnified ) + refr ) * float2( u.uUnit.x ) );
  uvG = clamp( float2( ( atG.x / u.uSize.xy.x ), ( 1.0 - ( atG.y / u.uSize.xy.y ) ) ), float2( 0.0005, 0.0005 ), float2( 0.9995, 0.9995 ) );
  disp = ( u.uDisp.x * 0.35 );
  atR = ( ( ( origin + magnified ) + ( refr * float2( ( disp + 1.0 ) ) ) ) * float2( u.uUnit.x ) );
  uvR = clamp( float2( ( atR.x / u.uSize.xy.x ), ( 1.0 - ( atR.y / u.uSize.xy.y ) ) ), float2( 0.0005, 0.0005 ), float2( 0.9995, 0.9995 ) );
  stR = uvR;
  lod = max( ( mix( u.uBlurC.x, u.uBlurE.x, pow( edge, 1.3 ) ) + u.uBlurShift.x ), 0.0 );
  texelR = readLevel( uBack, stR, lod );
  uvGreen = uvG;
  stG = uvGreen;
  texelG = readLevel( uBack, stG, lod );
  atB = ( ( ( origin + magnified ) + ( refr * float2( ( 1.0 - disp ) ) ) ) * float2( u.uUnit.x ) );
  uvB = clamp( float2( ( atB.x / u.uSize.xy.x ), ( 1.0 - ( atB.y / u.uSize.xy.y ) ) ), float2( 0.0005, 0.0005 ), float2( 0.9995, 0.9995 ) );
  stB = uvB;
  texelB = readLevel( uBack, stB, lod );
  glass = float3( ( texelR.xyz + ( float3( ( 1.0 - texelR.w ) ) * u.uSurface.xyz ) ).x, ( texelG.xyz + ( float3( ( 1.0 - texelG.w ) ) * u.uSurface.xyz ) ).y, ( texelB.xyz + ( float3( ( 1.0 - texelB.w ) ) * u.uSurface.xyz ) ).z );

  nx = ( local.x / u.uHalf.xy.x );
  glass = ( glass * pow( clamp( ( float3( 1.0 ) - ( float3( 1.0, 1.0, 0.72 ) * float3( ( ( ( ( smoothstep( 0.75, -0.05, ( local.y / u.uHalf.xy.y ) ) * ( ( nx * -0.12 ) + 1.0 ) ) * u.uTopRefl.x ) * 0.6 ) + 0.02 ) ) ) ), float3( 0.0 ), float3( 1.0 ) ), float3( 0.45454545454545453 ) ) );

  glass = mix( glass, mix( u.uFrostCenter.xyz, u.uFrostEdge.xyz, pow( depth, 1.6 ) ), u.uFrost.x );

  up = clamp( ( - sdfDir.y ), 0.0, 1.0 );
  left = clamp( ( - sdfDir.x ), 0.0, 1.0 );
  right = clamp( sdfDir.x, 0.0, 1.0 );
  down = clamp( sdfDir.y, 0.0, 1.0 );
  glass = ( glass * float3( pow( clamp( ( 1.0 - ( ( ( smoothstep( ( u.uBevel.x * -0.19 ), ( u.uBevel.x * -0.024 ), dist ) * ( ( ( up + ( left * 0.6 ) ) + ( right * 0.3 ) ) + ( down * 0.15 ) ) ) * u.uInner.x ) * 2.2 ) ), 0.0, 1.0 ), 0.45454545454545453 ) ) );
  glass = ( glass * float3( pow( clamp( ( 1.0 - ( ( ( smoothstep( ( u.uBevel.x * -0.73 ), ( u.uBevel.x * -0.13 ), dist ) * left ) * u.uInner.x ) * 2.0 ) ), 0.0, 1.0 ), 0.45454545454545453 ) ) );
  glass = ( glass * float3( pow( clamp( ( 1.0 - ( ( ( exp( ( - pow( abs( ( ( dist + ( u.uBevel.x * 0.45 ) ) / ( u.uBevel.x * 0.26 ) ) ), 2.0 ) ) ) * ( ( ( ( right * 0.9 ) + ( up * 0.5 ) ) + ( left * 0.4 ) ) + ( down * 0.3 ) ) ) * u.uInner.x ) * 1.5 ) ), 0.0, 1.0 ), 0.45454545454545453 ) ) );

  lightCos = dot( sdfDir, u.uLightDir.xy );
  facing = clamp( lightCos, 0.0, 1.0 );
  rimCol = mix( float3( 1.0, 1.0, 1.0 ), mix( float3( 0.82, 0.9, 1.08 ), float3( 1.2, 0.95, 0.78 ), smoothstep( 0.1, -0.5, nx ) ), ( down * 0.6 ) );
  away = clamp( ( - lightCos ), 0.0, 1.0 );
  lean = ( u.uLightMix.x * 0.4 );
  rimCol = mix( rimCol, float3( 0.12, 0.6, 1.2 ), ( mix( left, away, lean ) * 0.85 ) );
  rimW = max( ( u.uDevicePx.x * 1.1 ), 1.0 );
  glass = ( glass + ( rimCol * float3( ( ( ( smoothstep( ( rimW * 1.6 ), 0.0, abs( ( dist + ( rimW * 1.8 ) ) ) ) * mix( ( ( ( ( pow( right, 2.0 ) * exp( ( - pow( abs( ( local.y / 30.0 ) ), 2.0 ) ) ) ) * 0.9 ) + ( pow( down, 2.0 ) * 0.2 ) ) + ( pow( left, 2.0 ) * 0.55 ) ), ( ( pow( facing, 2.0 ) * 0.9 ) + ( pow( away, 2.0 ) * 0.55 ) ), lean ) ) * u.uRim.x ) + ( ( pow( clamp( ( 1.0 - normal.z ), 0.0, 1.0 ), 6.0 ) * mix( right, facing, lean ) ) * 0.02 ) ) ) ) );

  glass = ( glass + ( float3( 1.0, 0.92, 0.86 ) * float3( ( ( smoothstep( 0.72, 0.98, depth ) * down ) * u.uCaustic.x ) ) ) );

  glass = mix( glass, float3( 1.0, 1.0, 1.0 ), ( u.uLight.w * max( ( 1.0 - ( length( ( ( p - u.uCenter.xy ) - u.uLight.xy ) ) / max( u.uLight.z, 0.001 ) ) ), 0.0 ) ) );

  aa = max( fwidth( dist ), 0.0001 );
  mask = ( smoothstep( aa, ( - aa ), dist ) * u.uLensOn.x );

  stFg = float2( vUv.x, vUv.y );
  stFront = stFg;
  fgTexel = readLevel( uFront, stFront );
  fg = ( fgTexel * float4( ( 1.0 - ( ( mask * ( 1.0 - u.uFrost.x ) ) * u.uFgHide.x ) ) ) );

  qNear = ( ( abs( ( local - float2( 0.0, u.uShOff.x ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  qFar = ( ( abs( ( local - float2( 0.0, ( u.uShOff.x * 1.6 ) ) ) ) - u.uHalf.xy ) + float2( u.uRadius.x ) );
  keep = pow( clamp( ( 1.0 - ( ( clamp( ( ( ( ( ( 1.0 - smoothstep( -6.0, u.uShSoft.x, ( ( length( max( qNear, 0.0 ) ) + min( max( qNear.x, qNear.y ), 0.0 ) ) - u.uRadius.x ) ) ) * u.uShOp.x ) + ( ( 1.0 - smoothstep( -10.0, ( u.uShSoft.x * 1.5 ), ( ( length( max( qFar, 0.0 ) ) + min( max( qFar.x, qFar.y ), 0.0 ) ) - u.uRadius.x ) ) ) * u.uShOp.x ) ) * ( ( smoothstep( -0.1, 0.9, ( local.y / u.uHalf.xy.y ) ) * 0.92 ) + 0.08 ) ) * smoothstep( -4.0, 14.0, dist ) ), 0.0, 0.85 ) * smoothstep( 0.0, 14.0, min( min( px.x, px.y ), min( ( u.uSize.xy.x - px.x ), ( u.uSize.xy.y - px.y ) ) ) ) ) * u.uLensOn.x ) ), 0.0, 1.0 ), 0.45454545454545453 );

  col = ( fg + ( mix( float4( ( base.xyz * float3( keep ) ), ( base.w + ( ( 1.0 - base.w ) * ( 1.0 - keep ) ) ) ), float4( clamp( glass, float3( 0.0 ), float3( 1.0 ) ), 1.0 ), mask ) * float4( ( 1.0 - fg.w ) ) ) );
  outColor = max( float4( col.xyz, col.w ), 0.0 );
  return outColor;
}
};

fragment float4 glassControl(float4 coord [[position]], constant ControlUniforms &u [[buffer(0)]],
    texture2d<float> uBack [[texture(0)]],
    texture2d<float> uFront [[texture(1)]]) {
    ControlShader shader {u, uBack, uFront};
    return shader.shade(coord.xy);
}
