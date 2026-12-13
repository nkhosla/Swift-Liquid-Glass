// Metal port of liquid-glass by Bilal Abdullah Gürşen (MIT). See LICENSE.
import Foundation
struct BandUniforms {
    var uRes = V4.zero
    var uTime = V4.zero
    var uProgress = V4.zero
    var uAlpha = V4.zero
    var uTight = V4.zero
    var uTravel = V4.zero
    var uFrom = V4.zero
    var uOrigin = V4.zero
    var uEdge = V4.zero
    var uWake = V4.zero
    var uLine = V4.zero
    var uDots = V4.zero
    var uDpr = V4.zero
    var uLinger = V4.zero
    var uUnder = V4.zero
    var uUnderR = V4.zero
    var uUnderA = V4.zero
    var uDusk = V4.zero
    var uTones = V4.zero
    var uStops = V4.zero
    var uC0 = V4.zero
    var uC1 = V4.zero
    var uC2 = V4.zero
    var uC3 = V4.zero
    var uHue = V4.zero
    var uBrightness = V4.zero
    var uSwell = V4.zero
    var uCurve = V4.zero
    var uCenter = V4.zero
    var uPalA = V4.zero
    var uPalB = V4.zero
    var uPalC = V4.zero
    var uPalD = V4.zero
}

struct GatherUniforms {
    var uRes = V4.zero
    var uDpr = V4.zero
    var uO = V4.zero
    var uSpan = V4.zero
    var uReach = V4.zero
    var uScale = V4.zero
    var uGather = V4.zero
    var uHaze = V4.zero
    var uFront = V4.zero
    var uWidth = V4.zero
    var uRing = V4.zero
    var uLean = V4.zero
    var uWave = V4.zero
    var uSplit = V4.zero
    var uKeep = V4.zero
    var uKeepR = V4.zero
    var uKeepSoft = V4.zero
}

struct WaveUniforms {
    var uSize = V4.zero
    var uPx = V4.zero
    var uF = (
        V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero,
        V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero
    )
    var uContent = V4.zero
    var uRevealed = V4.zero
    var uLens = V4.zero
    var uLive = V4.zero
    var uSame = V4.zero
    var uRound = V4.zero
    var uFloor = V4.zero
    var uRelease = V4.zero
    var uAmplitude = V4.zero
    var uLensWidth = V4.zero
    var uAberration = V4.zero
    var uBlur = V4.zero
    var uBlurAhead = V4.zero
    var uBlurBehind = V4.zero
    var uNear = V4.zero
    var uPal = (V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero)
    var uPalCount = V4.zero
    var uAhead = V4.zero
    var uBehind = V4.zero
    var uLead = V4.zero
    var uTail = V4.zero
    var uStrength = V4.zero
    var uRimWidth = V4.zero
    var uRimSoftness = V4.zero
    var uCorner = V4.zero
    var uUneven = V4.zero
    var uPulse = V4.zero
    var uHairW = V4.zero
    var uHairO = V4.zero
    var uHairWhite = V4.zero
    var uLumps = (V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero, V4.zero)
    var uFlip = V4.zero
}
