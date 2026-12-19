#include <metal_stdlib>
using namespace metal;

// Pure-Metal 3D Voxel Lab shaders.
// All identifiers are prefixed with Voxel / voxel to avoid colliding with ShadowLabShaders or MeadowPostProcess.

struct VoxelVertexIn {
    float4 position;   // xyz = position, w = vertex AO (0.42...1.0)
    float4 normalMat;  // xyz = outward normal, w = material ID (0 solid, 1 foliage, 2 water, 3 emissive, 4 translucent)
    float4 color;      // rgba
    float4 uvExtra;    // xy = quad local UV (0...1), z = wind weight, w = phase
};

struct VoxelFrameUniforms {
    float4x4 viewProj;
    float4x4 lightViewProj;
    float4 sunDirTime;     // xyz = sun unit direction (toward sun), w = elapsed time
    float4 cameraPos;      // xyz = eye position, w = fog density
    float4 skyTop;         // rgb = zenith sky color, w = unused
    float4 skyHorizon;     // rgb = horizon sky / fog color, w = unused
    float4 options;        // x = shadows on, y = 1/shadowSize, z = AO strength (0...1), w = bevel highlight (0...1)
};

struct VoxelDrawUniforms {
    float4x4 model;
    float4x4 normalMatrix;
    float4 tint;           // rgb = multiply tint (1,1,1 normal), w = opacity multiplier
    float4 params;         // x = emissive boost, y = wind scale, z = flash white mix, w = unused
};

struct VoxelSkyRaster {
    float4 position [[position]];
    float2 uv;
};

struct VoxelRaster {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float3 localPos;
    float4 color;
    float2 uv;
    float ao;
    float matID;
    float phase;
};

// MARK: - Sky Gradient Backdrop (Full-screen triangle)

vertex VoxelSkyRaster voxelSkyVertex(uint id [[vertex_id]]) {
    const float2 positions[3] = { float2(-1, 1), float2(-1, -3), float2(3, 1) };
    VoxelSkyRaster out;
    float2 p = positions[id];
    out.position = float4(p, 0.9999, 1.0);
    out.uv = float2((p.x + 1.0) * 0.5, (1.0 - p.y) * 0.5);
    return out;
}

fragment float4 voxelSkyFragment(VoxelSkyRaster in [[stage_in]], constant VoxelFrameUniforms &frame [[buffer(1)]]) {
    float t = clamp(pow(in.uv.y, 0.85), 0.0, 1.0);
    float3 sky = mix(frame.skyTop.rgb, frame.skyHorizon.rgb, t);
    // Gentle sunlit golden scatter glow matching Meadow afternoon warmth
    float2 sunScreen = float2(0.28 + frame.sunDirTime.x * 0.18, 0.18);
    float sunGlow = exp(-length((in.uv - sunScreen) * float2(1.4, 2.2)) * 2.2);
    sky += float3(1.0, 0.88, 0.62) * (sunGlow * 0.24);
    // Subtle horizon band haze
    float horizonMist = smoothstep(0.58, 1.0, in.uv.y);
    sky = mix(sky, frame.skyHorizon.rgb * 1.04, horizonMist * 0.35);
    return float4(saturate(sky), 1.0);
}

// MARK: - Shared Vertex Displacement (Gentle Foliage Sway & Water Ripple)

static float3 voxelApplyLocalMotion(VoxelVertexIn v, constant VoxelFrameUniforms &frame, constant VoxelDrawUniforms &draw) {
    float3 p = v.position.xyz;
    float t = frame.sunDirTime.w;
    float matID = v.normalMat.w;

    if (matID > 0.5 && matID < 1.5 && v.uvExtra.z > 0.01) {
        // Gentle breeze sway on foliage voxels
        float gust = 0.72 + 0.28 * sin(t * 0.85 + p.x * 0.18 + p.y * 0.14);
        float sway = (sin(t * 1.9 + v.uvExtra.w + p.x * 0.25) + 0.35 * sin(t * 3.1 + p.y * 0.2)) * 0.045 * gust * draw.params.y;
        p.x += sway * v.uvExtra.z;
        p.y += sway * 0.55 * v.uvExtra.z;
    } else if (matID > 1.5 && matID < 2.5 && v.normalMat.z > 0.5) {
        // Calm sunlit water surface undulation
        float wave = sin(t * 2.1 + p.x * 0.75 + p.y * 0.55) * 0.045
                   + cos(t * 1.5 - p.x * 0.45 + p.y * 0.85) * 0.032;
        p.z += wave;
    }
    return p;
}

// MARK: - Directional Shadow Depth Pass

vertex float4 voxelShadowVertex(
    uint id [[vertex_id]],
    device const VoxelVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]]
) {
    VoxelVertexIn v = verts[id];
    float3 localPos = voxelApplyLocalMotion(v, frame, draw);
    float4 worldPos = draw.model * float4(localPos, 1.0);
    return frame.lightViewProj * worldPos;
}

// MARK: - Main Voxel Geometry Pass

vertex VoxelRaster voxelMainVertex(
    uint id [[vertex_id]],
    device const VoxelVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]]
) {
    VoxelVertexIn v = verts[id];
    float3 localPos = voxelApplyLocalMotion(v, frame, draw);
    float4 worldPos = draw.model * float4(localPos, 1.0);
    float3 n = normalize((draw.normalMatrix * float4(v.normalMat.xyz, 0.0)).xyz);

    VoxelRaster out;
    out.position = frame.viewProj * worldPos;
    out.worldPos = worldPos.xyz;
    out.worldNormal = n;
    out.localPos = localPos;
    out.color = v.color;
    out.uv = v.uvExtra.xy;
    out.ao = v.position.w;
    out.matID = v.normalMat.w;
    out.phase = v.uvExtra.w;
    return out;
}

// 9-tap Gaussian-weighted PCF shadow sampling (mirrors ShadowLabShaders soft shadow feel)
static float voxelShadowVisibility(
    float3 worldPos,
    float3 worldNormal,
    constant VoxelFrameUniforms &frame,
    depth2d<float> shadowMap
) {
    if (frame.options.x < 0.5) return 1.0;
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float ndl = max(dot(worldNormal, sunDir), 0.0);
    // Normal offset eliminates self-shadow acne on flat faces while keeping contact shadows crisp
    float3 biasedPos = worldPos + worldNormal * mix(0.095, 0.035, ndl);
    float4 clip = frame.lightViewProj * float4(biasedPos, 1.0);
    float3 p = clip.xyz / max(clip.w, 1e-5);
    float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    if (any(uv < 0.002) || any(uv > 0.998) || p.z < 0.0 || p.z > 1.0) return 1.0;

    constexpr sampler comparison(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float texel = frame.options.y * 1.15;
    float refDepth = p.z - 0.00045;
    float v = shadowMap.sample_compare(comparison, uv, refDepth) * 4.0;
    v += shadowMap.sample_compare(comparison, uv + float2(-texel, 0.0), refDepth) * 2.0;
    v += shadowMap.sample_compare(comparison, uv + float2( texel, 0.0), refDepth) * 2.0;
    v += shadowMap.sample_compare(comparison, uv + float2(0.0, -texel), refDepth) * 2.0;
    v += shadowMap.sample_compare(comparison, uv + float2(0.0,  texel), refDepth) * 2.0;
    v += shadowMap.sample_compare(comparison, uv + float2(-texel, -texel), refDepth);
    v += shadowMap.sample_compare(comparison, uv + float2( texel, -texel), refDepth);
    v += shadowMap.sample_compare(comparison, uv + float2(-texel,  texel), refDepth);
    v += shadowMap.sample_compare(comparison, uv + float2( texel,  texel), refDepth);
    return v * (1.0 / 16.0);
}

fragment float4 voxelMainFragment(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    float3 n = normalize(in.worldNormal);
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float3 viewDir = normalize(frame.cameraPos.xyz - in.worldPos);
    float t = frame.sunDirTime.w;

    float3 albedo = in.color.rgb * draw.tint.rgb;
    float alpha = in.color.a * draw.tint.w;

    // Tactile micro-bevel on individual voxel cubes (subtle sunlit top edge + softly defined seams)
    float edgeDist = min(min(in.uv.x, 1.0 - in.uv.x), min(in.uv.y, 1.0 - in.uv.y));
    float bevelMask = 1.0 - smoothstep(0.0, 0.14, edgeDist);
    float bevelStrength = frame.options.w;

    // Special Material: Emissive (lanterns, campfire, runes, crystals) -> pushes over Bloom threshold!
    if (in.matID > 2.5 && in.matID < 3.5) {
        float pulse = 0.88 + 0.12 * sin(t * 3.8 + in.phase);
        float3 glow = albedo * (1.28 + draw.params.x * 0.45) * pulse;
        glow = mix(glow, float3(1.0), draw.params.z);
        return float4(saturate(glow), alpha);
    }

    // Special Material: Translucent Spherical Energy Shield / Crystal
    if (in.matID > 3.5) {
        float3 localDir = length(in.localPos) > 1e-4 ? normalize(in.localPos) : float3(0.0, 0.0, 1.0);
        float3 sphereN = normalize((draw.normalMatrix * float4(localDir, 0.0)).xyz);
        // Blend voxel face normal with radial spherical normal for a crisp circular glowing orb with delicate micro-facets
        float3 smoothN = normalize(mix(n, sphereN, 0.72));
        float ndv = abs(dot(smoothN, viewDir));
        float fresnel = pow(1.0 - ndv, 2.35);
        float scan = 0.5 + 0.5 * sin(in.localPos.z * 1.4 - t * 3.8);
        float rimGlow = smoothstep(0.32, 0.92, 1.0 - ndv);
        float edgeGlint = bevelMask * 0.22;
        float3 shieldCol = mix(albedo, float3(0.84, 0.99, 1.0), fresnel * 0.65 + edgeGlint + scan * 0.14);
        shieldCol += float3(0.38, 0.85, 1.0) * (rimGlow * 0.36);
        // Ultra-clean transparent center (~0.07) and luminous circular rim (~0.68)
        float shieldAlpha = clamp(alpha * (0.07 + fresnel * 0.62 + rimGlow * 0.18 + edgeGlint * 0.28 + scan * 0.04), 0.0, 0.72);
        return float4(saturate(shieldCol), shieldAlpha);
    }

    float visibility = voxelShadowVisibility(in.worldPos, n, frame, shadowMap);
    float ndl = max(dot(n, sunDir), 0.0);

    // Subtle directional face separation gives voxel geometry instant architectural readability
    float faceLift = n.z > 0.5 ? 1.03 : (n.z < -0.5 ? 0.58 : (n.x > 0.5 ? 0.90 : (n.x < -0.5 ? 0.74 : (n.y < -0.5 ? 0.94 : 0.72))));

    // Hemisphere ambient: warm sky zenith vs soft cool-teal shadow bounce
    float hemiT = n.z * 0.5 + 0.5;
    float3 ambient = mix(float3(0.24, 0.29, 0.36), float3(0.45, 0.50, 0.54), hemiT);

    // Foliage soft subsurface scattering glow when sunlit
    float sss = 0.0;
    if (in.matID > 0.5 && in.matID < 1.5) {
        float backSun = pow(clamp(dot(-viewDir, sunDir), 0.0, 1.0), 2.5);
        sss = (0.12 + 0.18 * backSun) * visibility;
    }

    float3 sunColor = float3(1.12, 1.02, 0.84);
    float3 shadowTint = float3(0.72, 0.81, 0.95);

    float directTerm = ndl * visibility;
    float3 lightSum = ambient * mix(shadowTint, float3(1.0), clamp(visibility * 0.5 + 0.5, 0.0, 1.0))
                    + sunColor * directTerm * 0.62
                    + float3(1.0, 0.92, 0.58) * sss;

    // Corner AO softens creases between blocks without crushing dark tones
    float ao = mix(1.0, in.ao, frame.options.z);

    float3 col = albedo * faceLift * lightSum * ao;

    // Water material: animated crisp ripple highlights, Fresnel sky reflection, crystal alpha
    if (in.matID > 1.5 && in.matID < 2.5) {
        float ripple = sin(in.worldPos.x * 1.9 + t * 2.2) * cos(in.worldPos.y * 1.7 - t * 1.6);
        float sparkle = pow(smoothstep(0.60, 0.98, ripple * 0.5 + 0.5), 3.0);
        float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);
        float3 reflectSky = mix(frame.skyHorizon.rgb, float3(1.0, 0.97, 0.88), 0.35);
        col = mix(col, reflectSky, fresnel * 0.42);
        col += float3(0.95, 0.98, 1.0) * (sparkle * 0.30 * visibility);
        alpha = clamp(alpha * (0.76 + fresnel * 0.16), 0.55, 0.95);
    } else {
        // Subtle voxel cube edge highlight on top/side seams for handcrafted toy-block charm
        float edgeShade = (n.z > 0.5 ? 1.0 : 0.4) * bevelMask * bevelStrength;
        col *= (1.0 - bevelMask * 0.055 * bevelStrength);
        col += float3(1.0, 0.97, 0.90) * (edgeShade * 0.065 * clamp(visibility + 0.25, 0.0, 1.0));
    }

    // Subtle warm sunlit specular pop on top faces (makes miniature diorama look sunlit)
    float3 halfVec = normalize(sunDir + viewDir);
    float spec = pow(max(dot(n, halfVec), 0.0), 28.0) * visibility * (in.matID > 1.5 && in.matID < 2.5 ? 0.55 : 0.09);
    col += sunColor * spec;

    // Hit flash support for future combat effects
    col = mix(col, float3(1.0), draw.params.z);

    // Gentle aerial distance fog blending edges into sky horizon
    float dist = length(frame.cameraPos.xyz - in.worldPos);
    float fogT = 1.0 - exp(-pow(dist * frame.cameraPos.w, 2.0));
    col = mix(col, frame.skyHorizon.rgb, clamp(fogT, 0.0, 0.65));

    return float4(saturate(col), alpha);
}
