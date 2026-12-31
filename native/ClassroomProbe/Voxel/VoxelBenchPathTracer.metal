#include <metal_stdlib>
using namespace metal;

// =============================================================================
// Z-Up 2-Level Sparse-Brick Voxel Path Tracer for VoxelArtReviewBench
// (3-bounce GI, soft area sun shadows, foliage SSS, GGX gold, À-Trous & ACES!)
// =============================================================================

constant uint32_t VBPT_EMPTY_BRICK = 0xFFFFFFFFu;
constant uint32_t VBPT_SOLID_BIT   = 0x80000000u;

struct VBPTUniforms {
    float4 cameraPos;    // xyz = eye, w = time
    float4 camRight;     // xyz = right, w = tanHalfFov * aspect
    float4 camUp;        // xyz = up, w = tanHalfFov
    float4 camForward;   // xyz = forward, w = moodCode
    int4   worldOrigin;  // xyz = min grid corner
    int4   worldDims;    // xyz = grid size (multiple of 8)
    int4   brickDims;    // xyz = worldDims / 8
    float4 sunDir;       // xyz = toward sun (Z-up), w = sunAngularRadius
    float4 sunColor;     // rgb = linear sun color, w = intensity
    float4 skyZenith;    // rgb = linear zenith sky, w = unused
    float4 skyHorizon;   // rgb = linear horizon sky, w = unused
    float4 frameParams;  // x = sampleIndex, y = width, z = height, w = exposure
    float4 postParams;   // x = maxBounces, y = denoiseFade, z = sssStrength, w = bloomStrength
};

struct VBPTHit {
    bool hit;
    float t;
    float3 pos;
    float3 normal;
    uint32_t packed;
};

static inline uint32_t vbptHash(thread uint32_t &s) {
    s = s * 747796405u + 2891336453u;
    uint32_t w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}

static inline float vbptRand(thread uint32_t &s) {
    return float(vbptHash(s)) * (1.0 / 4294967296.0);
}

static inline float3 vbptSrgbToLin(float3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, float3(2.4)), step(float3(0.04045), c));
}

static inline float3 vbptLinToSrgb(float3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c * 12.92, 1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), c));
}

static inline float3 vbptAces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

static inline void vbptONB(float3 n, thread float3 &t, thread float3 &b) {
    float3 up = abs(n.z) < 0.999 ? float3(0, 0, 1) : float3(1, 0, 0);
    t = normalize(cross(up, n));
    b = cross(n, t);
}

static inline float3 vbptCosHemisphere(float3 n, thread uint32_t &rng) {
    float u1 = vbptRand(rng), u2 = vbptRand(rng);
    float r = sqrt(u1), phi = 6.2831853 * u2;
    float3 t, b; vbptONB(n, t, b);
    return normalize(t * (r * cos(phi)) + b * (r * sin(phi)) + n * sqrt(max(0.0, 1.0 - u1)));
}

static inline float3 vbptCone(float3 axis, float maxAng, thread uint32_t &rng) {
    float cosMax = cos(maxAng);
    float z = mix(cosMax, 1.0, vbptRand(rng));
    float sinT = sqrt(max(0.0, 1.0 - z * z));
    float phi = 6.2831853 * vbptRand(rng);
    float3 t, b; vbptONB(axis, t, b);
    return normalize(t * (sinT * cos(phi)) + b * (sinT * sin(phi)) + axis * z);
}

static VBPTHit vbptTrace(
    float3 roWorld,
    float3 rd,
    float maxDist,
    constant VBPTUniforms &u,
    device const uint32_t *brickMap,
    device const uint32_t *brickData,
    bool shadowOnly
) {
    VBPTHit res;
    res.hit = false; res.t = maxDist; res.normal = float3(0, 0, 1); res.pos = roWorld; res.packed = 0u;

    float3 wDims = float3(u.worldDims.xyz);
    int3 wDimsI = u.worldDims.xyz;
    int3 bDims = u.brickDims.xyz;
    float3 ro = roWorld - float3(u.worldOrigin.xyz);

    float3 safeD = float3(
        abs(rd.x) < 1e-6 ? (rd.x >= 0 ? 1e-6 : -1e-6) : rd.x,
        abs(rd.y) < 1e-6 ? (rd.y >= 0 ? 1e-6 : -1e-6) : rd.y,
        abs(rd.z) < 1e-6 ? (rd.z >= 0 ? 1e-6 : -1e-6) : rd.z
    );
    float3 invD = 1.0 / safeD;
    float3 t0 = (float3(0.0) - ro) * invD;
    float3 t1 = (wDims - ro) * invD;
    float3 tMinV = min(t0, t1), tMaxV = max(t0, t1);
    float tEnter = max(max(tMinV.x, tMinV.y), max(tMinV.z, 0.0));
    float tExit = min(min(tMaxV.x, tMaxV.y), min(tMaxV.z, maxDist));
    if (tEnter >= tExit) return res;

    float3 lastN = float3(0, 0, 1);
    if (tEnter > 0.0) {
        if (tMinV.x >= tMinV.y && tMinV.x >= tMinV.z) lastN = float3(safeD.x > 0 ? -1 : 1, 0, 0);
        else if (tMinV.y >= tMinV.z) lastN = float3(0, safeD.y > 0 ? -1 : 1, 0);
        else lastN = float3(0, 0, safeD.z > 0 ? -1 : 1);
    }

    int3 step = int3(safeD.x > 0 ? 1 : -1, safeD.y > 0 ? 1 : -1, safeD.z > 0 ? 1 : -1);
    float3 tDelta = abs(invD);
    float tCurr = tEnter + (tEnter > 0.0 ? 0.0005 : 0.0);
    float3 pos = clamp(ro + safeD * tCurr, float3(0.0005), wDims - float3(0.0005));
    int3 gv = int3(floor(pos));
    float3 nextP = float3(gv + int3(safeD.x > 0 ? 1 : 0, safeD.y > 0 ? 1 : 0, safeD.z > 0 ? 1 : 0));
    float3 tMax = tCurr + (nextP - pos) * invD;

    int maxSteps = shadowOnly ? 140 : 320;
    for (int i = 0; i < maxSteps; i++) {
        if (gv.x < 0 || gv.x >= wDimsI.x || gv.y < 0 || gv.y >= wDimsI.y || gv.z < 0 || gv.z >= wDimsI.z) break;
        if (tCurr > tExit) break;
        int3 bc = gv >> 3;
        int bIdx = bc.z * (bDims.x * bDims.y) + bc.y * bDims.x + bc.x;
        uint32_t bId = brickMap[bIdx];
        if (bId == VBPT_EMPTY_BRICK) {
            int3 bBound = (bc + int3(safeD.x > 0 ? 1 : 0, safeD.y > 0 ? 1 : 0, safeD.z > 0 ? 1 : 0)) << 3;
            float3 tb = (float3(bBound) - ro) * invD;
            float tJump;
            if (tb.x < tb.y) {
                if (tb.x < tb.z) { tJump = tb.x; lastN = float3(-step.x, 0, 0); }
                else { tJump = tb.z; lastN = float3(0, 0, -step.z); }
            } else {
                if (tb.y < tb.z) { tJump = tb.y; lastN = float3(0, -step.y, 0); }
                else { tJump = tb.z; lastN = float3(0, 0, -step.z); }
            }
            tCurr = max(tCurr + 0.001, tJump + 0.0005);
            if (tCurr > tExit) break;
            pos = ro + safeD * tCurr;
            gv = int3(floor(pos));
            nextP = float3(gv + int3(safeD.x > 0 ? 1 : 0, safeD.y > 0 ? 1 : 0, safeD.z > 0 ? 1 : 0));
            tMax = tCurr + (nextP - pos) * invD;
            continue;
        }
        int3 lc = gv & 7;
        uint32_t pk = brickData[bId * 512u + uint32_t((lc.z << 6) | (lc.y << 3) | lc.x)];
        if ((pk & VBPT_SOLID_BIT) != 0u) {
            res.hit = true; res.t = tCurr; res.normal = lastN;
            res.pos = roWorld + rd * tCurr; res.packed = pk;
            return res;
        }
        if (tMax.x < tMax.y) {
            if (tMax.x < tMax.z) { tCurr = tMax.x; tMax.x += tDelta.x; gv.x += step.x; lastN = float3(-step.x, 0, 0); }
            else { tCurr = tMax.z; tMax.z += tDelta.z; gv.z += step.z; lastN = float3(0, 0, -step.z); }
        } else {
            if (tMax.y < tMax.z) { tCurr = tMax.y; tMax.y += tDelta.y; gv.y += step.y; lastN = float3(0, -step.y, 0); }
            else { tCurr = tMax.z; tMax.z += tDelta.z; gv.z += step.z; lastN = float3(0, 0, -step.z); }
        }
    }
    return res;
}

static inline float3 vbptSky(float3 dir, constant VBPTUniforms &u) {
    float h = clamp(dir.z * 0.5 + 0.5, 0.0, 1.0);
    float3 col = mix(u.skyHorizon.rgb, u.skyZenith.rgb, smoothstep(0.35, 0.85, h));
    float sDot = max(dot(dir, normalize(u.sunDir.xyz)), 0.0);
    col += u.sunColor.rgb * pow(sDot, 6.0) * 0.35;
    return col;
}

kernel void vbpt_pathtrace_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VBPTUniforms &u [[buffer(0)]],
    device const uint32_t *brickMap [[buffer(1)]],
    device const uint32_t *brickData [[buffer(2)]],
    texture2d<float, access::read> accumIn [[texture(0)]],
    texture2d<float, access::write> accumOut [[texture(1)]],
    texture2d<float, access::write> gNormalDepth [[texture(2)]],
    texture2d<float, access::write> gAlbedo [[texture(3)]]
) {
    uint W = uint(u.frameParams.y), H = uint(u.frameParams.z);
    if (gid.x >= W || gid.y >= H) return;
    uint32_t sampleIdx = uint32_t(u.frameParams.x);
    uint32_t rng = (gid.y * 1973u + gid.x * 9277u + sampleIdx * 26699u) | 1u;

    float2 j = float2(vbptRand(rng), vbptRand(rng));
    float ndcX = ((float(gid.x) + j.x) / float(W)) * 2.0 - 1.0;
    float ndcY = 1.0 - ((float(gid.y) + j.y) / float(H)) * 2.0;

    float3 ro = u.cameraPos.xyz;
    float3 rd = normalize(u.camForward.xyz + u.camRight.xyz * (ndcX * u.camRight.w) + u.camUp.xyz * (ndcY * u.camUp.w));

    float3 throughput = float3(1.0);
    float3 rad = float3(0.0);
    float3 primN = float3(0, 0, 1);
    float primD = 999.0;
    float3 primAlb = float3(0.0);
    float primEm = 0.0;
    float3 sunDir = normalize(u.sunDir.xyz);
    int maxBounces = int(u.postParams.x);

    for (int bounce = 0; bounce <= maxBounces; bounce++) {
        VBPTHit h = vbptTrace(ro, rd, 280.0, u, brickMap, brickData, false);
        if (!h.hit) {
            rad += throughput * vbptSky(rd, u);
            break;
        }
        float3 srgb = float3(float((h.packed >> 16) & 0xFFu), float((h.packed >> 8) & 0xFFu), float(h.packed & 0xFFu)) / 255.0;
        float3 alb = vbptSrgbToLin(srgb);
        int mat = int((h.packed >> 24) & 0x7u);
        bool isEm = (mat == 3);
        bool isMetal = (mat == 5);
        bool isCrystal = (mat == 6);
        bool isFol = (mat == 1);

        if (bounce == 0) {
            primN = h.normal; primD = h.t; primAlb = alb; primEm = isEm ? 1.0 : 0.0;
        }
        if (isEm) {
            rad += throughput * alb * 3.4;
            break;
        }

        // Subtle voxel tile micro-seam
        float3 cf = fract(h.pos);
        float3 an = abs(h.normal);
        float edge = 0.0;
        if (an.z > 0.5) edge = 1.0 - smoothstep(0.0, 0.09, min(min(cf.x, 1.0 - cf.x), min(cf.y, 1.0 - cf.y)));
        else if (an.x > 0.5) edge = 1.0 - smoothstep(0.0, 0.09, min(min(cf.y, 1.0 - cf.y), min(cf.z, 1.0 - cf.z)));
        else edge = 1.0 - smoothstep(0.0, 0.09, min(min(cf.x, 1.0 - cf.x), min(cf.z, 1.0 - cf.z)));
        alb *= (1.0 - edge * 0.045);

        float3 originNext = h.pos + h.normal * 0.02;
        // Next-event estimation: soft area sun shadow!
        float3 shDir = vbptCone(sunDir, u.sunDir.w, rng);
        float ndl = max(dot(h.normal, shDir), 0.0);
        if (ndl > 0.0 || isFol) {
            VBPTHit sh = vbptTrace(originNext, shDir, 220.0, u, brickMap, brickData, true);
            if (!sh.hit) {
                float sss = isFol ? u.postParams.z * max(0.0, dot(-h.normal, shDir)) : 0.0;
                rad += throughput * alb * u.sunColor.rgb * u.sunColor.w * (ndl + sss);
            }
        }

        if (isMetal) {
            throughput *= mix(float3(0.95, 0.80, 0.42), alb, 0.85);
            rd = normalize(reflect(rd, h.normal) + vbptCosHemisphere(h.normal, rng) * 0.22);
        } else if (isCrystal) {
            throughput *= mix(alb, float3(1.0), 0.45);
            rd = normalize(reflect(rd, h.normal) + vbptCosHemisphere(h.normal, rng) * 0.14);
        } else {
            throughput *= alb;
            rd = vbptCosHemisphere(h.normal, rng);
        }
        ro = originNext;
        if (bounce >= 1 && max(throughput.r, max(throughput.g, throughput.b)) < 0.03) break;
    }

    rad = min(rad, float3(8.0));
    gNormalDepth.write(float4(primN, primD), gid);
    gAlbedo.write(float4(primAlb, primEm), gid);
    float3 outC = rad;
    if (sampleIdx > 0u) {
        outC = mix(accumIn.read(gid).rgb, rad, 1.0 / float(sampleIdx + 1u));
    }
    accumOut.write(float4(outC, 1.0), gid);
}

kernel void vbpt_atrous_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant int &stepSize [[buffer(0)]],
    texture2d<float, access::read> colIn [[texture(0)]],
    texture2d<float, access::read> gND [[texture(1)]],
    texture2d<float, access::read> gAlb [[texture(2)]],
    texture2d<float, access::write> colOut [[texture(3)]]
) {
    uint W = colOut.get_width(), H = colOut.get_height();
    if (gid.x >= W || gid.y >= H) return;
    float3 c0 = colIn.read(gid).rgb;
    float4 nd0 = gND.read(gid), a0 = gAlb.read(gid);
    if (nd0.w > 450.0 || a0.w > 0.5) { colOut.write(float4(c0, 1.0), gid); return; }

    const float kW[5] = { 1.0/16.0, 4.0/16.0, 6.0/16.0, 4.0/16.0, 1.0/16.0 };
    float3 sum = float3(0.0); float wSum = 0.0;
    for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++) {
            uint2 sc = uint2(clamp(int(gid.x) + dx * stepSize, 0, int(W) - 1), clamp(int(gid.y) + dy * stepSize, 0, int(H) - 1));
            float4 nd1 = gND.read(sc), a1 = gAlb.read(sc);
            float wn = pow(max(0.0, dot(nd0.xyz, nd1.xyz)), 24.0);
            float wd = exp(-abs(nd0.w - nd1.w) / (0.045 * nd0.w + 1.5));
            float wa = exp(-length(a0.rgb - a1.rgb) * 7.0);
            float w = kW[dx + 2] * kW[dy + 2] * wn * wd * wa;
            sum += colIn.read(sc).rgb * w;
            wSum += w;
        }
    }
    colOut.write(float4(wSum > 0.0001 ? sum / wSum : c0, 1.0), gid);
}

kernel void vbpt_composite_kernel(
    uint2 gid [[thread_position_in_grid]],
    constant VBPTUniforms &u [[buffer(0)]],
    texture2d<float, access::read> rawTex [[texture(0)]],
    texture2d<float, access::read> denTex [[texture(1)]],
    texture2d<float, access::write> outSrgb [[texture(2)]]
) {
    uint W = outSrgb.get_width(), H = outSrgb.get_height();
    if (gid.x >= W || gid.y >= H) return;
    float3 hdr = mix(rawTex.read(gid).rgb, denTex.read(gid).rgb, u.postParams.y);
    float3 mapped = vbptAces(hdr * u.frameParams.w);
    float luma = dot(mapped, float3(0.2126, 0.7152, 0.0722));
    mapped = mix(float3(luma), mapped, 1.12);
    float2 uv = (float2(gid) + 0.5) / float2(W, H) - 0.5;
    float vig = 1.0 - smoothstep(0.45, 0.94, length(uv * float2(1.0, 1.15))) * 0.14;
    outSrgb.write(float4(vbptLinToSrgb(mapped * vig), 1.0), gid);
}
