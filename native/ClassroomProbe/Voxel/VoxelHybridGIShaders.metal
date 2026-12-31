#include <metal_stdlib>
using namespace metal;

// =============================================================================
// Real-Time Hybrid Voxel GI + Shadow-Occluded Volumetric God Rays + À-Trous
// Denoiser + ACES Filmic Linear->sRGB Composite for Apple Silicon & iPadOS 17.5+
// =============================================================================

struct VoxelGIUniforms {
    float4x4 viewProj;
    float4x4 invViewProj;
    float4x4 lightViewProj;
    float4 cameraPos;        // xyz = eye, w = fogDensity
    float4 sunDirTime;       // xyz = unit sun direction (toward sun), w = elapsed time
    float4 sunColorStrength; // rgb = linear sun color, w = godRayStrength
    float4 skyTop;           // rgb = linear zenith sky, w = fogStart
    float4 skyHorizon;       // rgb = linear horizon/fog color, w = moodCode
    float4 giParams;         // x = giBounceStrength, y = aoStrength, z = exposure, w = frameIndex
    float4 texSize;          // xy = full (W, H), zw = half (hW, hH)
};

static inline float vgiHash21(float2 p) {
    return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715))));
}

static inline float3 vgiAcesFilm(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

static inline float3 vgiLinearToSrgb(float3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c * 12.92, 1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), c));
}

static inline float3 vgiReconstructWorldPos(float2 uv, float depth, float4x4 invViewProj) {
    // Metal texture row 0 is TOP (ndc.y = +1)
    float2 ndcXY = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    float4 worldH = invViewProj * float4(ndcXY, depth, 1.0);
    return worldH.xyz / max(worldH.w, 1e-6);
}

static inline float vgiHenyeyGreenstein(float cosTheta, float g) {
    float g2 = g * g;
    return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(0.01, 1.0 + g2 - 2.0 * g * cosTheta), 1.5));
}

// MARK: - 1. Half-Res Multi-Bounce SSGI + Hemisphere Sky AO + Shadow-Occluded Volumetric God Rays

kernel void voxel_hybrid_gi_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VoxelGIUniforms &u [[buffer(0)]],
    texture2d<float, access::sample> gColorHDR [[texture(0)]],
    texture2d<float, access::sample> gNormalMat [[texture(1)]],
    depth2d<float, access::sample> gDepth [[texture(2)]],
    depth2d<float, access::sample> shadowMap [[texture(3)]],
    texture2d<float, access::write> outGI [[texture(4)]],
    texture2d<float, access::write> outShafts [[texture(5)]]
) {
    uint hW = outGI.get_width();
    uint hH = outGI.get_height();
    if (gid.x >= hW || gid.y >= hH) return;

    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler ptClamp(coord::normalized, address::clamp_to_edge, filter::nearest);
    constexpr sampler shComp(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);

    float2 uv = (float2(gid) + 0.5) / float2(hW, hH);
    float centerDepth = gDepth.sample(ptClamp, uv);
    bool isSky = centerDepth >= 0.9994;

    float3 worldPos = vgiReconstructWorldPos(uv, min(centerDepth, 0.9992), u.invViewProj);
    float3 camPos = u.cameraPos.xyz;
    float3 viewVec = worldPos - camPos;
    float viewDist = max(0.001, length(viewVec));
    float3 viewDir = viewVec / viewDist;
    float3 sunDir = normalize(u.sunDirTime.xyz);

    // Shadow-occluded 3D volumetric god rays (4 jittered steps capped at 95 world units)
    float3 shafts = float3(0.0);
    if (u.sunColorStrength.w > 0.00001) {
        float rayMax = isSky ? 95.0 : min(viewDist, 95.0);
        const int STEPS = 4;
        float stepLen = rayMax / float(STEPS);
        float jitter = vgiHash21(float2(gid) + float2(u.giParams.w * 0.13, u.giParams.w * 0.27));
        float phase = vgiHenyeyGreenstein(dot(viewDir, sunDir), 0.62);
        float visSum = 0.0;
        for (int i = 0; i < STEPS; i++) {
            float d = (float(i) + jitter) * stepLen;
            float3 sp = camPos + viewDir * d;
            float4 clip = u.lightViewProj * float4(sp, 1.0);
            float3 lp = clip.xyz / max(clip.w, 1e-5);
            float2 suv = float2(lp.x * 0.5 + 0.5, 0.5 - lp.y * 0.5);
            float vis = 1.0;
            if (all(suv >= 0.002) && all(suv <= 0.998) && lp.z >= 0.0 && lp.z <= 1.0) {
                vis = shadowMap.sample_compare(shComp, suv, lp.z - 0.0008);
            }
            // Gently weight rays near foreground/midground diorama so distant horizon doesn't wash out
            float att = exp(-d * 0.011);
            visSum += vis * att;
        }
        float avgVis = visSum / float(STEPS);
        // Blend soft warm beam + slight Mie forward scatter lift
        float sunBeam = avgVis * (0.35 + phase * 1.65) * u.sunColorStrength.w * rayMax;
        shafts = u.sunColorStrength.rgb * min(sunBeam, 0.65);
    }

    if (isSky) {
        outGI.write(float4(0.0, 0.0, 0.0, 1.0), gid);
        outShafts.write(float4(shafts, centerDepth), gid);
        return;
    }

    float4 nm = gNormalMat.sample(ptClamp, uv);
    float3 N = normalize(nm.xyz * 2.0 - 1.0);
    float invAspect = float(u.texSize.y) / max(1.0, float(u.texSize.x));

    // 4-direction × 2-step Multi-Radius Screen-Space GI + Hemisphere Sky AO (8 taps vs 12)
    float baseAngle = vgiHash21(float2(gid) * 1.13 + float2(7.1, 19.3)) * 6.2831853;
    float radiusScale = clamp(1.35 / max(18.0, viewDist) * 44.0, 0.65, 2.15);
    float maxUVRadius = 0.068 * radiusScale;

    float occSum = 0.0;
    float3 giSum = float3(0.0);
    float totalW = 0.0;

    for (int d = 0; d < 4; d++) {
        float ang = baseAngle + float(d) * 1.57079633;
        float2 dir2 = float2(cos(ang) * invAspect, sin(ang));
        for (int s = 1; s <= 2; s++) {
            float t = float(s) * 0.50;
            float r = maxUVRadius * (t * t * 0.72 + t * 0.28);
            float2 suv = uv + dir2 * r;
            if (any(suv < 0.002) || any(suv > 0.998)) continue;

            float sd = gDepth.sample(ptClamp, suv);
            if (sd >= 0.9994) continue;
            float3 sPos = vgiReconstructWorldPos(suv, sd, u.invViewProj);
            float3 delta = sPos - worldPos;
            float dist = length(delta);
            if (dist < 0.04 || dist > 16.0) continue;

            float3 sDir = delta / dist;
            float nds = dot(N, sDir);
            float rangeW = exp(-dist * dist * 0.048);
            float stepW = 1.0 - t * 0.35;
            totalW += stepW;

            // Crevice & canopy occlusion when nearby geometry rises above local tangent plane
            if (nds > 0.08) {
                float occ = clamp((nds - 0.08) * 1.25, 0.0, 1.0) * rangeW;
                occSum += occ * stepW;

                // Indirect colorful bounce radiance from lit sandstone, crimson roofs, blossoms & HDR lanterns!
                float3 sHDR = min(gColorHDR.sample(linClamp, suv).rgb, float3(4.5));
                float3 sN = normalize(gNormalMat.sample(ptClamp, suv).xyz * 2.0 - 1.0);
                float facing = clamp(dot(sN, -sDir) * 0.65 + 0.35, 0.0, 1.0);
                giSum += sHDR * (occ * facing * stepW * 1.85);
            }
        }
    }

    float norm = max(1.0, totalW);
    float rawAO = clamp(1.0 - (occSum / norm) * (1.85 * u.giParams.y), 0.28, 1.0);
    float3 giBounce = (giSum / norm) * u.giParams.x;

    // Gentle sunlit meadow sky-hemisphere boost keeps crevices luminous with cool/warm contrast
    float skyFill = smoothstep(-0.3, 0.9, N.z) * 0.04;
    giBounce += u.skyTop.rgb * skyFill;

    outGI.write(float4(giBounce, rawAO), gid);
    outShafts.write(float4(shafts, centerDepth), gid);
}

// MARK: - 2. 1/3-Res 2-Pass 3×3 Cross-Bilateral À-Trous Denoiser (Steps 1, 2; depth reused from shafts.a!)

kernel void voxel_gi_atrous_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant int &stepSize [[buffer(0)]],
    texture2d<float, access::read> giIn [[texture(0)]],
    texture2d<float, access::read> shaftsIn [[texture(1)]],
    texture2d<float, access::sample> gNormalMat [[texture(2)]],
    depth2d<float, access::sample> gDepth [[texture(3)]],
    texture2d<float, access::write> giOut [[texture(4)]],
    texture2d<float, access::write> shaftsOut [[texture(5)]]
) {
    uint W = giOut.get_width();
    uint H = giOut.get_height();
    if (gid.x >= W || gid.y >= H) return;

    constexpr sampler ptClamp(coord::normalized, address::clamp_to_edge, filter::nearest);
    float4 gi0 = giIn.read(gid);
    float4 sh0 = shaftsIn.read(gid);
    float d0 = sh0.a;

    if (d0 >= 0.9994) {
        giOut.write(gi0, gid);
        shaftsOut.write(sh0, gid);
        return;
    }

    float2 invRes = 1.0 / float2(W, H);
    float2 uv0 = (float2(gid) + 0.5) * invRes;
    float3 n0 = normalize(gNormalMat.sample(ptClamp, uv0).xyz * 2.0 - 1.0);

    // 5-tap cross edge-stopping À-Trous kernel (center 0.50 + 4 cardinal neighbors 0.125 each)
    const int2 offsets[5] = { int2(0, 0), int2(-1, 0), int2(1, 0), int2(0, -1), int2(0, 1) };
    const float kWeights[5] = { 0.50, 0.125, 0.125, 0.125, 0.125 };

    float4 giSum = float4(0.0);
    float3 shSum = float3(0.0);
    float wSum = 0.0;
    float wShSum = 0.0;

    for (int i = 0; i < 5; i++) {
        int sx = clamp(int(gid.x) + offsets[i].x * stepSize, 0, int(W) - 1);
        int sy = clamp(int(gid.y) + offsets[i].y * stepSize, 0, int(H) - 1);
        uint2 sc = uint2(sx, sy);
        float4 sh1 = shaftsIn.read(sc);
        float d1 = sh1.a;
        float kw = kWeights[i];

        float wz = (i == 0) ? 1.0 : exp(-abs(d0 - d1) / max(0.002, d0 * 0.02));
        float wSh = kw * wz;
        shSum += sh1.rgb * wSh;
        wShSum += wSh;

        if (d1 >= 0.9994) continue;
        float wn = 1.0;
        if (i != 0) {
            float2 suv = (float2(sc) + 0.5) * invRes;
            float3 n1 = normalize(gNormalMat.sample(ptClamp, suv).xyz * 2.0 - 1.0);
            wn = pow(max(0.0, dot(n0, n1)), 12.0);
        }
        float w = kw * wz * wn;
        giSum += giIn.read(sc) * w;
        wSum += w;
    }

    giOut.write(wSum > 0.0001 ? giSum / wSum : gi0, gid);
    shaftsOut.write(float4(wShSum > 0.0001 ? shSum / wShSum : sh0.rgb, d0), gid);
}

// MARK: - 3. Apply Indirect Multi-Bounce GI & Crevice AO into Linear HDR Buffer (Before Translucent Pass)

kernel void voxel_apply_gi_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VoxelGIUniforms &u [[buffer(0)]],
    texture2d<float, access::read> gColorIn [[texture(0)]],
    texture2d<float, access::read> gAlbedo [[texture(1)]],
    texture2d<float, access::read> gNormalMat [[texture(2)]],
    texture2d<float, access::sample> giTex [[texture(3)]],
    depth2d<float, access::sample> gDepth [[texture(4)]],
    texture2d<float, access::write> gColorOut [[texture(5)]],
    texture2d<float, access::sample> shaftsTex [[texture(6)]]
) {
    uint W = gColorOut.get_width();
    uint H = gColorOut.get_height();
    if (gid.x >= W || gid.y >= H) return;

    constexpr sampler ptClamp(coord::normalized, address::clamp_to_edge, filter::nearest);
    float2 uv = (float2(gid) + 0.5) / float2(W, H);
    float4 baseHDR = gColorIn.read(gid);
    float d = gDepth.sample(ptClamp, uv);
    if (d >= 0.9994) {
        gColorOut.write(baseHDR, gid);
        return;
    }

    // Do not darken pure emissive light sources
    float matID = gNormalMat.read(gid).w * 8.0;
    if (matID > 2.5 && matID < 3.5) {
        gColorOut.write(baseHDR, gid);
        return;
    }

    // Fast 4-tap depth-aware bilateral upsample from 1/3-res GI (prevents bright foreground bleeding!)
    float2 invGI = 1.0 / max(u.texSize.zw, float2(1.0));
    float2 gCoord = uv * u.texSize.zw - 0.5;
    float2 gBase = floor(gCoord);
    float2 gFrac = gCoord - gBase;
    float4 giAcc = float4(0.0);
    float wAcc = 0.0;
    float depthSigma = max(0.0025, d * 0.025);
    for (int oy = 0; oy <= 1; oy++) {
        for (int ox = 0; ox <= 1; ox++) {
            float2 suv = (gBase + float2(ox, oy) + 0.5) * invGI;
            float bW = (ox == 0 ? (1.0 - gFrac.x) : gFrac.x) * (oy == 0 ? (1.0 - gFrac.y) : gFrac.y);
            float sD = shaftsTex.sample(ptClamp, suv).a;
            float zW = exp(-abs(d - sD) / depthSigma);
            float w = bW * zW;
            giAcc += giTex.sample(ptClamp, suv) * w;
            wAcc += w;
        }
    }
    float4 gi = wAcc > 0.0001 ? (giAcc / wAcc) : giTex.sample(ptClamp, uv);
    float3 albedo = gAlbedo.read(gid).rgb;

    // Soft velvety AO modulates ambient & crevice richness without crushing sunlit faces
    float ao = clamp(gi.a, 0.34, 1.0);
    float3 lit = baseHDR.rgb * mix(1.0, ao, 0.62) + albedo * gi.rgb;
    gColorOut.write(float4(lit, baseHDR.a), gid);
}

// MARK: - 4. Final Volumetric God Rays + Aerial Fog + ACES Filmic + Linear->sRGB Composite

kernel void voxel_hdr_aces_composite_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VoxelGIUniforms &u [[buffer(0)]],
    texture2d<float, access::read> hdrScene [[texture(0)]],
    texture2d<float, access::sample> shaftsTex [[texture(1)]],
    depth2d<float, access::sample> gDepth [[texture(2)]],
    texture2d<float, access::write> srgbOut [[texture(3)]]
) {
    uint W = srgbOut.get_width();
    uint H = srgbOut.get_height();
    if (gid.x >= W || gid.y >= H) return;

    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler ptClamp(coord::normalized, address::clamp_to_edge, filter::nearest);
    float2 uv = (float2(gid) + 0.5) / float2(W, H);
    float3 hdr = hdrScene.read(gid).rgb;
    float d = gDepth.sample(ptClamp, uv);
    float3 godRays = shaftsTex.sample(linClamp, uv).rgb;

    // Add shadow-occluded volumetric sunlight shafts
    hdr += godRays;

    // Distance-aware aerial perspective haze in Linear space
    if (d < 0.9994 && u.cameraPos.w > 0.00001) {
        float3 wp = vgiReconstructWorldPos(uv, d, u.invViewProj);
        float dist = length(u.cameraPos.xyz - wp);
        float fogStart = u.skyTop.w > 1.0 ? u.skyTop.w : 76.0;
        float fogT = 1.0 - exp(-pow(max(0.0, dist - fogStart) * u.cameraPos.w * 2.0, 2.0));
        hdr = mix(hdr, u.skyHorizon.rgb, clamp(fogT, 0.0, 0.44));
    }

    // Exposure + ACES Filmic Tone Mapping + Linear->sRGB encoding (into MeadowPostProcess gamma target!)
    float3 mapped = vgiAcesFilm(hdr * u.giParams.z);
    float3 srgb = vgiLinearToSrgb(mapped);
    srgbOut.write(float4(srgb, 1.0), gid);
}

// MARK: - 5. Built-In Fast Voxel Post-Process (Replaces 13-Pass MeadowPostProcess Chain)

struct VoxelPostUniforms {
    float4 view;        // xy = output (W, H), z = bloomThreshold, w = bloomKnee
    float4 tilt;        // x = focus, y = clearHalfBand, z = smallReached, w = largeReached
    float4 bloom;       // x = bloomStrength (small+large), y = applyPostProcess (>0.5), z = exposure, w = time
    float4 grade;       // x = sCurve, y = saturation, z = warmHighlights, w = coolShadows
    float4 vignette;    // x = strength, y = inner, z = outer, w = 0
    float4 haze;        // rgb = far haze color, a = amount at top edge
    float4 shafts;      // x = intensity, y = time, z = band period, w = drift speed
    float4 shaftColor;  // rgb = shaft color, w = 0
    float4 worldOrigin; // xy = camera origin (640, 360), z = scale, w = 0
};

struct VoxelPostRaster {
    float4 position [[position]];
    float2 uv;
};

kernel void voxel_post_downsample_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VoxelPostUniforms &pu [[buffer(0)]],
    texture2d<float, access::sample> hdrScene [[texture(0)]],
    texture2d<float, access::sample> shaftsTex [[texture(1)]],
    texture2d<float, access::write> outTilt [[texture(2)]],
    texture2d<float, access::write> outBloom [[texture(3)]]
) {
    uint W = outTilt.get_width();
    uint H = outTilt.get_height();
    if (gid.x >= W || gid.y >= H) return;

    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / float2(W, H);
    float2 o = 0.25 / float2(W, H);
    float3 hdr = (hdrScene.sample(linClamp, uv + float2(-o.x, -o.y)).rgb
                + hdrScene.sample(linClamp, uv + float2( o.x, -o.y)).rgb
                + hdrScene.sample(linClamp, uv + float2(-o.x,  o.y)).rgb
                + hdrScene.sample(linClamp, uv + float2( o.x,  o.y)).rgb) * 0.25;
    hdr += shaftsTex.sample(linClamp, uv).rgb;

    float3 srgb = vgiLinearToSrgb(vgiAcesFilm(hdr * pu.bloom.z));
    outTilt.write(float4(srgb, 1.0), gid);

    float l = dot(srgb, float3(0.2126, 0.7152, 0.0722));
    float w = smoothstep(pu.view.z, pu.view.z + pu.view.w, l);
    outBloom.write(float4(srgb * w, 1.0), gid);
}

kernel void voxel_post_blur_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant float2 &axis [[buffer(0)]],
    texture2d<float, access::sample> tiltIn [[texture(1)]],
    texture2d<float, access::sample> bloomIn [[texture(2)]],
    texture2d<float, access::write> tiltOut [[texture(3)]],
    texture2d<float, access::write> bloomOut [[texture(4)]]
) {
    uint W = tiltOut.get_width();
    uint H = tiltOut.get_height();
    if (gid.x >= W || gid.y >= H) return;

    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 invRes = 1.0 / float2(W, H);
    float2 uv = (float2(gid) + 0.5) * invRes;
    float2 stepUV = axis * invRes;

    // 5-tap Gaussian tilt-shift blur
    const float tW[3] = { 0.40, 0.24, 0.06 };
    float3 tAcc = tiltIn.sample(linClamp, uv).rgb * tW[0];
    tAcc += (tiltIn.sample(linClamp, uv + stepUV * 1.0).rgb + tiltIn.sample(linClamp, uv - stepUV * 1.0).rgb) * tW[1];
    tAcc += (tiltIn.sample(linClamp, uv + stepUV * 2.0).rgb + tiltIn.sample(linClamp, uv - stepUV * 2.0).rgb) * tW[2];
    tiltOut.write(float4(tAcc, 1.0), gid);

    // 9-tap wide linear-sampled Gaussian bloom blur (~±30 full-res px in 1 H+V pass)
    const float bOff[4] = { 1.5, 3.5, 5.5, 7.5 };
    const float bW[5] = { 0.20, 0.17, 0.12, 0.07, 0.04 };
    float3 bAcc = bloomIn.sample(linClamp, uv).rgb * bW[0];
    for (int i = 0; i < 4; i++) {
        float2 d = stepUV * bOff[i];
        bAcc += (bloomIn.sample(linClamp, uv + d).rgb + bloomIn.sample(linClamp, uv - d).rgb) * bW[i + 1];
    }
    bloomOut.write(float4(bAcc, 1.0), gid);
}

vertex VoxelPostRaster voxel_final_post_vertex(uint id [[vertex_id]]) {
    const float2 positions[3] = { float2(-1, 1), float2(-1, -3), float2(3, 1) };
    VoxelPostRaster out;
    float2 p = positions[id];
    out.position = float4(p, 0.0, 1.0);
    out.uv = float2((p.x + 1.0) * 0.5, (1.0 - p.y) * 0.5);
    return out;
}

fragment float4 voxel_final_post_fragment(
    VoxelPostRaster in [[stage_in]],
    constant VoxelGIUniforms &giU [[buffer(0)]],
    constant VoxelPostUniforms &pu [[buffer(1)]],
    texture2d<float, access::sample> hdrScene [[texture(0)]],
    texture2d<float, access::sample> shaftsTex [[texture(1)]],
    depth2d<float, access::sample> gDepth [[texture(2)]],
    texture2d<float, access::sample> tiltTex [[texture(3)]],
    texture2d<float, access::sample> bloomTex [[texture(4)]]
) {
    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler ptClamp(coord::normalized, address::clamp_to_edge, filter::nearest);

    float2 uv = in.uv;
    float3 hdrBase = hdrScene.sample(linClamp, uv).rgb;
    float3 shafts = shaftsTex.sample(linClamp, uv).rgb;
    float distY = abs(uv.y - pu.tilt.x);
    float tiltW = 0.0;
    if (pu.bloom.y > 0.5) {
        float tSmall = smoothstep(pu.tilt.y, pu.tilt.z, distY);
        float tLarge = smoothstep(pu.tilt.z, pu.tilt.w, distY);
        tiltW = clamp(tSmall * 0.48 + tLarge * 0.52, 0.0, 1.0);
        // Gentle clamped focus-band micro-sharpen so 0.75× upscaled crisp voxels keep micro-bevels sharp
        if (distY < pu.tilt.z && (1.0 - tiltW) > 0.05) {
            float2 hx = float2(0.5 / float(hdrScene.get_width()), 0.0);
            float2 hy = float2(0.0, 0.5 / float(hdrScene.get_height()));
            float3 avg4 = (hdrScene.sample(linClamp, uv + hx).rgb
                         + hdrScene.sample(linClamp, uv - hx).rgb
                         + hdrScene.sample(linClamp, uv + hy).rgb
                         + hdrScene.sample(linClamp, uv - hy).rgb) * 0.25;
            hdrBase = max(float3(0.0), hdrBase + clamp((hdrBase - avg4) * (0.20 * (1.0 - tiltW)), float3(-0.25), float3(0.25)));
        }
    }
    float3 hdr = hdrBase + shafts;
    float d = gDepth.sample(ptClamp, uv);

    if (d < 0.9994 && giU.cameraPos.w > 0.00001) {
        float3 wp = vgiReconstructWorldPos(uv, d, giU.invViewProj);
        float dist = length(giU.cameraPos.xyz - wp);
        float fogStart = giU.skyTop.w > 1.0 ? giU.skyTop.w : 76.0;
        float fogT = 1.0 - exp(-pow(max(0.0, dist - fogStart) * giU.cameraPos.w * 2.0, 2.0));
        hdr = mix(hdr, giU.skyHorizon.rgb, clamp(fogT, 0.0, 0.44));
    }

    float3 c = vgiLinearToSrgb(vgiAcesFilm(hdr * giU.giParams.z));

    if (pu.bloom.y > 0.5) {
        // Tilt-Shift DOF
        c = mix(c, tiltTex.sample(linClamp, uv).rgb, tiltW);

        // Screen-blend Bloom
        float3 glow = bloomTex.sample(linClamp, uv).rgb * pu.bloom.x;
        c = 1.0 - (1.0 - c) * (1.0 - saturate(glow));

        // Warm aerial haze toward top edge
        float far = 1.0 - smoothstep(0.0, 0.48, uv.y);
        c = mix(c, pu.haze.rgb, pu.haze.a * far * far);

        // Subtle diagonal drifting sunlit shafts
        if (pu.shafts.x > 0.0) {
            float invScale = 1.0 / max(pu.worldOrigin.z, 0.01);
            float2 w = (uv * pu.view.xy - pu.worldOrigin.xy) * invScale;
            float s = dot(w, normalize(float2(1.0, 0.62))) / max(pu.shafts.z, 1.0);
            float t = pu.shafts.y * pu.shafts.w;
            float band = pow(0.5 + 0.5 * sin(6.2831853 * s + t), 7.0);
            band += 0.55 * pow(0.5 + 0.5 * sin(6.2831853 * s * 0.43 - t * 0.6 + 1.7), 9.0);
            band *= 0.65 + 0.35 * sin(s * 1.9 + t * 0.37 + w.y * 0.004);
            float topWeight = mix(1.0, 0.45, uv.y);
            float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
            c += pu.shaftColor.rgb * (pu.shafts.x * band * topWeight * (0.45 + 0.55 * luma));
        }

        // Gentle S-curve, saturation, warm highlights, cool shadows
        float3 curve = c * c * (3.0 - 2.0 * c);
        c = mix(c, curve, pu.grade.x);
        float l = dot(c, float3(0.2126, 0.7152, 0.0722));
        c = mix(float3(l), c, pu.grade.y);
        float highlights = smoothstep(0.45, 1.0, l), shadows = 1.0 - smoothstep(0.0, 0.5, l);
        c += highlights * pu.grade.z * float3(1.0, 0.35, -0.8);
        c += shadows * pu.grade.w * float3(-0.6, -0.05, 1.0);

        // Aspect-corrected vignette
        float2 q = (uv - 0.5) * float2(pu.view.x / max(pu.view.y, 1.0), 1.0);
        float r = length(q) / length(float2(0.5 * pu.view.x / max(pu.view.y, 1.0), 0.5));
        c *= 1.0 - pu.vignette.x * smoothstep(pu.vignette.y, pu.vignette.z, r);
    }

    return float4(saturate(c), 1.0);
}
