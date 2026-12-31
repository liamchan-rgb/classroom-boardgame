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
    float4 skyTop;         // rgb = zenith sky color, w = fogStart distance (dynamic camera scale!)
    float4 skyHorizon;     // rgb = horizon sky / fog color, w = unused
    float4 options;        // x = shadows on, y = 1/shadowSize, z = AO strength (0...1), w = bevel highlight (0...1)
};

struct VoxelDrawUniforms {
    float4x4 model;
    float4x4 normalMatrix;
    float4 tint;           // rgb = multiply tint (1,1,1 normal), w = opacity multiplier
    float4 params;         // x = emissive boost, y = wind scale, z = flash white mix, w = per-instance anim phase
    float4 animParams;     // x = animMode (0..11), y = speed (0 = default), z = actionProgress (0..1 atk, <0 hurt, >1.5 KO), w = moveIntensity (0..1) or wingRoot (mode 1)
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
    float boneID;
    uint instanceID [[flat]];
};

// MARK: - Linear / sRGB & ACES Filmic Helpers

static inline float3 voxelSrgbToLinear(float3 c) {
    c = max(c, float3(0.0));
    return mix(c / 12.92, pow((c + 0.055) / 1.055, float3(2.4)), step(float3(0.04045), c));
}

static inline float3 voxelLinearToSrgb(float3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c * 12.92, 1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), c));
}

static inline float3 voxelAcesToneMap(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

static inline float voxelIGN(float2 p) {
    return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715))));
}

struct VoxelGBufferOut {
    float4 color [[color(0)]];      // Linear HDR direct radiance (before GI & ACES)
    float4 normalMat [[color(1)]];  // xyz = world unit normal, w = matID
    float4 albedo [[color(2)]];     // rgb = linear albedo for GI bounce multiply, a = ao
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

static float3 voxelEvalSkyLinear(float2 uv, constant VoxelFrameUniforms &frame) {
    float t = clamp(pow(uv.y, 0.85), 0.0, 1.0);
    float3 topL = voxelSrgbToLinear(frame.skyTop.rgb);
    float3 horL = voxelSrgbToLinear(frame.skyHorizon.rgb);
    float3 sky = mix(topL, horL, t);
    // Warm sunlit parchment-gold Mie horizon scatter glow echoing Iryliaworks storybook skies
    float2 sunScreen = float2(0.28 + frame.sunDirTime.x * 0.18, 0.22);
    float sunGlow = exp(-length((uv - sunScreen) * float2(1.25, 1.95)) * 2.0);
    sky += float3(1.0, 0.84, 0.52) * (sunGlow * 0.42);
    float horizonMist = smoothstep(0.52, 1.0, uv.y);
    sky = mix(sky, horL * 1.06, horizonMist * 0.42);
    return max(sky, float3(0.0));
}

fragment float4 voxelSkyFragment(VoxelSkyRaster in [[stage_in]], constant VoxelFrameUniforms &frame [[buffer(1)]]) {
    float3 lin = voxelEvalSkyLinear(in.uv, frame);
    return float4(voxelLinearToSrgb(voxelAcesToneMap(lin * 0.96)), 1.0);
}

fragment VoxelGBufferOut voxelSkyFragmentHDR(VoxelSkyRaster in [[stage_in]], constant VoxelFrameUniforms &frame [[buffer(1)]]) {
    VoxelGBufferOut out;
    out.color = float4(voxelEvalSkyLinear(in.uv, frame), 1.0);
    out.normalMat = float4(0.5, 0.5, 1.0, 0.0);
    out.albedo = float4(0.0, 0.0, 0.0, 1.0);
    return out;
}

// MARK: - Shared Vertex Displacement (Foliage Sway, Water Ripple & Full-Species Procedural Animation)

static float3 voxelRotX(float3 p, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    return pivot + float3(d.x, d.y * c - d.z * s, d.y * s + d.z * c);
}

static float3 voxelRotY(float3 p, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    return pivot + float3(d.x * c + d.z * s, d.y, -d.x * s + d.z * c);
}

static float3 voxelRotZ(float3 p, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    return pivot + float3(d.x * c - d.y * s, d.x * s + d.y * c, d.z);
}

// Rigid-body rotation helpers that transform BOTH position AND normal (zero cube flattening or lighting skew!)
static void voxelRigRotX(thread float3 &p, thread float3 &n, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    p = pivot + float3(d.x, d.y * c - d.z * s, d.y * s + d.z * c);
    n = float3(n.x, n.y * c - n.z * s, n.y * s + n.z * c);
}

static void voxelRigRotY(thread float3 &p, thread float3 &n, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    p = pivot + float3(d.x * c + d.z * s, d.y, -d.x * s + d.z * c);
    n = float3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
}

static void voxelRigRotZ(thread float3 &p, thread float3 &n, float3 pivot, float angle) {
    float s = sin(angle), c = cos(angle);
    float3 d = p - pivot;
    p = pivot + float3(d.x * c - d.y * s, d.x * s + d.y * c, d.z);
    n = float3(n.x * c - n.y * s, n.x * s + n.y * c, n.z);
}

static void voxelApplyClothWave(
    thread float3 &p,
    thread float3 &n,
    float distFromPin,
    float maxLen,
    float t,
    float phase,
    float windAmp,
    float freq,
    float crossFreq,
    float outwardBias
) {
    float w = clamp(distFromPin / max(maxLen, 0.5), 0.0, 1.35);
    float w2 = w * w;
    float gust = 0.72 + 0.28 * sin(t * 1.15 + phase * 1.7);
    float wave1 = sin(t * freq - distFromPin * 0.55 + p.x * crossFreq + phase);
    float wave2 = sin(t * (freq * 1.63) - distFromPin * 0.92 - p.x * (crossFreq * 1.4) + phase * 1.3);
    float dy = (wave1 * 0.72 + wave2 * 0.28 + outwardBias) * windAmp * w2 * gust;
    float dx = sin(t * (freq * 0.68) - distFromPin * 0.40 + phase * 0.7) * (windAmp * 0.36) * w2 * gust;
    p.y += dy;
    p.x += dx;
    float dSlope = cos(t * freq - distFromPin * 0.55 + p.x * crossFreq + phase) * 0.30 * w;
    n = normalize(n + float3(dSlope * 0.32, 0.0, dSlope));
}

static void voxelApplyLocalMotion(
    VoxelVertexIn v,
    constant VoxelFrameUniforms &frame,
    thread const VoxelDrawUniforms &draw,
    thread float3 &p,
    thread float3 &n
) {
    p = v.position.xyz;
    n = v.normalMat.xyz;
    float mode = draw.animParams.x;
    if (mode < 0.5) {
        float matID = v.normalMat.w;
        if (matID > 0.5 && matID < 1.5 && v.uvExtra.z > 0.01 && draw.params.y > 0.001) {
            float t = frame.sunDirTime.w;
            float gust = 0.72 + 0.28 * sin(t * 0.85 + p.x * 0.18 + p.y * 0.14);
            float sway = (sin(t * 1.9 + p.x * 0.42 + p.z * 0.28) + 0.35 * sin(t * 3.1 + p.y * 0.38)) * 0.045 * gust * draw.params.y;
            p.x += sway * v.uvExtra.z;
            p.y += sway * 0.55 * v.uvExtra.z;
        } else if (matID > 1.5 && matID < 2.5 && v.normalMat.z > 0.5) {
            float t = frame.sunDirTime.w;
            float wave = sin(t * 2.1 + p.x * 0.75 + p.y * 0.55) * 0.045
                       + cos(t * 1.5 - p.x * 0.45 + p.y * 0.85) * 0.032;
            p.z += wave;
        }
        return;
    }
    float t = frame.sunDirTime.w;
    float phase = draw.params.w;
    float matID = v.normalMat.w;
    float speed = draw.animParams.y;
    float act = draw.animParams.z;
    float moveW = draw.animParams.w;
    int bone = int(round(v.uvExtra.z));

    if (mode > 0.5 && mode < 1.5) {
        // Mode 1: Hinged Wing Flap (Birds, Gulls, Butterflies, Owl, Wasp)
        float flapSpd = speed > 0.01 ? speed : 7.5;
        float wingRoot = moveW > 0.05 ? moveW : 1.40;
        bool isFast = flapSpd > 11.0;
        float wave = sin(t * flapSpd + phase);
        // Subtle glide modulation on larger birds
        float amp = isFast ? 0.92 : (0.68 * (0.62 + 0.38 * smoothstep(-0.2, 0.7, sin(t * 1.4 + phase * 0.7))));
        float ang = wave * amp;
        if (abs(p.x) > wingRoot) {
            float sx = p.x >= 0.0 ? 1.0 : -1.0;
            float3 pivot = float3(sx * wingRoot, 0.0, isFast ? 0.35 : 0.45);
            // Positive flap lifts right wing (+X) up and left wing (-X) symmetrically
            p = voxelRotY(p, pivot, -sx * ang);
        }
        // Subtle counter-bob on body when wings beat downward
        p.z += -wave * (isFast ? 0.22 : 0.35);
    } else if (mode > 1.5 && mode < 2.5) {
        // Mode 2: 100% Rigid-Bone Sculpted Biped Hero (18x14x22, origin (-9,-7,0), front -Y, cape +Y)
        // Weapon attack styles selected cleanly by speed:
        //   <= 9.0: Mage (levitate staff cast)
        //   9.0..10.2: Paladin (tower-shield bash + overhead holy greatsword smite)
        //   10.2..11.8: Knight (agile diagonal cross-slash + shield guard)
        //   > 11.8: Ranger (side-stance recurve bow draw & loose)
        if (act > 1.5) {
            voxelRigRotX(p, n, float3(0.0, 0.0, 1.0), 1.38);
            p.z = max(-0.2, p.z - 0.5);
        } else if (act > 1.22) {
            float cheer = abs(sin(t * 7.5 + phase));
            if (bone > 0) {
                if (bone == 5) {
                    voxelRigRotX(p, n, float3(4.0, -0.5, 9.8), -2.25 - cheer * 0.25);
                } else if (bone == 4) {
                    voxelRigRotX(p, n, float3(-4.0, -0.5, 9.8), -2.05 - cheer * 0.28);
                } else if (bone == 13) {
                    voxelRigRotX(p, n, float3(0.0, 2.2, 11.0), 0.35 + cheer * 0.25);
                }
                if (bone == 1 || bone == 2 || bone == 4 || bone == 5 || bone == 13) {
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 5.2), sin(t * 5.2 + phase) * 0.14);
                }
            }
            p.z += cheer * 1.45;
        } else {
            float move = clamp(moveW, 0.0, 1.0);
            float walkSpd = speed > 0.01 ? speed : 11.0;
            float cyc = t * walkSpd + phase;
            float sC = sin(cyc);
            float breathe = sin(t * 2.8 + phase) * 0.16;
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.18, a) * (1.0 - smoothstep(0.24, 0.36, a))) : 0.0;
            float strike = isAtk ? (smoothstep(0.24, 0.38, a) * (1.0 - smoothstep(0.44, 0.58, a))) : 0.0;
            float follow = isAtk ? (smoothstep(0.44, 0.56, a) * (1.0 - smoothstep(0.66, 0.96, a))) : 0.0;
            float atkEnv = isAtk ? sin(a * 3.14159265) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;
            bool isMage = (speed > 0.01 && speed <= 9.0);
            bool isPaladin = (speed > 9.0 && speed <= 10.2);
            bool isRanger = (speed > 11.8);

            if (bone > 0) {
                if (bone == 6 || bone == 7) {
                    float legS = (bone == 6) ? -1.0 : 1.0;
                    float swing = sC * legS * 0.78 * move;
                    if (isAtk && !isMage) {
                        swing += legS * (isPaladin ? (0.30 * wind - 0.44 * strike - 0.20 * follow) : (0.22 * wind - 0.34 * strike - 0.16 * follow));
                    }
                    voxelRigRotX(p, n, float3(legS * 2.0, 0.0, 5.0), swing);
                } else if (bone == 13) {
                    float capeAng = 0.16 + 0.40 * move + (isMage ? 0.48 * strike : 0.30 * atkEnv) + sin(t * 4.6 + phase) * 0.07;
                    voxelRigRotX(p, n, float3(0.0, 2.2, 11.0), capeAng);
                    voxelApplyClothWave(p, n, max(0.0, 11.0 - p.z), 9.5, t, phase, 0.85 + 0.75 * move + 0.95 * atkEnv, 5.4 + 2.6 * move, 0.45, 0.28);
                } else if (bone == 5) {
                    float rx = -sC * 0.64 * move + sin(t * 2.4 + phase) * 0.07;
                    float rz = 0.0;
                    if (isAtk) {
                        if (isRanger) {
                            // Keep upright bow aimed straight forward (-Y) with crisp release kick
                            rx = -0.22 * wind - 0.12 * strike + 0.10 * follow;
                            rz = 0.42 * (wind + strike) + 0.18 * follow;
                        } else if (isMage) {
                            // Upright staff: cock high overhead -> thrust orb forward -> recover
                            rx = -0.78 * wind + 0.92 * strike + 0.42 * follow;
                        } else if (isPaladin) {
                            // Upright sacred greatsword: high overhead cock -> crushing forward smite
                            rx = -0.96 * wind + 1.08 * strike + 1.28 * follow;
                        } else {
                            // Upright knight sword: diagonal cock back -> cross-body slash forward
                            rx = -0.82 * wind + 1.02 * strike + 1.22 * follow;
                            rz = 0.42 * wind - 0.58 * strike - 0.32 * follow;
                        }
                    }
                    voxelRigRotX(p, n, float3(4.0, -0.5, 9.8), rx);
                    voxelRigRotZ(p, n, float3(4.0, -0.5, 9.8), rz);
                } else if (bone == 4) {
                    float lx = sC * 0.56 * move;
                    float lz = 0.0;
                    if (isAtk) {
                        if (isRanger) {
                            // Pull bowstring back across chest -> snap free on loose
                            lx = -1.24 * wind - 0.42 * strike + 0.12 * follow;
                            lz = -0.62 * wind + 0.25 * strike;
                        } else if (isMage) {
                            // Free hand channels arcane energy forward
                            lx = -0.85 * wind - 1.25 * strike - 0.52 * follow;
                            lz = -0.24 * wind;
                        } else if (isPaladin) {
                            // Aggressive tower shield bash forward!
                            lx = 0.18 * wind - 1.18 * strike - 0.58 * follow;
                            lz = 0.32 * wind + 0.22 * strike;
                        } else {
                            // Shield guard tight across chest
                            lx = 0.20 * wind - 0.68 * strike - 0.42 * follow;
                            lz = 0.38 * (wind + strike);
                        }
                    }
                    voxelRigRotX(p, n, float3(-4.0, -0.5, 9.8), lx);
                    voxelRigRotZ(p, n, float3(-4.0, -0.5, 9.8), lz);
                } else if (bone == 2) {
                    if (p.z > 18.2 && p.y > 0.2) {
                        float hd = p.z - 18.2;
                        p.x += sin(t * 4.8 + phase - hd * 0.5) * 0.14 * hd;
                        p.y += cos(t * 3.9 + phase) * 0.08 * hd;
                    }
                    float headX = isAtk ? (isRanger ? -0.04 * wind : (-0.12 * wind + 0.14 * strike)) : 0.0;
                    float headZ = isAtk && isRanger ? (0.48 * (wind + strike)) : 0.0;
                    voxelRigRotX(p, n, float3(0.0, 0.0, 12.0), headX - 0.25 * hurt);
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 12.0), headZ);
                }

                // Hierarchical parent waist rotation (100% rigid — zero vertical stretch!)
                if (bone == 1 || bone == 2 || bone == 4 || bone == 5 || bone == 13) {
                    p.z += breathe + abs(sC) * 0.42 * move;
                    float atkLean = 0.0;
                    float atkTwist = 0.0;
                    if (isAtk) {
                        if (isRanger) {
                            atkLean = -0.08 * wind - 0.12 * strike;
                            atkTwist = -0.56 * (wind + strike * 0.85) - 0.22 * follow;
                        } else if (isMage) {
                            atkLean = -0.14 * wind + 0.20 * strike + 0.10 * follow;
                            atkTwist = 0.16 * wind - 0.28 * strike;
                        } else if (isPaladin) {
                            atkLean = -0.20 * wind + 0.26 * strike + 0.18 * follow;
                            atkTwist = 0.36 * wind - 0.56 * strike - 0.26 * follow;
                        } else {
                            atkLean = -0.16 * wind + 0.24 * strike + 0.16 * follow;
                            atkTwist = 0.44 * wind - 0.68 * strike - 0.30 * follow;
                        }
                    }
                    voxelRigRotX(p, n, float3(0.0, 0.0, 5.2), 0.16 * move + atkLean - 0.42 * hurt);
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 5.2), sC * 0.10 * move + atkTwist + sin(t * 48.0 + phase) * 0.18 * hurt);
                }
            }
            if (isAtk) {
                if (isMage) { p.z += 1.35 * (wind * 0.7 + strike); }
                else if (isRanger) { p.z += 0.35 * strike; }
                else { p.z += 0.82 * atkEnv; }
            }
            if (hurt > 0.01) { p.y += hurt * 0.85; }
        }
    } else if (mode > 2.5 && mode < 3.5) {
        // Mode 3: Rigid-Bone Articulated Heavy Biped Boss — 4 Weapon Attack Styles by speed!
        //   <= 2.0: Twin-Branch / Twin-Fist Slam (thornTreant, crystalGolem)
        //   2.0..2.55: Colossal Overhead Cleaver / Club Slam (eclipseBehemoth, caveTroll)
        //   2.55..3.0: Wide Sweeping Battle-Axe Cleave + Bomb Heave (goblinWarlord)
        //   > 3.0: Royal Spore-Scepter Cast Slam (mushroomKing)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotX(p, n, float3(0.0, 0.0, 1.6), 1.38 * drop);
            p.z = max(-0.4, p.z - 0.8 * drop);
        } else {
            bool isTwinSlam = speed <= 2.0;
            bool isTreant = speed <= 1.85;
            bool isBehemoth = speed > 2.0 && speed <= 2.2;
            bool isWideAxeBomb = speed > 2.55 && speed <= 3.0;
            bool isScepterCast = speed > 3.0;
            float cyc = t * (speed > 0.01 ? speed : 2.5) + phase;
            float move = clamp(moveW, 0.0, 1.0);
            float walkCyc = t * (speed > 0.01 ? speed * 2.2 : 5.4) + phase;
            float sW = sin(walkCyc);
            float breathe = sin(cyc) * 0.42;
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.18, a) * (1.0 - smoothstep(0.24, 0.36, a))) : 0.0;
            float slam = isAtk ? (smoothstep(0.24, 0.38, a) * (1.0 - smoothstep(0.44, 0.58, a))) : 0.0;
            float follow = isAtk ? (smoothstep(0.44, 0.56, a) * (1.0 - smoothstep(0.66, 0.96, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;

            if (bone > 0) {
                if (bone == 6 || bone == 7) {
                    float legS = (bone == 6) ? -1.0 : 1.0;
                    float legAng = sW * legS * 0.52 * move;
                    if (isAtk) legAng += legS * (0.16 * wind - 0.24 * slam - 0.14 * follow);
                    voxelRigRotX(p, n, float3(legS * 3.8, 0.0, 6.2), legAng);
                    p.z += max(0.0, -cos(walkCyc) * legS) * 0.35 * move;
                } else if (bone == 5) {
                    float armX = sin(cyc * 0.8) * 0.10 - sW * 0.46 * move;
                    float armZ = 0.0;
                    if (isAtk) {
                        if (isTwinSlam) {
                            // Hanging fists/branches: -2.55 raises HIGH overhead -> -0.82 slams down forward!
                            armX += -2.55 * wind - 0.82 * slam - 0.48 * follow;
                            armZ += 0.18 * wind - 0.14 * slam;
                        } else if (isWideAxeBomb) {
                            // Upright double-bladed axe: cock high back -> sweeping diagonal cleave forward
                            armX += -0.86 * wind + 1.04 * slam + 1.26 * follow;
                            armZ += 0.48 * wind - 0.68 * slam - 0.34 * follow;
                        } else if (isScepterCast) {
                            // Upright royal scepter: raise overhead -> thrust forward to cast
                            armX += -0.80 * wind + 0.96 * slam + 0.55 * follow;
                        } else {
                            // Upright colossal cleaver / spiked club: heroic overhead cock -> heavy vertical slam
                            armX += -0.92 * wind + 1.06 * slam + 1.30 * follow;
                        }
                    }
                    voxelRigRotX(p, n, float3(6.8, -0.2, 14.8), armX - 0.30 * hurt);
                    voxelRigRotZ(p, n, float3(6.8, -0.2, 14.8), armZ);
                } else if (bone == 4) {
                    float armX = -sin(cyc * 0.8) * 0.09 + sW * 0.42 * move;
                    float armZ = 0.0;
                    if (isAtk) {
                        if (isTwinSlam) {
                            // Twin-fist / twin-branch slam: raise BOTH arms high overhead!
                            armX += -2.55 * wind - 0.82 * slam - 0.48 * follow;
                            armZ += -0.18 * wind + 0.14 * slam;
                        } else if (isWideAxeBomb) {
                            // Heaves lit iron bomb overhead -> hurls forward
                            armX += -1.45 * wind - 0.55 * slam - 0.20 * follow;
                        } else if (isScepterCast) {
                            armX += -1.55 * wind - 0.75 * slam - 0.32 * follow;
                            armZ += -0.35 * wind + 0.20 * slam;
                        } else {
                            armX += -0.78 * wind - 0.40 * slam;
                        }
                    }
                    voxelRigRotX(p, n, float3(-6.8, -0.2, 14.8), armX + 0.24 * hurt);
                    voxelRigRotZ(p, n, float3(-6.8, -0.2, 14.8), armZ);
                } else if (bone == 3) {
                    float jawAng = max(0.0, sin(cyc * 0.8)) * 0.12 + 0.42 * wind + 0.28 * slam;
                    voxelRigRotX(p, n, float3(0.0, -2.6, 16.5), jawAng);
                } else if (bone == 2) {
                    if (isScepterCast) {
                        float hr = max(0.0, length(p.xy) - 4.5);
                        p.z += sin(t * 3.2 - hr * 0.45 + phase) * 0.22 * clamp(hr / 8.0, 0.0, 1.0);
                    }
                    float headAng = -0.18 * wind + 0.22 * slam - 0.26 * hurt + sin(cyc * 0.7) * 0.06;
                    voxelRigRotX(p, n, float3(0.0, -1.0, 17.0), headAng);
                    voxelRigRotZ(p, n, float3(0.0, -1.0, 17.0), sin(t * 44.0 + phase) * 0.14 * hurt);
                } else if (bone == 13) {
                    float capeAng = 0.12 + 0.28 * move + 0.32 * wind + 0.14 * slam + sin(t * 4.2 + phase) * 0.08;
                    if (isTreant) {
                        float dw = max(0.0, 17.6 - p.z);
                        float w2 = clamp(dw / 8.0, 0.0, 1.25);
                        w2 *= w2;
                        p.x += sin(t * 2.5 - dw * 0.45 + p.y * 0.35 + phase) * 0.95 * w2;
                        p.y += cos(t * 2.1 - dw * 0.40 + p.x * 0.30 + phase) * 0.72 * w2;
                    } else if (isWideAxeBomb) {
                        if (p.z > 18.8) {
                            float df = max(0.0, abs(p.x) - 7.0);
                            if (df > 0.01) {
                                float fw = clamp(df / 6.0, 0.0, 1.3);
                                float fw2 = fw * fw;
                                float fl = sin(t * 7.2 - df * 0.85 + p.z * 0.25 + phase) * 0.72 + sin(t * 11.4 - df * 1.4 + phase) * 0.28;
                                p.y += fl * 1.65 * fw2;
                                p.z += sin(t * 5.2 - df * 0.65 + phase) * 0.45 * fw2;
                            }
                        } else {
                            voxelRigRotX(p, n, float3(0.0, 3.6, 16.5), capeAng);
                            voxelApplyClothWave(p, n, max(0.0, 16.5 - p.z), 13.5, t, phase, 1.05 + 0.75 * move + 0.85 * wind, 4.8, 0.34, 0.25);
                        }
                    } else {
                        voxelRigRotX(p, n, float3(0.0, 3.6, 16.5), capeAng);
                        voxelApplyClothWave(p, n, max(0.0, 16.5 - p.z), 14.0, t, phase, 1.15 + 0.85 * move + 0.90 * wind, 4.4, 0.32, 0.28);
                    }
                } else if (bone == 14) {
                    if (isBehemoth) {
                        voxelRigRotY(p, n, float3(0.0, 5.0, 20.0), t * 0.72 + phase + 0.55 * wind);
                        p.y += sin(t * 2.4 + phase) * 0.24;
                    } else if (isTwinSlam && !isTreant) {
                        p.z += sin(t * 3.4 + p.x * 0.32 + phase) * 0.40 + 0.55 * wind;
                    } else {
                        p.z += sin(t * 3.8 + phase) * 0.22 + 0.35 * wind;
                    }
                }

                if (bone == 1 || bone == 2 || bone == 3 || bone == 4 || bone == 5 || bone == 13 || bone == 14) {
                    p.z += breathe * 0.35;
                    float leanX = 0.12 * move - (isTwinSlam ? 0.20 : 0.18) * wind + (isTwinSlam ? 0.30 : 0.26) * slam + 0.18 * follow - 0.32 * hurt;
                    float twistZ = sin(cyc * 0.5) * 0.05 + sW * 0.08 * move;
                    if (isAtk) {
                        if (isWideAxeBomb) { twistZ += 0.44 * wind - 0.62 * slam - 0.28 * follow; }
                        else if (isTwinSlam) { twistZ += 0.0; }
                        else { twistZ += 0.30 * wind - 0.44 * slam - 0.18 * follow; }
                    }
                    voxelRigRotX(p, n, float3(0.0, 0.0, 6.4), leanX);
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 6.4), twistZ + sin(t * 50.0 + phase) * 0.16 * hurt);
                }
            }
            p.z += abs(sW) * 0.32 * move + (isScepterCast ? 0.90 : 1.25) * wind - 0.55 * slam;
            p.y += -1.8 * slam + 1.25 * hurt;
        }
    } else if (mode > 3.5 && mode < 4.5) {
        // Mode 4: Rigid-Bone Articulated Quadruped Predator (wolf, frostAlphaWolf, emberLizard, front +Y)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotY(p, n, float3(0.0, 0.0, 2.0), 1.42 * drop);
            p.z = max(-0.2, p.z - 0.5 * drop);
        } else {
            float gallopSpd = speed > 0.01 ? speed : 10.0;
            float move = clamp(moveW, 0.0, 1.0);
            float cyc = t * gallopSpd + phase;
            float sC = sin(cyc);
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.32, a) * (1.0 - smoothstep(0.32, 0.46, a))) : 0.0;
            float bite = isAtk ? (smoothstep(0.32, 0.50, a) * (1.0 - smoothstep(0.66, 1.0, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;
            bool isLizard = (speed >= 10.0 && speed <= 10.35);

            if (bone > 0) {
                float flY = isLizard ? 2.4 : 3.2;
                float hlY = isLizard ? -2.2 : -2.8;
                float legZ = isLizard ? 2.8 : 5.4;
                if (bone == 6) {
                    // Front-left leg
                    float ang = sC * 0.68 * move - 0.72 * bite + 0.25 * wind;
                    voxelRigRotX(p, n, float3(-2.0, flY, legZ), ang);
                } else if (bone == 7) {
                    // Front-right leg
                    float ang = -sC * 0.68 * move - 0.56 * bite + 0.30 * wind;
                    voxelRigRotX(p, n, float3(2.0, flY, legZ), ang);
                } else if (bone == 8) {
                    // Hind-left leg (diagonal gait paired with front-right)
                    float ang = -sC * 0.68 * move + 0.35 * bite;
                    voxelRigRotX(p, n, float3(-2.0, hlY, legZ), ang);
                } else if (bone == 9) {
                    // Hind-right leg (diagonal gait paired with front-left)
                    float ang = sC * 0.68 * move + 0.35 * bite;
                    voxelRigRotX(p, n, float3(2.0, hlY, legZ), ang);
                } else if (bone == 3) {
                    // Snapping lower jaw (front +Y: positive rotX swings front DOWN open!)
                    float jawOpen = max(0.0, sin(t * 2.8 + phase)) * 0.14 + 0.52 * wind + 0.18 * bite;
                    float jawY = isLizard ? 4.4 : 5.2;
                    float jawZ = isLizard ? 4.4 : 8.2;
                    voxelRigRotX(p, n, float3(0.0, jawY, jawZ), jawOpen);
                } else if (bone == 12) {
                    // Whipping tail (-Y) with progressive traveling wave
                    float dt = max(0.0, -p.y - 4.2);
                    float tw = clamp(dt / 8.5, 0.0, 1.3);
                    p.x += sin(t * 6.8 - dt * 0.48 + phase) * (0.85 + 0.65 * move) * tw * tw;
                    p.z += cos(t * 5.2 - dt * 0.35 + phase) * 0.30 * tw * tw;
                    voxelRigRotZ(p, n, float3(0.0, isLizard ? -3.0 : -4.2, isLizard ? 3.8 : 6.2), sin(t * 7.2 + phase) * (0.28 + 0.24 * move + 0.35 * bite));
                    voxelRigRotX(p, n, float3(0.0, isLizard ? -3.0 : -4.2, isLizard ? 3.8 : 6.2), 0.16 * wind - 0.18 * bite);
                }
                if (bone == 2 || bone == 3) {
                    float hY = isLizard ? 3.4 : 3.8;
                    float hZ = isLizard ? 4.6 : 7.6;
                    voxelRigRotX(p, n, float3(0.0, hY, hZ), -0.30 * wind + 0.42 * bite - 0.35 * hurt + sin(t * 2.6 + phase) * 0.06);
                }
                if (bone == 1 || bone == 2 || bone == 3 || bone == 12) {
                    p.z += sin(t * 3.0 + phase) * 0.22 + abs(sC) * 0.52 * move + 0.75 * wind - 0.35 * bite;
                    voxelRigRotX(p, n, float3(0.0, 0.0, legZ), -0.22 * wind + 0.28 * bite - 0.28 * hurt);
                }
                p.y += bite * 1.45 - hurt * 0.85;
            } else {
                p.z += abs(sC) * 0.52 * move;
            }
        }
    } else if (mode > 4.5 && mode < 5.5) {
        // Mode 5: Bunny Hop + Ear Twitch (7x9x9, origin (-3.5,-4.5,0), front +Y)
        float cyc = t * (speed > 0.01 ? speed : 5.2) + phase;
        float hop = abs(sin(cyc));
        float stretch = 1.0 + (hop - 0.35) * 0.28;
        float invXY = rsqrt(max(0.65, stretch));
        p.x *= invXY;
        p.y *= invXY;
        p.z *= stretch;
        p.z += hop * 0.55;
        if (p.z > 5.4) {
            float earTilt = -0.24 * hop + sin(t * 13.0 + phase) * 0.12;
            p = voxelRotX(p, float3(0.0, 1.5, 5.4), earTilt);
        }
        p = voxelRotX(p, float3(0.0, 0.0, 2.0), (hop - 0.4) * 0.22);
    } else if (mode > 5.5 && mode < 6.5) {
        // Mode 6: Sheep Grazing (9x12x9, origin (-4.5,-5.5,0), front +Y)
        float gCyc = t * (speed > 0.01 ? speed : 1.05) + phase;
        float grazeDip = smoothstep(-0.15, 0.72, sin(gCyc));
        float chew = grazeDip * sin(t * 14.0 + phase) * 0.20;
        if (p.z < 2.8) {
            float fb = p.y >= 0.0 ? 1.0 : -1.0;
            p = voxelRotX(p, float3(0.0, fb * 2.5, 2.8), sin(t * 2.8 + phase) * fb * 0.16 * (1.0 - grazeDip * 0.6));
        } else if (p.y > 2.0) {
            p = voxelRotX(p, float3(0.0, 2.6, 5.2), grazeDip * 0.62 + chew * 0.18);
            p.z += chew * 0.28;
        } else {
            p.z += sin(t * 2.2 + phase) * 0.12;
        }
    } else if (mode > 6.5 && mode < 7.5) {
        // Mode 7: Squash & Stretch Bounce (Slime / Hop Shroom)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            float sz = mix(1.0, 0.24, drop);
            float sxy = mix(1.0, 1.55, drop);
            p.x *= sxy; p.y *= sxy; p.z *= sz;
        } else {
            float cyc = t * (speed > 0.01 ? speed : 4.8) + phase;
            float s = sin(cyc);
            float atk = (act > 0.01 && act <= 1.2) ? sin(clamp(act, 0.0, 1.0) * 3.14159265) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;
            float sz = clamp(1.0 + s * 0.20 + atk * 0.24 - hurt * 0.26, 0.72, 1.34);
            float sxy = rsqrt(sz);
            p.x *= sxy;
            p.y *= sxy;
            p.z *= sz;
            p.z += max(0.0, s) * 0.95 + atk * 0.85;
            p = voxelRotX(p, float3(0.0, 0.0, 2.0), -atk * 0.35 + hurt * 0.35);
        }
    } else if (mode > 7.5 && mode < 8.5) {
        // Mode 8: Duck Swim Bob + Tail Wag + Head Dip (7x10x8, origin (-3.5,-4.5,0), front +Y)
        float rock = sin(t * 2.8 + phase) * 0.09;
        p = voxelRotX(p, float3(0.0, 0.0, 1.2), rock);
        p.z += sin(t * 3.2 + phase) * 0.14;
        if (p.y < -2.0 && p.z > 1.0) {
            p.x += sin(t * 8.2 + phase) * 0.55;
        }
        float dip = smoothstep(0.55, 0.98, sin(t * 0.9 + phase * 1.3));
        if (p.y > 0.6 && p.z > 2.5) {
            p = voxelRotX(p, float3(0.0, 0.8, 3.0), dip * 0.52);
        }
    } else if (mode > 8.5 && mode < 9.5) {
        // Mode 9: Waving Battle Banner Cloth (flagpole at x <= 0.4, cloth extends to +X)
        if (p.x > 0.4) {
            float d = (p.x - 0.4);
            float flutter = (sin(t * 4.8 + phase - d * 0.72) * 0.20 + sin(t * 8.3 + phase * 1.4 - d * 1.2 + p.z * 0.28) * 0.09) * d;
            p.y += flutter;
            p.z += sin(t * 3.6 + phase - d * 0.55) * 0.055 * d;
        }
    } else if (mode > 9.5 && mode < 10.5) {
        // Mode 10: Rigid-Bone Four-Legged Winged Ancient Dragon (ruinDragon, front -Y)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotX(p, n, float3(0.0, 0.0, 2.2), 1.35 * drop);
            p.z = max(-0.4, p.z - 0.9 * drop);
        } else {
            float cyc = t * (speed > 0.01 ? speed : 3.2) + phase;
            float move = clamp(moveW, 0.0, 1.0);
            float walkCyc = t * 5.8 + phase;
            float sW = sin(walkCyc);
            float breathe = sin(cyc * 0.85) * 0.36;
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.38, a) * (1.0 - smoothstep(0.38, 0.52, a))) : 0.0;
            float slam = isAtk ? (smoothstep(0.38, 0.56, a) * (1.0 - smoothstep(0.75, 1.0, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;

            if (bone > 0) {
                // Four articulated legs (prowl diagonal gait; forelegs rear & slash on attack!)
                if (bone == 6) {
                    float legAng = sW * 0.45 * move - 0.72 * wind + 0.32 * slam;
                    voxelRigRotX(p, n, float3(-5.2, -5.2, 7.6), legAng);
                } else if (bone == 7) {
                    float legAng = -sW * 0.45 * move - 0.62 * wind + 0.38 * slam;
                    voxelRigRotX(p, n, float3(5.2, -5.2, 7.6), legAng);
                } else if (bone == 8) {
                    float legAng = -sW * 0.45 * move + 0.14 * wind;
                    voxelRigRotX(p, n, float3(-5.4, 3.8, 7.4), legAng);
                } else if (bone == 9) {
                    float legAng = sW * 0.45 * move + 0.14 * wind;
                    voxelRigRotX(p, n, float3(5.4, 3.8, 7.4), legAng);
                } else if (bone == 10 || bone == 11) {
                    // 100% rigid bat wings rotating cleanly around shoulder socket with phase-lagged wingtip flex!
                    float sx = (bone == 11) ? 1.0 : -1.0;
                    float wTip = smoothstep(5.5, 16.5, abs(p.x));
                    float lagFlap = sin(cyc * 1.45 - 0.58) * 0.24 * wTip;
                    float wingFlap = sin(cyc * 1.45) * 0.36 + 0.76 * wind - 0.44 * slam + lagFlap;
                    float wingSweep = sin(cyc * 1.45) * 0.10 - 0.22 * wind + 0.18 * slam;
                    voxelRigRotY(p, n, float3(sx * 4.4, -0.8, 12.0), -sx * wingFlap);
                    voxelRigRotZ(p, n, float3(sx * 4.4, -0.8, 12.0), sx * wingSweep);
                } else if (bone == 3) {
                    // Separate fiery lower jaw (front -Y: negative rotX swings jaw DOWN open!)
                    float jawOpen = -(max(0.0, sin(cyc * 0.9)) * 0.16 + 0.56 * wind + 0.44 * slam);
                    voxelRigRotX(p, n, float3(0.0, -9.2, 16.2), jawOpen);
                } else if (bone == 12) {
                    // Long sinuous spiked dragon tail whips side-to-side with progressive S-wave!
                    float dt = max(0.0, length(p.yz - float2(6.0, 7.6)));
                    float tw = clamp(dt / 15.0, 0.0, 1.3);
                    p.x += sin(t * 4.6 - dt * 0.38 + phase) * (1.35 + 1.15 * slam) * tw * tw;
                    p.z += cos(t * 3.4 - dt * 0.30 + phase) * 0.45 * tw * tw;
                    float whip = sin(t * 3.8 + phase) * (0.28 + 0.26 * move + 0.42 * slam);
                    voxelRigRotZ(p, n, float3(0.0, 6.0, 7.6), whip);
                    voxelRigRotX(p, n, float3(0.0, 6.0, 7.6), 0.12 * sin(t * 2.2 + phase) + 0.22 * wind);
                }

                // Neck + head + jaw hierarchy
                if (bone == 2 || bone == 3) {
                    float neckAng = -0.36 * wind + 0.34 * slam - 0.34 * hurt + sin(cyc * 0.8) * 0.08;
                    voxelRigRotX(p, n, float3(0.0, -5.0, 12.2), neckAng);
                    voxelRigRotZ(p, n, float3(0.0, -5.0, 12.2), sin(t * 42.0 + phase) * 0.16 * hurt);
                }
                // Upper torso hierarchy rears up on hind haunches during fire-breath roar!
                if (bone == 1 || bone == 2 || bone == 3 || bone == 10 || bone == 11 || bone == 12 || bone == 6 || bone == 7) {
                    p.z += breathe * 0.7 + abs(sW) * 0.32 * move;
                    if (bone != 6 && bone != 7) {
                        voxelRigRotX(p, n, float3(0.0, 3.6, 7.6), -0.32 * wind + 0.28 * slam - 0.24 * hurt);
                    }
                }
                p.y += -1.35 * slam + 1.05 * hurt;
            }
        }
    } else if (mode > 10.5 && mode < 11.5) {
        // Mode 11: Rigid-Bone Articulated Biped Mobs — 5 Distinct Weapon Attack Styles by speed!
        //   <= 6.8: Twin-Fist Ground Pound (stoneGuardian)
        //   6.8..8.2: Ritual Totem-Staff Cast (goblinShaman)
        //   8.2..10.0: Shield-Guard Greatsword Cleave (runeKnight)
        //   10.0..11.7: Low Agile Dual-Dagger Combo (acornBandit)
        //   > 11.7: Side-Stance Recurve Bow Draw & Loose (goblinArcher)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotX(p, n, float3(0.0, 0.0, 1.2), 1.40 * drop);
            p.z = max(-0.2, p.z - 0.4 * drop);
        } else {
            bool isTwinFist = speed <= 6.8;
            bool isStaffCast = speed > 6.8 && speed <= 8.2;
            bool isDualDagger = speed > 10.0 && speed <= 11.7;
            bool isBow = speed > 11.7;

            float move = clamp(moveW, 0.0, 1.0);
            float walkSpd = speed > 0.01 ? speed : 9.0;
            float cyc = t * walkSpd + phase;
            float sC = sin(cyc);
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.18, a) * (1.0 - smoothstep(0.24, 0.36, a))) : 0.0;
            float strike = isAtk ? (smoothstep(0.24, 0.38, a) * (1.0 - smoothstep(0.44, 0.58, a))) : 0.0;
            float follow = isAtk ? (smoothstep(0.44, 0.56, a) * (1.0 - smoothstep(0.66, 0.96, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;

            if (bone > 0) {
                if (bone == 6 || bone == 7) {
                    float legS = (bone == 6) ? -1.0 : 1.0;
                    float legAng = sC * legS * 0.64 * move + legS * (0.18 * wind - 0.28 * strike - 0.14 * follow);
                    voxelRigRotX(p, n, float3(legS * 1.6, 0.0, 4.2), legAng);
                } else if (bone == 5) {
                    float rx = -sC * 0.56 * move + sin(t * 2.6 + phase) * 0.08;
                    float rz = 0.0;
                    if (isAtk) {
                        if (isTwinFist) {
                            // Hanging stone fists: raise HIGH overhead (-2.50) -> slam forward-down (-0.82)!
                            rx += -2.50 * wind - 0.82 * strike - 0.46 * follow;
                        } else if (isStaffCast) {
                            // Upright totem-staff: cock high overhead -> thrust orb forward
                            rx += -0.80 * wind + 0.94 * strike + 0.48 * follow;
                        } else if (isDualDagger) {
                            // Upright kukri: diagonal cock -> rapid cross-slash forward
                            rx += -0.78 * wind + 1.02 * strike + 1.16 * follow;
                            rz += 0.42 * wind - 0.62 * strike - 0.28 * follow;
                        } else if (isBow) {
                            // Upright recurve bow aimed straight forward (-Y)
                            rx += -0.20 * wind - 0.12 * strike + 0.10 * follow;
                            rz += 0.38 * (wind + strike) + 0.16 * follow;
                        } else {
                            // Rune Knight upright greatsword: heroic overhead cock -> heavy forward cleave
                            rx += -0.90 * wind + 1.06 * strike + 1.28 * follow;
                            rz += 0.26 * wind - 0.42 * strike - 0.22 * follow;
                        }
                    }
                    voxelRigRotX(p, n, float3(3.8, -0.2, 9.2), rx - 0.28 * hurt);
                    voxelRigRotZ(p, n, float3(3.8, -0.2, 9.2), rz);
                } else if (bone == 4) {
                    float lx = sC * 0.46 * move - 0.16;
                    float lz = 0.0;
                    if (isAtk) {
                        if (isTwinFist) {
                            lx += -2.50 * wind - 0.82 * strike - 0.46 * follow;
                        } else if (isStaffCast) {
                            lx += -1.45 * wind - 0.72 * strike - 0.28 * follow;
                            lz += -0.28 * wind;
                        } else if (isDualDagger) {
                            // Upright offhand parrying dagger: staggered cross-slash follow-up!
                            lx += 0.25 * wind + 0.98 * strike + 0.42 * follow;
                            lz += -0.35 * wind + 0.58 * strike;
                        } else if (isBow) {
                            lx += -1.20 * wind - 0.42 * strike + 0.12 * follow;
                            lz += -0.62 * wind + 0.25 * strike;
                        } else {
                            // Rune Knight kite-shield brace forward
                            lx += -0.78 * (wind + strike) - 0.35 * follow;
                            lz += 0.36 * (wind + strike);
                        }
                    }
                    voxelRigRotX(p, n, float3(-3.8, -0.2, 9.0), lx + 0.26 * hurt);
                    voxelRigRotZ(p, n, float3(-3.8, -0.2, 9.0), lz);
                } else if (bone == 2) {
                    float headZ = isAtk && isBow ? 0.48 * (wind + strike) : 0.0;
                    voxelRigRotX(p, n, float3(0.0, 0.0, 11.0), -0.14 * wind + 0.18 * strike - 0.26 * hurt);
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 11.0), headZ);
                } else if (bone == 13) {
                    float capeAng = 0.16 + 0.36 * move + 0.28 * wind + 0.18 * strike + sin(t * 5.2 + phase) * 0.08;
                    voxelRigRotX(p, n, float3(0.0, 2.2, 9.6), capeAng);
                    voxelApplyClothWave(p, n, max(0.0, 9.6 - p.z), 8.2, t, phase, 0.85 + 0.70 * move + 0.85 * strike, 5.2, 0.42, 0.26);
                } else if (bone == 12) {
                    float dt = max(0.0, p.y - 2.2);
                    float tw = clamp(dt / 5.5, 0.0, 1.3);
                    p.x += sin(t * 7.4 - dt * 0.65 + phase) * (0.95 + 0.55 * move) * tw * tw;
                    voxelRigRotX(p, n, float3(0.0, 2.2, 4.6), 0.14 + sin(t * 4.8 + phase) * 0.12);
                }

                if (bone == 1 || bone == 2 || bone == 4 || bone == 5 || bone == 12 || bone == 13) {
                    p.z += sin(t * 3.0 + phase) * 0.12;
                    float lean = 0.16 * move - (isTwinFist ? 0.18 : 0.16) * wind + (isBow ? -0.12 : (isDualDagger ? 0.30 : 0.24)) * strike + 0.14 * follow - 0.34 * hurt;
                    float twist = sC * 0.10 * move;
                    if (isAtk) {
                        if (isBow) { twist += -0.54 * (wind + strike * 0.85) - 0.20 * follow; }
                        else if (isTwinFist) { twist += 0.0; }
                        else { twist += 0.36 * wind - 0.54 * strike - 0.22 * follow; }
                    }
                    voxelRigRotX(p, n, float3(0.0, 0.0, 4.4), lean);
                    voxelRigRotZ(p, n, float3(0.0, 0.0, 4.4), twist + sin(t * 48.0 + phase) * 0.18 * hurt);
                }
            }
            float floatZ = isStaffCast && isAtk ? 0.75 * wind : 0.0;
            p.z += abs(sC) * 0.28 * move + 0.30 * wind + floatZ;
        }
    } else if (mode > 11.5 && mode < 12.5) {
        // Mode 12: Rigid-Bone Winged Predator & Hornet (frostPhoenix, shadowOwl, stingWasp, front -Y)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotX(p, n, float3(0.0, 0.0, 2.0), 1.38 * drop);
            p.z = max(-0.2, p.z - 0.8 * drop);
        } else {
            bool isPhoenix = speed <= 5.0;
            bool isWasp = speed > 12.0;
            float flapSpd = speed > 0.01 ? speed : 8.5;
            float move = clamp(moveW, 0.0, 1.0);
            float cyc = t * flapSpd + phase;
            float wave = sin(cyc);
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.34, a) * (1.0 - smoothstep(0.34, 0.48, a))) : 0.0;
            float strike = isAtk ? (smoothstep(0.34, 0.52, a) * (1.0 - smoothstep(0.70, 1.0, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;

            float3 wPivot = isPhoenix ? float3(4.0, 0.6, 14.5) : (isWasp ? float3(2.2, -1.2, 6.8) : float3(2.6, 0.2, 7.6));
            float3 hPivot = isPhoenix ? float3(0.0, -3.2, 16.5) : (isWasp ? float3(0.0, -3.0, 5.2) : float3(0.0, -0.4, 8.8));
            float3 tPivot = isPhoenix ? float3(0.0, 3.8, 10.5) : (isWasp ? float3(0.0, 1.4, 4.8) : float3(0.0, 2.2, 4.2));
            float3 lPivot = isPhoenix ? float3(2.0, 0.5, 10.0) : (isWasp ? float3(1.4, -0.6, 4.2) : float3(1.2, -0.4, 3.4));

            if (bone == 10 || bone == 11) {
                float sx = (bone == 11) ? 1.0 : -1.0;
                float flapAmp = isWasp ? 0.82 : (isPhoenix ? 0.54 : 0.58);
                float tipStart = isPhoenix ? 5.5 : 3.2;
                float tipEnd = isPhoenix ? 16.8 : 10.2;
                float wTip = isWasp ? 0.0 : smoothstep(tipStart, tipEnd, abs(p.x));
                float lagAng = sin(cyc - 0.62) * (isPhoenix ? 0.26 : 0.20) * wTip;
                float wingAng = wave * flapAmp * (0.78 + 0.22 * move) + lagAng + 0.64 * wind - 0.52 * strike;
                voxelRigRotY(p, n, float3(sx * wPivot.x, wPivot.y, wPivot.z), -sx * wingAng);
                voxelRigRotX(p, n, float3(sx * wPivot.x, wPivot.y, wPivot.z), wave * 0.08 + 0.14 * strike);
            } else if (bone == 12) {
                // Phoenix silk-ribbon aurora streamer wave down all 5 long tail plumes!
                if (isPhoenix) {
                    float dt = max(0.0, p.y - tPivot.y);
                    float tw = clamp(dt / 14.5, 0.0, 1.35);
                    float tw2 = tw * tw;
                    p.z += (sin(t * 4.4 - dt * 0.42 + p.x * 0.28 + phase) * 1.45 + sin(t * 7.2 - dt * 0.72 + phase) * 0.42) * tw2;
                    p.x += sin(t * 2.9 - dt * 0.34 + phase * 1.3) * 0.85 * tw2;
                }
                float stab = isWasp ? (-0.92 * strike + 0.48 * wind + sin(cyc * 0.25) * 0.10) : (isPhoenix ? (-wave * 0.18 + 0.26 * wind - 0.22 * strike) : (-wave * 0.14 + 0.25 * wind - 0.22 * strike));
                voxelRigRotX(p, n, tPivot, stab);
            } else if (bone == 6 || bone == 7) {
                float sx = (bone == 7) ? 1.0 : -1.0;
                float rake = 0.26 * move - 0.85 * strike + 0.22 * wind + sin(t * 4.0 + phase) * 0.08 * sx;
                voxelRigRotX(p, n, float3(sx * lPivot.x, lPivot.y, lPivot.z), rake);
            } else if (bone == 2) {
                if (isPhoenix && p.z > 23.0 && p.y > -5.5) {
                    float dc = max(0.0, p.y + 5.5) + max(0.0, p.z - 23.5) * 0.4;
                    float cw = clamp(dc / 10.5, 0.0, 1.3);
                    float cw2 = cw * cw;
                    p.x += sin(t * 5.0 - dc * 0.48 + phase) * 0.72 * cw2;
                    p.z += cos(t * 4.2 - dc * 0.40 + phase) * 0.45 * cw2;
                }
                voxelRigRotX(p, n, hPivot, -0.26 * wind + 0.34 * strike - 0.30 * hurt);
            }

            // Whole-body soaring hover & dive lunge
            p.z += -wave * (isPhoenix ? 0.65 : 0.32) + (isWasp ? 0.0 : 0.55) * wind - 0.35 * strike;
            voxelRigRotX(p, n, float3(0.0, 0.0, wPivot.z), 0.14 * move - 0.22 * wind + 0.36 * strike - 0.36 * hurt);
            p.y += -1.35 * strike + 1.0 * hurt;
        }
    } else if (mode > 12.5 && mode < 13.5) {
        // Mode 13: Rigid-Bone Pincer / Vine-Whip Creature (bubbleCrab, brambleSprite, front -Y)
        if (act > 1.5) {
            float drop = clamp((act - 1.5) * 2.0, 0.0, 1.0);
            voxelRigRotX(p, n, float3(0.0, 0.0, 1.5), 1.45 * drop);
            p.z = max(-0.2, p.z - 0.3 * drop);
        } else {
            float move = clamp(moveW, 0.0, 1.0);
            float cyc = t * (speed > 0.01 ? speed : 5.2) + phase;
            float sC = sin(cyc);
            bool isAtk = (act > 0.01 && act <= 1.2);
            float a = clamp(act, 0.0, 1.0);
            float wind = isAtk ? (smoothstep(0.0, 0.34, a) * (1.0 - smoothstep(0.34, 0.48, a))) : 0.0;
            float snap = isAtk ? (smoothstep(0.32, 0.50, a) * (1.0 - smoothstep(0.68, 1.0, a))) : 0.0;
            float hurt = act < -0.01 ? clamp(-act, 0.0, 1.0) : 0.0;

            if (bone == 4 || bone == 5) {
                // Independent fierce claw snaps / whip-vine lashes!
                float sx = (bone == 5) ? 1.0 : -1.0;
                float armIdle = sin(t * 2.8 + phase + sx * 0.9) * 0.14;
                voxelRigRotX(p, n, float3(sx * 3.8, -1.8, 3.8), armIdle - 1.15 * wind - 0.38 * snap + 0.25 * hurt);
                voxelRigRotZ(p, n, float3(sx * 3.8, -1.8, 3.8), sx * (0.45 * wind - 0.62 * snap));
            } else if (bone == 6 || bone == 7 || bone == 8 || bone == 9) {
                float sx = (bone == 7 || bone == 9) ? 1.0 : -1.0;
                float fb = (bone == 6 || bone == 7) ? 1.0 : -1.0;
                voxelRigRotX(p, n, float3(sx * 3.2, fb * 1.4, 3.0), sC * sx * fb * (0.28 + 0.44 * move));
            } else if (bone == 14) {
                // Floating bubbles / rosebud crown bob smoothly
                p.z += sin(t * 3.2 + phase) * 0.45;
                p.x += cos(t * 2.1 + phase) * 0.22;
            } else if (bone == 2) {
                voxelRigRotX(p, n, float3(0.0, -2.0, 5.5), sin(t * 4.0 + phase) * 0.10 - 0.25 * hurt);
            }
            p.z += abs(sC) * 0.28 * move + 0.45 * wind;
            p.y += -0.95 * snap + 0.8 * hurt;
        }
    }

    if (matID > 0.5 && matID < 1.5 && bone == 0 && v.uvExtra.z > 0.01 && mode < 0.5) {
        // Gentle breeze sway on static foliage voxels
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
}

// MARK: - Directional Shadow Depth Pass

vertex float4 voxelShadowVertex(
    uint id [[vertex_id]],
    device const VoxelVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]]
) {
    VoxelVertexIn v = verts[id];
    VoxelDrawUniforms drawCopy = draw;
    float3 localPos, localNormal;
    voxelApplyLocalMotion(v, frame, drawCopy, localPos, localNormal);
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
    VoxelDrawUniforms drawCopy = draw;
    float3 localPos, localNormal;
    voxelApplyLocalMotion(v, frame, drawCopy, localPos, localNormal);
    float4 worldPos = draw.model * float4(localPos, 1.0);
    float3 n = normalize((draw.normalMatrix * float4(localNormal, 0.0)).xyz);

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
    out.boneID = (draw.animParams.x >= 1.5) ? v.uvExtra.z : 0.0;
    out.instanceID = 0;
    return out;
}

// Hardware-instanced shadow & main entry points (collapses hundreds of static props into ~20 draw calls!)
vertex float4 voxelShadowInstancedVertex(
    uint id [[vertex_id]],
    uint iid [[instance_id]],
    device const VoxelVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    device const VoxelDrawUniforms *draws [[buffer(2)]]
) {
    VoxelVertexIn v = verts[id];
    VoxelDrawUniforms draw = draws[iid];
    float3 localPos, localNormal;
    voxelApplyLocalMotion(v, frame, draw, localPos, localNormal);
    float4 worldPos = draw.model * float4(localPos, 1.0);
    return frame.lightViewProj * worldPos;
}

vertex VoxelRaster voxelMainInstancedVertex(
    uint id [[vertex_id]],
    uint iid [[instance_id]],
    device const VoxelVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    device const VoxelDrawUniforms *draws [[buffer(2)]]
) {
    VoxelVertexIn v = verts[id];
    VoxelDrawUniforms draw = draws[iid];
    float3 localPos, localNormal;
    voxelApplyLocalMotion(v, frame, draw, localPos, localNormal);
    float4 worldPos = draw.model * float4(localPos, 1.0);
    float3 n = normalize((draw.normalMatrix * float4(localNormal, 0.0)).xyz);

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
    out.boneID = (draw.animParams.x >= 1.5) ? v.uvExtra.z : 0.0;
    out.instanceID = iid;
    return out;
}

// Precomputed 8-tap rotated Vogel-disk soft penumbra shadow PCF (zero sin/cos/sqrt inside loop!)
constant float2 kVoxelVogel8[8] = {
    float2( 0.2500,  0.0000),
    float2(-0.3192,  0.2928),
    float2( 0.0487, -0.5569),
    float2( 0.4366,  0.4969),
    float2(-0.7495, -0.0564),
    float2( 0.5621, -0.6095),
    float2(-0.0721,  0.8992),
    float2(-0.6251, -0.7445)
};

constant float2 kVoxelVogel4[4] = {
    float2( 0.3536,  0.0000),
    float2(-0.4514,  0.4140),
    float2( 0.0689, -0.7875),
    float2( 0.6174,  0.7027)
};

static float voxelShadowVisibility(
    float3 worldPos,
    float3 worldNormal,
    float2 fragPos,
    constant VoxelFrameUniforms &frame,
    depth2d<float> shadowMap
) {
    if (frame.options.x < 0.5) return 1.0;
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float rawNdl = dot(worldNormal, sunDir);
    if (rawNdl < -0.18) return 0.0;
    float ndl = max(rawNdl, 0.0);
    float3 biasedPos = worldPos + worldNormal * mix(0.11, 0.04, ndl);
    float4 clip = frame.lightViewProj * float4(biasedPos, 1.0);
    float3 p = clip.xyz / max(clip.w, 1e-5);
    float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    if (any(uv < 0.002) || any(uv > 0.998) || p.z < 0.0 || p.z > 1.0) return 1.0;

    constexpr sampler comparison(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float radius = frame.options.y * 2.65;
    float refDepth = p.z - 0.00055;
    float rot = voxelIGN(fragPos) * 6.2831853;
    float cr = cos(rot), sr = sin(rot);
    float sum = 0.0;
    if (frame.options.x >= 1.5) {
        for (int i = 0; i < 8; i++) {
            float2 d = kVoxelVogel8[i];
            float2 rd = float2(d.x * cr - d.y * sr, d.x * sr + d.y * cr);
            sum += shadowMap.sample_compare(comparison, uv + rd * radius, refDepth);
        }
        return sum * 0.125;
    } else {
        for (int i = 0; i < 4; i++) {
            float2 d = kVoxelVogel4[i];
            float2 rd = float2(d.x * cr - d.y * sr, d.x * sr + d.y * cr);
            sum += shadowMap.sample_compare(comparison, uv + rd * radius, refDepth);
        }
        return sum * 0.25;
    }
}

static float voxelShadowVisibilityFast(
    float3 worldPos,
    float3 worldNormal,
    float2 fragPos,
    constant VoxelFrameUniforms &frame,
    depth2d<float> shadowMap
) {
    if (frame.options.x < 0.5) return 1.0;
    float3 biasedPos = worldPos + worldNormal * 0.08;
    float4 clip = frame.lightViewProj * float4(biasedPos, 1.0);
    float3 p = clip.xyz / max(clip.w, 1e-5);
    float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    if (any(uv < 0.002) || any(uv > 0.998) || p.z < 0.0 || p.z > 1.0) return 1.0;

    constexpr sampler comparison(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    float radius = frame.options.y * 2.4;
    float refDepth = p.z - 0.00055;
    float rot = voxelIGN(fragPos) * 6.2831853;
    float cr = cos(rot), sr = sin(rot);
    float sum = 0.0;
    for (int i = 0; i < 4; i++) {
        float2 d = kVoxelVogel4[i];
        float2 rd = float2(d.x * cr - d.y * sr, d.x * sr + d.y * cr);
        sum += shadowMap.sample_compare(comparison, uv + rd * radius, refDepth);
    }
    return sum * 0.25;
}

static void voxelLightingMood(
    float moodCode,
    float isTerrain,
    thread float3 &sunCol,
    thread float3 &ambLow,
    thread float3 &ambHigh,
    thread float3 &shadowTint,
    thread float3 &rimCol
) {
    // Linear HDR mood palettes matched to VoxelStorybookMetal's sunlit Iryliaworks golden look
    if (moodCode < 1.5) {
        // 1.0 Sunlit Meadow (honey-gold sun, warm sage ground bounce, soft periwinkle-lavender sky shadows!)
        sunCol = float3(1.58, 1.30, 0.88);
        ambLow = isTerrain > 0.5 ? float3(0.19, 0.22, 0.16) : float3(0.20, 0.20, 0.16);
        ambHigh = float3(0.32, 0.40, 0.56);
        shadowTint = float3(0.68, 0.75, 0.96);
        rimCol = float3(1.0, 0.88, 0.62);
    } else if (moodCode < 2.5) {
        // 2.0 Starlit Velvet Night (deep indigo + silver moon + warm lantern contrast)
        sunCol = float3(0.68, 0.76, 1.18);
        ambLow = float3(0.08, 0.09, 0.20);
        ambHigh = float3(0.18, 0.22, 0.42);
        shadowTint = float3(0.56, 0.62, 0.94);
        rimCol = float3(0.74, 0.70, 1.0);
    } else if (moodCode < 3.5) {
        // 3.0 Terracotta & Ember Sanctum (copper-amber sun, velvet plum shadows — NO muddy orange wash!)
        sunCol = float3(1.62, 0.82, 0.44);
        ambLow = float3(0.14, 0.07, 0.09);
        ambHigh = float3(0.24, 0.18, 0.30);
        shadowTint = float3(0.74, 0.52, 0.68);
        rimCol = float3(1.0, 0.56, 0.28);
    } else if (moodCode < 4.5) {
        // 4.0 Serene Glacier-Pearl Frost Sanctum (crisp sunlit ice azure, zero clipping!)
        sunCol = float3(1.18, 1.32, 1.48);
        ambLow = float3(0.14, 0.22, 0.36);
        ambHigh = float3(0.30, 0.42, 0.62);
        shadowTint = float3(0.64, 0.78, 0.98);
        rimCol = float3(0.72, 0.88, 1.0);
    } else if (moodCode < 5.5) {
        // 5.0 French-Impressionist Apricot-Rose Dusk / Autumn Outpost
        sunCol = float3(1.75, 0.92, 0.48);
        ambLow = float3(0.18, 0.13, 0.22);
        ambHigh = float3(0.36, 0.26, 0.42);
        shadowTint = float3(0.72, 0.58, 0.86);
        rimCol = float3(1.0, 0.76, 0.44);
    } else if (moodCode < 6.5) {
        // 6.0 Velvet Astral & Antique Gold
        sunCol = float3(1.12, 0.94, 1.42);
        ambLow = float3(0.10, 0.08, 0.24);
        ambHigh = float3(0.24, 0.20, 0.46);
        shadowTint = float3(0.62, 0.54, 0.92);
        rimCol = float3(0.90, 0.74, 1.0);
    } else if (moodCode < 7.5) {
        // 7.0 Misty Botanical Eucalyptus Woods
        sunCol = float3(1.14, 1.34, 0.96);
        ambLow = float3(0.08, 0.14, 0.12);
        ambHigh = float3(0.22, 0.34, 0.30);
        shadowTint = float3(0.58, 0.78, 0.72);
        rimCol = float3(0.52, 0.92, 0.66);
    } else {
        // 8.0 Sky Celestial Porcelain-Cream (airy warm gold sun, rich azure sky fill, ZERO whiteout!)
        sunCol = float3(1.36, 1.24, 1.02);
        ambLow = float3(0.16, 0.24, 0.40);
        ambHigh = float3(0.32, 0.46, 0.68);
        shadowTint = float3(0.66, 0.78, 0.98);
        rimCol = float3(1.0, 0.94, 0.80);
    }
}

static void voxelEvalMainLinear(
    VoxelRaster in,
    constant VoxelFrameUniforms &frame,
    thread const VoxelDrawUniforms &draw,
    depth2d<float> shadowMap,
    thread float3 &outColor,
    thread float &outAlpha,
    thread float3 &outAlbedoLinear
) {
    float3 n = normalize(in.worldNormal);
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float3 viewDir = normalize(frame.cameraPos.xyz - in.worldPos);
    float t = frame.sunDirTime.w;

    float3 srgbAlbedo = saturate(in.color.rgb * draw.tint.rgb);
    float3 albedo = voxelSrgbToLinear(srgbAlbedo);
    float alpha = in.color.a * draw.tint.w;
    outAlbedoLinear = albedo;

    float2 cellUV = fract(in.uv);
    float edgeDist = min(min(cellUV.x, 1.0 - cellUV.x), min(cellUV.y, 1.0 - cellUV.y));
    float bevelMask = 1.0 - smoothstep(0.0, 0.11, edgeDist);
    float bevelStrength = frame.options.w;

    bool isArticulated = (draw.animParams.x >= 1.5);
    int boneID = int(round(in.boneID));
    bool isWeaponOrCrest = isArticulated && (boneID == 4 || boneID == 5 || boneID == 14);
    float actProg = draw.animParams.z;
    float atkSurge = (isArticulated && actProg > 0.01 && actProg <= 1.2) ? sin(clamp(actProg, 0.0, 1.0) * 3.14159265) : 0.0;

    // Emissive HDR radiance (drives real SSGI color bleeding + atmospheric harmonic shimmer on weapons!)
    if (in.matID > 2.5 && in.matID < 3.5) {
        float3 emSun, emAmbL, emAmbH, emShad, emRim;
        voxelLightingMood(frame.skyHorizon.w, 0.0, emSun, emAmbL, emAmbH, emShad, emRim);
        float3 atmoEm = normalize(max(mix(albedo * 1.25, mix(emSun, emRim, 0.42), 0.34), float3(0.08)));
        float3 glow;
        if (isArticulated) {
            float waveA = 0.5 + 0.5 * sin(in.localPos.z * 0.42 - t * 3.8 + draw.params.w + in.localPos.y * 0.28);
            float waveB = 0.5 + 0.5 * sin(in.localPos.x * 0.55 + t * 2.5 - draw.params.w * 0.7);
            float shimmer = waveA * 0.65 + waveB * 0.35;
            float crestGlint = pow(shimmer, 2.8);
            float3 facetCell = floor(in.localPos * 1.45);
            float cellHash = fract(sin(dot(facetCell, float3(12.9898, 78.233, 37.719))) * 43758.5453);
            float twinkle = pow(max(0.0, sin(t * (2.6 + cellHash * 3.4) + cellHash * 29.0)), 14.0);
            float pulse = isWeaponOrCrest
                ? (0.84 + 0.30 * crestGlint + 0.36 * atkSurge)
                : (0.86 + 0.18 * shimmer + 0.20 * atkSurge);
            glow = albedo * (1.58 + draw.params.x * 1.02) * pulse;
            if (isWeaponOrCrest) {
                glow += atmoEm * (crestGlint * 0.34 + twinkle * 0.42 + atkSurge * 0.44);
            }
        } else {
            float pulse = 0.90 + 0.10 * sin(t * 3.1 + in.phase);
            glow = albedo * (1.55 + draw.params.x * 1.05) * pulse;
            glow += atmoEm * (0.12 * pow(max(0.0, sin(t * 2.2 + in.phase * 1.7)), 6.0));
        }
        glow = mix(glow, float3(2.2), draw.params.z);
        outColor = glow;
        outAlpha = alpha;
        return;
    }

    // Translucent 3-mode routing via draw.params.y:
    //   < -1.5: luminous translucent VFX (filigree rings, slash arcs, shockwaves, orb halos, waterfall mist)
    //   < -0.5: neutral soft alpha-blended contact shadows & dust puffs (ZERO glow!)
    //   default: Boss spherical glass shield dome / potions / sky waterfall ribbons
    if (in.matID > 3.5 && in.matID < 4.5) {
        if (draw.params.y < -1.5) {
            float3 fxCol = albedo * (1.10 + draw.params.x * 0.90);
            fxCol = mix(fxCol, float3(2.2), draw.params.z);
            outColor = fxCol;
            outAlpha = clamp(alpha, 0.0, 0.88);
            return;
        }
        if (draw.params.y < -0.5) {
            outColor = albedo * (0.28 + draw.params.x * 0.42);
            outAlpha = clamp(alpha, 0.0, 0.72);
            return;
        }
        float3 localDir = length(in.localPos) > 1e-4 ? normalize(in.localPos) : float3(0.0, 0.0, 1.0);
        float3 sphereN = normalize((draw.normalMatrix * float4(localDir, 0.0)).xyz);
        float3 smoothN = normalize(mix(n, sphereN, 0.78));
        float ndv = abs(dot(smoothN, viewDir));
        float fresnel = pow(1.0 - ndv, 2.75);
        float lattice = smoothstep(0.86, 0.96, abs(sin(in.localPos.z * 0.95 + in.localPos.x * 0.45))) * 0.22;
        float rimGlow = smoothstep(0.45, 0.94, 1.0 - ndv);
        float3 pearlTint = mix(albedo, float3(0.95, 0.88, 0.62), lattice * 0.85 + 0.25);
        float3 shieldCol = mix(pearlTint, float3(0.88, 0.98, 1.0), fresnel * 0.58) * (1.15 + rimGlow * 0.85);
        float shieldAlpha = clamp(alpha * (0.025 + fresnel * 0.42 + rimGlow * 0.12 + bevelMask * 0.04 + lattice * 0.08), 0.0, 0.46);
        outColor = shieldCol;
        outAlpha = shieldAlpha;
        return;
    }

    bool isFoliage = (in.matID > 0.5 && in.matID < 1.5);
    bool isWater = (in.matID > 1.5 && in.matID < 2.5);
    bool isMetal = (in.matID > 4.5 && in.matID < 5.5);
    bool isCrystal = (in.matID > 5.5);

    float visibility = isFoliage
        ? voxelShadowVisibilityFast(in.worldPos, n, in.position.xy, frame, shadowMap)
        : voxelShadowVisibility(in.worldPos, n, in.position.xy, frame, shadowMap);
    float ndv = max(dot(n, viewDir), 0.0);

    float3 sunColor, ambLow, ambHigh, shadowTint, rimCol;
    voxelLightingMood(frame.skyHorizon.w, 0.0, sunColor, ambLow, ambHigh, shadowTint, rimCol);

    float hemiT = n.z * 0.5 + 0.5;
    float3 ambient = mix(ambLow, ambHigh, hemiT) * mix(shadowTint, float3(1.0), 0.45 + 0.55 * visibility);
    float3 groundBounce = ambLow * (max(0.0, -n.z) * 0.85);

    // Wrap-diffuse on clay/porcelain solids & rich backlit SSS on foliage/petals!
    float ndlEff = clamp((dot(n, sunDir) + 0.16) / 1.16, 0.0, 1.0);
    float sss = 0.0;
    if (isFoliage) {
        ndlEff = clamp((dot(n, sunDir) + 0.36) / 1.36, 0.0, 1.0);
        float backSun = pow(clamp(dot(-viewDir, sunDir), 0.0, 1.0), 2.2);
        sss = (0.14 + 0.42 * backSun) * (0.40 + 0.60 * visibility);
    }

    float ao = mix(1.0, in.ao, frame.options.z * 0.72);
    float faceLift = n.z > 0.5 ? 1.06 : (n.z < -0.5 ? 0.76 : (n.y < -0.5 ? 0.98 : 0.88));
    float3 diffuseAlb = isMetal ? albedo * 0.28 : albedo;
    float3 col = diffuseAlb * faceLift * (ambient + groundBounce + sunColor * (ndlEff * visibility) * 0.82 + float3(1.0, 0.90, 0.56) * sss) * ao;

    if (isWater) {
        float ripple = sin(in.worldPos.x * 1.9 + t * 2.2) * cos(in.worldPos.y * 1.7 - t * 1.6);
        float sparkle = pow(smoothstep(0.62, 0.98, ripple * 0.5 + 0.5), 3.0);
        float fresnel = pow(1.0 - ndv, 3.0);
        float3 reflectSky = voxelSrgbToLinear(frame.skyHorizon.rgb) * 1.15;
        col = mix(col, reflectSky, fresnel * 0.48);
        col += sunColor * (sparkle * 0.55 * visibility);
        alpha = clamp(alpha * (0.74 + fresnel * 0.18), 0.54, 0.94);
    } else {
        // Delicate handcrafted micro-bevel seam darkening (MagicaVoxel/Caelix feel)
        col *= (1.0 - bevelMask * (isMetal ? 0.025 : 0.04) * bevelStrength);
        float3 edgeTint = isMetal ? albedo * 1.5 : (isCrystal ? albedo * 1.4 + float3(0.2) : float3(1.0, 0.94, 0.82));
        col += edgeTint * (bevelMask * (n.z > 0.5 ? 0.032 : 0.012) * bevelStrength * (0.35 + 0.65 * visibility));
    }

    // GGX Microfacet Specular for antique gold, metals, and jewels!
    float3 halfVec = normalize(sunDir + viewDir);
    float ndh = max(dot(n, halfVec), 0.0);
    if (isMetal) {
        float rough = 0.24;
        float a2 = rough * rough * rough * rough;
        float denom = (ndh * ndh * (a2 - 1.0) + 1.0);
        float D = a2 / max(0.0001, 3.14159265 * denom * denom);
        float3 F0 = mix(float3(0.95, 0.78, 0.36), albedo, 0.80);
        float3 F = F0 + (float3(1.0) - F0) * pow(1.0 - max(dot(halfVec, viewDir), 0.0), 5.0);
        col += sunColor * F * min(D, 6.0) * (0.28 + 0.72 * visibility) * 0.42;
        col += mix(ambHigh, albedo * 1.3, 0.55) * pow(1.0 - ndv, 3.0) * 0.55;
        // Elemental & scene-mood fused atmospheric tint (eliminates monotonous flat white sheen!)
        float3 elemHue = mix(albedo * 1.35, float3(1.0, 0.90, 0.68), 0.24);
        float isWarm = smoothstep(0.10, 0.45, albedo.r - albedo.b);
        float isGreen = smoothstep(0.08, 0.35, albedo.g - max(albedo.r, albedo.b));
        float isViolet = smoothstep(0.06, 0.30, min(albedo.r, albedo.b) - albedo.g);
        float3 moodTint = mix(sunColor, rimCol, 0.42 + 0.28 * (1.0 - visibility));
        float3 atmoTint = mix(elemHue, moodTint, 0.38);
        atmoTint = mix(atmoTint, float3(1.0, 0.64, 0.30), isWarm * 0.42);
        atmoTint = mix(atmoTint, float3(0.56, 0.96, 0.72), isGreen * 0.46);
        atmoTint = mix(atmoTint, float3(0.82, 0.62, 1.0), isViolet * 0.46);
        atmoTint = clamp(atmoTint, float3(0.2), float3(1.25));

        if (isArticulated) {
            float animMode = draw.animParams.x;
            bool isMetalBlade = false;
            bool isMetalCrest = (boneID == 14);
            if (animMode >= 1.5 && animMode < 2.5) {
                isMetalBlade = (boneID == 5) && (in.localPos.y < -1.85) && (in.localPos.z > 7.2);
            } else if (animMode >= 2.5 && animMode < 3.5) {
                isMetalBlade = (boneID == 5) && (in.localPos.y < -3.0) && (in.localPos.z > 11.2);
            } else if (animMode >= 10.5 && animMode < 11.5) {
                isMetalBlade = ((boneID == 5) || (boneID == 4)) && (in.localPos.y < -2.0) && (in.localPos.z > 4.5);
            }
            if (isMetalBlade || isMetalCrest) {
                // Layer 1: diagonal grazing Fresnel luster along the blade bevel
                float diag = dot(in.localPos, float3(0.42, -0.26, 0.86));
                float silkA = 0.5 + 0.5 * sin(diag * 0.42 - t * 2.4 + draw.params.w * 1.1);
                float silkB = 0.5 + 0.5 * sin(diag * 0.88 + t * 1.7 + ndv * 3.1 + draw.params.w * 0.6);
                float silkSheen = pow(silkA * 0.65 + silkB * 0.35, 2.4);
                // Layer 2: view-dependent quantized micro-sparkle star-glints (never washes out!)
                float3 facetIdx = floor(in.localPos * 1.55);
                float fHash = fract(sin(dot(facetIdx, float3(12.9898, 78.233, 53.719))) * 43758.5453);
                float fView = pow(max(0.0, sin(t * (2.2 + fHash * 3.2) + fHash * 37.0 + ndv * 4.5)), 16.0);
                float sparkle = fView * step(0.55, fHash);
                float rimFresnel = pow(1.0 - ndv, 2.3);
                if (isMetalBlade) {
                    col += atmoTint * (silkSheen * (0.28 + 0.52 * atkSurge) + rimFresnel * (0.24 + 0.30 * atkSurge))
                         + mix(atmoTint, float3(1.0, 0.98, 0.92), 0.35) * (sparkle * (0.52 + 0.38 * atkSurge));
                } else {
                    col += atmoTint * (silkSheen * 0.14 + rimFresnel * 0.18 + sparkle * 0.28);
                }
            }
        } else {
            // Subtle angled sheen & micro-sparkle on baked 3D equipment icons (non-articulated!)
            float diag = dot(in.localPos, float3(0.52, -0.24, 0.82));
            float silk = pow(0.5 + 0.5 * sin(diag * 0.55 - t * 2.0 + in.phase), 3.0);
            float3 facetIdx = floor(in.localPos * 1.45);
            float fHash = fract(sin(dot(facetIdx, float3(12.9898, 78.233, 53.719))) * 43758.5453);
            float sparkle = pow(max(0.0, sin(t * 2.6 + fHash * 31.0 + ndv * 3.2)), 14.0) * step(0.60, fHash);
            col += atmoTint * (silk * 0.18 + pow(1.0 - ndv, 2.6) * 0.22 + sparkle * 0.38);
        }
    } else if (isCrystal) {
        float diag = dot(in.localPos, float3(0.38, -0.22, 0.90));
        float cWave = isArticulated
            ? (0.5 + 0.5 * sin(diag * 0.38 - t * 3.2 + draw.params.w))
            : (0.5 + 0.5 * sin(t * 2.2 + in.phase));
        float3 prismCool = mix(albedo * 1.25, rimCol, 0.52);
        float3 prismWarm = mix(albedo * 1.15, sunColor, 0.42);
        float3 dispCol = mix(prismCool, prismWarm, clamp(pow(1.0 - ndv, 1.4) * 0.85, 0.0, 1.0));
        float3 facetIdx = floor(in.localPos * 1.35);
        float fHash = fract(sin(dot(facetIdx, float3(19.31, 73.17, 41.93))) * 43758.5453);
        float twinkle = pow(max(0.0, sin(t * (2.4 + fHash * 2.8) + fHash * 23.0 + ndv * 4.0)), 14.0) * step(0.52, fHash);
        float pulse = 0.84 + 0.22 * pow(cWave, 2.0) + 0.30 * atkSurge;
        col += albedo * (0.28 * pulse)
             + dispCol * pow(1.0 - ndv, 2.1) * 0.62
             + mix(dispCol, float3(1.0, 0.97, 0.92), 0.35) * (twinkle * (isWeaponOrCrest ? 0.54 : 0.30))
             + sunColor * pow(ndh, 54.0) * (0.35 + 0.65 * visibility) * 1.05;
    } else if (!isWater) {
        col += sunColor * pow(ndh, 30.0) * visibility * 0.055;
    }

    if (!isWater) {
        float envRim = pow(1.0 - ndv, 3.2) * (0.14 + 0.12 * (1.0 - visibility)) * (0.55 + 0.45 * max(0.0, hemiT));
        col += rimCol * envRim;
    }

    col = mix(col, float3(2.2), draw.params.z);
    outColor = max(col, float3(0.0));
    outAlpha = alpha;
}

fragment float4 voxelMainFragment(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    float3 lin, alb;
    float alpha;
    VoxelDrawUniforms drawCopy = draw;
    voxelEvalMainLinear(in, frame, drawCopy, shadowMap, lin, alpha, alb);
    float dist = length(frame.cameraPos.xyz - in.worldPos);
    float fogT = 1.0 - exp(-pow(dist * frame.cameraPos.w, 2.0));
    lin = mix(lin, voxelSrgbToLinear(frame.skyHorizon.rgb), clamp(fogT, 0.0, 0.55));
    return float4(voxelLinearToSrgb(voxelAcesToneMap(lin * 0.94)), alpha);
}

fragment VoxelGBufferOut voxelMainFragmentHDR(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    float3 lin, alb;
    float alpha;
    VoxelDrawUniforms drawCopy = draw;
    voxelEvalMainLinear(in, frame, drawCopy, shadowMap, lin, alpha, alb);
    VoxelGBufferOut out;
    out.color = float4(lin, alpha);
    out.normalMat = float4(normalize(in.worldNormal) * 0.5 + 0.5, in.matID * 0.125);
    out.albedo = float4(alb, in.ao);
    return out;
}

fragment float4 voxelTranslucentFragmentHDR(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelDrawUniforms &draw [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    float3 lin, alb;
    float alpha;
    VoxelDrawUniforms drawCopy = draw;
    voxelEvalMainLinear(in, frame, drawCopy, shadowMap, lin, alpha, alb);
    return float4(lin, alpha);
}

fragment VoxelGBufferOut voxelMainInstancedFragmentHDR(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    device const VoxelDrawUniforms *draws [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    VoxelDrawUniforms draw = draws[in.instanceID];
    float3 lin, alb;
    float alpha;
    voxelEvalMainLinear(in, frame, draw, shadowMap, lin, alpha, alb);
    VoxelGBufferOut out;
    out.color = float4(lin, alpha);
    out.normalMat = float4(normalize(in.worldNormal) * 0.5 + 0.5, in.matID * 0.125);
    out.albedo = float4(alb, in.ao);
    return out;
}

fragment float4 voxelTranslucentInstancedFragmentHDR(
    VoxelRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    device const VoxelDrawUniforms *draws [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]]
) {
    VoxelDrawUniforms draw = draws[in.instanceID];
    float3 lin, alb;
    float alpha;
    voxelEvalMainLinear(in, frame, draw, shadowMap, lin, alpha, alb);
    return float4(lin, alpha);
}

// =============================================================================
// MARK: - Smooth 3D Biome Terrain & Water Shaders (Auto-Chess 3D World Map)
// =============================================================================

struct VoxelTerrainVertexIn {
    float4 position;    // xyz = world pos (multi-tier terraced elevation / sunken riverbed), w = normalized elevation hint
    float4 normalExtra; // xyz = exact 3D geometric unit normal, w = unused
    float4 uvExtra;     // xy = maskUV (0...1), zw = worldXY
};

struct VoxelTerrainUniforms {
    float4 biomeParams;   // x = biomePhase, y = isSky (>0.5), z = time, w = unused
    float4 bossPoints[4]; // xy = boss worldXY, z = active (>0.5), w = unused
};

struct VoxelTerrainRaster {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float2 maskUV;
    float2 worldXY;
};

static float vtHash(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float vtNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(vtHash(i), vtHash(i + float2(1.0, 0.0)), f.x),
               mix(vtHash(i + float2(0.0, 1.0)), vtHash(i + float2(1.0, 1.0)), f.x), f.y);
}

static float vtVoronoi(float2 p) {
    float2 i = floor(p), f = fract(p);
    float d1 = 8.0, d2 = 8.0;
    for (int oy = -1; oy <= 1; oy++) {
        for (int ox = -1; ox <= 1; ox++) {
            float2 g = float2(float(ox), float(oy));
            float2 o = float2(vtHash(i + g + 1.3), vtHash(i + g + 19.7));
            float2 r = g + o - f;
            float d = dot(r, r);
            if (d < d1) { d2 = d1; d1 = d; }
            else if (d < d2) { d2 = d; }
        }
    }
    return smoothstep(0.02, 0.24, sqrt(d2) - sqrt(d1));
}

vertex float4 voxelTerrainShadowVertex(
    uint id [[vertex_id]],
    device const VoxelTerrainVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]]
) {
    VoxelTerrainVertexIn v = verts[id];
    return frame.lightViewProj * float4(v.position.xyz, 1.0);
}

vertex VoxelTerrainRaster voxelTerrainVertex(
    uint id [[vertex_id]],
    device const VoxelTerrainVertexIn *verts [[buffer(0)]],
    constant VoxelFrameUniforms &frame [[buffer(1)]]
) {
    VoxelTerrainVertexIn v = verts[id];
    VoxelTerrainRaster out;
    out.worldPos = v.position.xyz;
    out.worldNormal = normalize(v.normalExtra.xyz);
    out.position = frame.viewProj * float4(v.position.xyz, 1.0);
    out.maskUV = v.uvExtra.xy;
    out.worldXY = v.uvExtra.zw;
    return out;
}

fragment float4 voxelTerrainFragment(
    VoxelTerrainRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelTerrainUniforms &tu [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]],
    texture2d<float> terrainMask [[texture(1)]]
) {
    constexpr sampler maskSamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 mask = terrainMask.sample(maskSamp, in.maskUV);
    float roadCov = mask.r;
    float plazaCov = mask.g;
    float waterDepth = mask.b;
    float islandA = mask.a;
    bool isSky = tu.biomeParams.y > 0.5;
    float groundStyle = tu.biomeParams.w > 0.5 ? tu.bossPoints[2].x : 0.0;
    float mood = frame.skyHorizon.w;
    bool isDarkSanctum = (!isSky && groundStyle >= 1.5 && groundStyle < 2.5);
    bool isFrost = (mood > 3.5 && mood < 4.5);
    float phase = tu.biomeParams.x;
    float2 wp = in.worldXY;

    if (isSky && islandA < 0.08) {
        discard_fragment();
    }

    float3 col;
    float3 geomN = normalize(in.worldNormal);

    // Subtle procedural hillslope micro-normal variation blended with exact 3D geometric normal
    float hC = vtNoise(wp * 0.095 + phase) * 0.65 + vtNoise(wp * 0.23 - phase) * 0.35;
    float hX = vtNoise((wp + float2(0.45, 0.0)) * 0.095 + phase) * 0.65 + vtNoise((wp + float2(0.45, 0.0)) * 0.23 - phase) * 0.35;
    float hY = vtNoise((wp + float2(0.0, 0.45)) * 0.095 + phase) * 0.65 + vtNoise((wp + float2(0.0, 0.45)) * 0.23 - phase) * 0.35;
    float microFade = smoothstep(0.66, 0.94, geomN.z);
    float3 surfNormal = normalize(geomN + float3(-(hX - hC) * 0.38, -(hY - hC) * 0.38, 0.0) * microFade);

    if (isSky) {
        // Serene storybook porcelain-sage highland turf (glacier-pearl in Frost Sanctum!)
        float3 baseGreen = isFrost ? float3(0.52, 0.65, 0.78) : float3(0.38, 0.54, 0.38);
        float3 goldenTurf = isFrost ? float3(0.66, 0.77, 0.88) : float3(0.60, 0.64, 0.42);
        float3 mintBlossom = isFrost ? float3(0.44, 0.59, 0.74) : float3(0.45, 0.61, 0.51);
        float goldNoise = vtNoise(wp * 0.085 + phase) * 0.62 + vtNoise(wp * 0.24 - phase) * 0.38;
        col = mix(baseGreen, goldenTurf, smoothstep(0.44, 0.80, goldNoise) * 0.56);
        col = mix(col, mintBlossom, (1.0 - smoothstep(0.18, 0.46, goldNoise)) * 0.30);

        // Pale celestia sanctum glow around Boss island
        float sanctumW = 0.0;
        for (int bi = 0; bi < 4; bi++) {
            if (tu.bossPoints[bi].z > 0.5) {
                float d = length(wp - tu.bossPoints[bi].xy) + (vtNoise(wp * 0.22) - 0.5) * 3.0;
                sanctumW = max(sanctumW, (1.0 - smoothstep(5.0, 12.5, d)) * 0.58);
            }
        }
        col = mix(col, isFrost ? float3(0.68, 0.80, 0.92) : float3(0.72, 0.75, 0.70), sanctumW);

        // Micro grass blades & tiny gold/sky/white flower flecks
        float micro = vtNoise(wp * float2(3.4, 2.2));
        col *= (0.93 + micro * 0.14);
        if (!isFrost) {
            float2 flCell = floor(wp * 2.2), flFrac = fract(wp * 2.2) - 0.5;
            float flPick = vtHash(flCell + 17.3);
            float flDot = step(0.935, flPick) * (1.0 - smoothstep(0.12, 0.32, length(flFrac)));
            float3 flCol = flPick > 0.975 ? float3(0.98, 0.86, 0.38) : (flPick > 0.955 ? float3(0.92, 0.94, 0.90) : float3(0.54, 0.82, 0.96));
            col = mix(col, flCol, flDot * 0.62);
        }

        // Crisp carved white-stone cliff rim right along island perimeter
        float rimBand = (1.0 - smoothstep(0.08, 0.32, islandA));
        col = mix(col, isFrost ? float3(0.56, 0.70, 0.84) : float3(0.66, 0.70, 0.74), rimBand * 0.88);

        // Luminous cool alabaster white-marble flagstones with tarnished-gold & sky-teal mortar (balanced against bloom!)
        float edgeN = vtNoise(wp * 1.45) * 0.62 + vtNoise(wp * 3.8) * 0.38;
        float pavedMask = max(smoothstep(0.18 + edgeN * 0.16, 0.56 + edgeN * 0.10, roadCov),
                              smoothstep(0.20, 0.56, plazaCov));
        if (pavedMask > 0.01) {
            float2 cuv = wp * float2(1.02, 1.18);
            float rowShift = fract(floor(cuv.y) * 0.5) * 0.5;
            float2 tileP = float2(cuv.x + rowShift, cuv.y);
            float2 cid = floor(tileP), cf = fract(tileP);
            float2 wobble = (float2(vtNoise(wp * 1.9), vtNoise(wp * 1.9 + 9.7)) - 0.5) * 0.06;
            float2 cfw = clamp(cf + wobble, 0.0, 1.0);
            float edgeD = min(min(cfw.x, 1.0 - cfw.x), min(cfw.y, 1.0 - cfw.y));
            float mortar = 1.0 - smoothstep(0.032, 0.092, edgeD);
            float tone = vtHash(cid * 1.9 + 5.1);
            float3 marble = isFrost
                ? mix(float3(0.58, 0.69, 0.81), float3(0.73, 0.81, 0.90), tone)
                : mix(float3(0.68, 0.69, 0.67), float3(0.79, 0.78, 0.74), tone);
            float goldAccent = step(0.62, vtHash(cid + 12.4));
            float3 mortarCol = isFrost
                ? mix(float3(0.34, 0.49, 0.66), float3(0.56, 0.70, 0.82), goldAccent * 0.55)
                : mix(float3(0.44, 0.53, 0.59), float3(0.72, 0.59, 0.32), goldAccent * 0.72);
            float3 paved = mix(marble, mortarCol, mortar * 0.78);
            float kerb = smoothstep(0.05, 0.26, pavedMask) * (1.0 - smoothstep(0.32, 0.64, pavedMask));
            paved = mix(paved, isFrost ? float3(0.42, 0.58, 0.74) : float3(0.52, 0.58, 0.64), kerb * 0.58);
            col = mix(col, paved, pavedMask * 0.95);
        }
    } else if (isDarkSanctum) {
        // Smoky velvet-slate / ancient mineral sanctum ground (ZERO green grass or neon hues!)
        float vCrack = 1.0 - vtVoronoi(wp * 0.30 + vtNoise(wp * 0.55) * 0.35);
        float texA = vtNoise(wp * 0.22 + phase);
        float texB = vtNoise(wp * 0.85 - phase * 0.5);
        float3 rockBase = mix(float3(0.15, 0.14, 0.20), float3(0.25, 0.23, 0.31), texA * 0.65 + texB * 0.35);
        if (mood > 6.5 && mood < 7.5) {
            // Emerald Abyss: muted eucalyptus slate-jade
            rockBase = mix(rockBase, float3(0.14, 0.24, 0.22), 0.54);
        } else if (mood > 2.5 && mood < 3.5) {
            // Ember Sanctum: warm smoked-plum terracotta basalt
            rockBase = mix(rockBase, float3(0.22, 0.16, 0.18), 0.48);
        } else if (mood > 5.5 && mood < 6.5) {
            // Cosmic Astral: velvet dusty-indigo slate
            rockBase = mix(rockBase, float3(0.20, 0.17, 0.32), 0.54);
        } else {
            // Moonlit Ruins: velvet navy-indigo slate
            rockBase = mix(rockBase, float3(0.16, 0.19, 0.31), 0.50);
        }
        col = rockBase * mix(0.88, 1.08, smoothstep(0.0, 0.55, 1.0 - vCrack));

        // Carved weathered obsidian temple flagstones with antique muted rune mortar
        float edgeN = vtNoise(wp * 1.4) * 0.62 + vtNoise(wp * 3.5) * 0.38;
        float pavedMask = max(smoothstep(0.18 + edgeN * 0.14, 0.56 + edgeN * 0.10, roadCov),
                              smoothstep(0.18, 0.54, plazaCov));
        if (pavedMask > 0.01) {
            float2 cuv = wp * float2(1.06, 1.24);
            float rowShift = fract(floor(cuv.y) * 0.5) * 0.5;
            float2 tileP = float2(cuv.x + rowShift, cuv.y);
            float2 cid = floor(tileP), cf = fract(tileP);
            float2 wobble = (float2(vtNoise(wp * 2.1), vtNoise(wp * 2.1 + 7.3)) - 0.5) * 0.07;
            float2 cfw = clamp(cf + wobble, 0.0, 1.0);
            float edgeD = min(min(cfw.x, 1.0 - cfw.x), min(cfw.y, 1.0 - cfw.y));
            float mortar = 1.0 - smoothstep(0.04, 0.10, edgeD);
            float tone = vtHash(cid * 2.1 + 3.7);
            float3 slabCol = mix(float3(0.20, 0.19, 0.27), float3(0.31, 0.28, 0.38), tone);
            float3 runeSeam = (mood > 6.5 && mood < 7.5)
                ? float3(0.34, 0.66, 0.54)
                : ((mood > 2.5 && mood < 3.5)
                    ? float3(0.84, 0.56, 0.30)
                    : float3(0.64, 0.52, 0.80));
            float runePulse = 0.45 + 0.30 * sin(tu.biomeParams.z * 1.9 + vtHash(cid) * 6.28);
            float isGlowSeam = step(0.56, vtHash(cid + 9.2)) * runePulse;
            float3 mortarCol = mix(float3(0.10, 0.09, 0.14), runeSeam, isGlowSeam * 0.42);
            float3 paved = mix(slabCol, mortarCol, mortar * 0.82);
            col = mix(col, paved, pavedMask * 0.95);
        }
    } else {
        // LivingWorld 4-Biome Meadow Ground Blending (matches ShadowLabShaders.metal:545!)
        float n1 = sin(wp.x * 0.068 + phase) * cos(wp.y * 0.072 - phase * 0.7);
        float n2 = sin((wp.x * 0.042 - wp.y * 0.050) + phase * 1.3);
        float edgeJitter = (vtNoise(wp * 0.28) - 0.5) * 0.16;
        float bVal = clamp(0.5 + 0.34 * n1 + 0.22 * n2 + edgeJitter, 0.0, 1.0);
        float autumnW = smoothstep(0.55, 0.74, bVal) * 0.82;
        float blossomW = (1.0 - smoothstep(0.24, 0.43, bVal)) * 0.74;
        float highlandW = 0.0;
        float sanctumW = 0.0;
        float stoneStyle = 0.0;
        if (tu.biomeParams.w > 0.5) {
            // In combat arena mode, tu.bossPoints[0] carries local map biome biases: (autumn, blossom, highland, stoneStyle)
            autumnW = clamp(tu.bossPoints[0].x + (vtNoise(wp * 0.12 + phase) - 0.5) * 0.25, 0.0, 1.0);
            blossomW = clamp(tu.bossPoints[0].y + (vtNoise(wp * 0.14 - phase) - 0.5) * 0.25, 0.0, 1.0);
            highlandW = clamp(tu.bossPoints[0].z, 0.0, 1.0);
            stoneStyle = tu.bossPoints[0].w;
        } else {
            for (int bi = 0; bi < 4; bi++) {
                if (tu.bossPoints[bi].z > 0.5) {
                    float dist = length(wp - tu.bossPoints[bi].xy) + edgeJitter * 8.0;
                    sanctumW = max(sanctumW, (1.0 - smoothstep(5.5, 14.5, dist)) * 0.84);
                }
            }
        }

        float3 meadowCol   = mix(float3(0.38, 0.49, 0.34), float3(0.58, 0.63, 0.42), vtNoise(wp * 0.14));
        float3 autumnCol   = mix(float3(0.58, 0.47, 0.30), float3(0.72, 0.55, 0.34), vtNoise(wp * 0.16 + 3.1));
        float3 blossomCol  = mix(float3(0.42, 0.54, 0.40), float3(0.58, 0.66, 0.50), vtNoise(wp * 0.18 + 7.4));
        float3 highlandCol = mix(float3(0.30, 0.40, 0.36), float3(0.42, 0.50, 0.45), vtNoise(wp * 0.16 + 5.7));
        float3 sanctumCol  = mix(float3(0.28, 0.36, 0.34), float3(0.38, 0.44, 0.42), vtNoise(wp * 0.15 + 11.2));

        col = meadowCol;
        col = mix(col, autumnCol, autumnW);
        col = mix(col, blossomCol, blossomW);
        col = mix(col, highlandCol, highlandW * 0.88);
        col = mix(col, sanctumCol, sanctumW);

        // Rich clover cushions, micro grass-blade texture & dreamy pastel lavender/blush/buttercream petals!
        float cloverPatch = smoothstep(0.45, 0.78, vtNoise(wp * 0.48 + 4.1));
        float microBlade = vtNoise(wp * float2(3.6, 2.3));
        col = mix(col, float3(0.30, 0.40, 0.28), cloverPatch * 0.16 * (1.0 - autumnW * 0.5));
        col *= (0.94 + microBlade * 0.12);

        float2 flCell = floor(wp * 2.1), flFrac = fract(wp * 2.1) - 0.5;
        float flPick = vtHash(flCell + 13.7);
        float flDot = step(0.905, flPick) * (1.0 - smoothstep(0.10, 0.36, length(flFrac)));
        float3 flHue = autumnW > 0.35
            ? (flPick > 0.96 ? float3(0.93, 0.78, 0.52) : float3(0.84, 0.58, 0.44))
            : (blossomW > 0.35
                ? (flPick > 0.955 ? float3(0.95, 0.82, 0.86) : (flPick > 0.93 ? float3(0.80, 0.76, 0.90) : float3(0.96, 0.94, 0.89)))
                : (flPick > 0.965 ? float3(0.95, 0.89, 0.66) : (flPick > 0.935 ? float3(0.78, 0.76, 0.90) : float3(0.94, 0.83, 0.82))));
        col = mix(col, flHue, flDot * 0.66);

        // Biome-matched organic paving stones with softened painterly mortar & mossy edge breakup!
        float edgeN = vtNoise(wp * 1.35) * 0.58 + vtNoise(wp * 3.6) * 0.42;
        float roadMask = smoothstep(0.12 + edgeN * 0.24, 0.58 + edgeN * 0.14, roadCov);
        float plazaMask = smoothstep(0.14 + edgeN * 0.16, 0.56, plazaCov);
        float pavedMask = max(roadMask, plazaMask);
        if (pavedMask > 0.01) {
            float2 cuv = wp * float2(1.18, 1.38);
            float rowShift = fract(floor(cuv.y) * 0.5) * 0.5;
            float2 tileP = float2(cuv.x + rowShift, cuv.y);
            float2 cid = floor(tileP), cf = fract(tileP);
            float2 wobble = (float2(vtNoise(wp * 2.2), vtNoise(wp * 2.2 + 7.3)) - 0.5) * 0.10;
            float2 cfw = clamp(cf + wobble, 0.0, 1.0);
            float edgeD = min(min(cfw.x, 1.0 - cfw.x), min(cfw.y, 1.0 - cfw.y));
            float mortar = 1.0 - smoothstep(0.05, 0.13, edgeD);
            float tone = vtHash(cid * 2.1 + 3.7);
            float3 stone, mortarCol;
            if (stoneStyle >= 1.5) {
                // Highland Fortress: cool weathered alpine slate flagstones
                stone = mix(float3(0.48, 0.52, 0.56), float3(0.62, 0.65, 0.68), tone);
                mortarCol = float3(0.32, 0.39, 0.33);
            } else if (blossomW > 0.50) {
                // Blossom Shrine / Woodland Trail: calm zen granite slabs (no bloom blowout!)
                stone = mix(float3(0.58, 0.60, 0.62), float3(0.70, 0.72, 0.73), tone);
                mortarCol = float3(0.40, 0.49, 0.40);
            } else if (autumnW > 0.50) {
                // Autumn Outpost / Dusk Arena: warm ochre sandstone & parchment earth
                stone = mix(float3(0.60, 0.51, 0.39), float3(0.73, 0.62, 0.47), tone);
                mortarCol = float3(0.45, 0.38, 0.29);
            } else {
                // Classic Meadow: warm French limestone flagstones with soft olive-moss mortar
                stone = plazaMask > roadMask
                    ? mix(float3(0.64, 0.61, 0.53), float3(0.76, 0.72, 0.62), tone)
                    : mix(float3(0.65, 0.58, 0.46), float3(0.76, 0.68, 0.54), tone);
                mortarCol = plazaMask > roadMask
                    ? float3(0.46, 0.49, 0.40)
                    : float3(0.50, 0.44, 0.34);
            }
            float3 paved = mix(stone, mortarCol, mortar * 0.52);
            // Scattered fallen biome petals / autumn leaves on paving stones!
            if (blossomW > 0.50 && flPick > 0.945) {
                paved = mix(paved, float3(1.0, 0.84, 0.90), flDot * 0.78);
            } else if (autumnW > 0.50 && flPick > 0.945) {
                paved = mix(paved, float3(0.95, 0.56, 0.24), flDot * 0.78);
            }
            // Soft mossy creeping kerb along grass transition
            float kerb = smoothstep(0.04, 0.30, pavedMask) * (1.0 - smoothstep(0.36, 0.74, pavedMask));
            paved = mix(paved, stoneStyle >= 1.5 ? float3(0.34, 0.42, 0.32) : float3(0.46, 0.42, 0.28), kerb * 0.42);
            col = mix(col, paved, pavedMask * 0.90);
        }

        // Gentle sandy-pebble wet shoreline -> submerged river pebbles (no stretched dark rock!)
        if (waterDepth > 0.008) {
            float pebble = vtVoronoi(wp * 2.1);
            float3 sandBank = mix(float3(0.62, 0.54, 0.38), float3(0.74, 0.66, 0.48), vtNoise(wp * 2.4));
            float3 bedCol = mix(float3(0.28, 0.32, 0.27), float3(0.46, 0.44, 0.35), pebble);
            float shoreBand = smoothstep(0.008, 0.075, waterDepth) * (1.0 - smoothstep(0.095, 0.22, waterDepth));
            col = mix(col, sandBank, shoreBand * 0.72);
            float submerge = smoothstep(0.09, 0.26, waterDepth);
            col = mix(col, bedCol, submerge * 0.86);
            col *= mix(1.0, 0.66, smoothstep(0.14, 0.85, waterDepth));
        }

        // Subtle sunlit warmth on higher terraced plateaus so elevation reads unmistakably
        float highTint = smoothstep(1.2, 3.8, in.worldPos.z);
        col = mix(col, col * float3(1.06, 1.04, 0.94), highTint * 0.38);
    }

    // Distortion-free 3D World-Space Triplanar Layered Cliff Walls on dry steep slopes
    // Suppressed along water shorelines so riverbanks stay smooth sandy/mossy slopes!
    float cliffSlope = smoothstep(0.88, 0.64, geomN.z);
    float roadOrPlaza = max(smoothstep(0.22, 0.60, roadCov), smoothstep(0.22, 0.60, plazaCov));
    float shoreSuppress = isSky ? 1.0 : (1.0 - smoothstep(0.01, 0.14, waterDepth));
    float cliffMask = cliffSlope * (1.0 - roadOrPlaza * 0.90) * shoreSuppress;
    if (cliffMask > 0.01) {
        float3 triW = pow(abs(geomN), float3(4.0));
        triW /= max(triW.x + triW.y + triW.z, 1e-4);

        // True isotropic 1:1 world-space triplanar sampling on XZ (north/south faces) and YZ (east/west faces)
        float2 xzUV = float2(in.worldPos.x, in.worldPos.z);
        float2 yzUV = float2(in.worldPos.y, in.worldPos.z);
        float strataXZ = sin(xzUV.y * 2.7 + vtNoise(xzUV * float2(0.45, 0.9)) * 1.9) * 0.5 + 0.5;
        float strataYZ = sin(yzUV.y * 2.7 + vtNoise(yzUV * float2(0.45, 0.9) + 7.3) * 1.9) * 0.5 + 0.5;
        float fineXZ = vtNoise(xzUV * float2(0.85, 3.1));
        float fineYZ = vtNoise(yzUV * float2(0.85, 3.1) + 11.7);
        float crackXZ = vtNoise(xzUV * float2(1.45, 0.95));
        float crackYZ = vtNoise(yzUV * float2(1.45, 0.95) + 5.1);

        float sideSum = max(triW.x + triW.y, 1e-4);
        float wx = triW.x / sideSum;
        float wy = triW.y / sideSum;
        float strataWave = strataXZ * wy + strataYZ * wx;
        float strataFine = fineXZ * wy + fineYZ * wx;
        float crevice = smoothstep(0.18, 0.54, crackXZ * wy + crackYZ * wx);

        float3 rockDark, rockMid, rockLight, lipMoss;
        if (isSky) {
            rockDark  = float3(0.58, 0.59, 0.56);
            rockMid   = float3(0.77, 0.76, 0.70);
            rockLight = float3(0.90, 0.87, 0.79);
            lipMoss   = float3(0.50, 0.70, 0.36);
        } else {
            rockDark  = float3(0.34, 0.34, 0.35);
            rockMid   = float3(0.52, 0.48, 0.41);
            rockLight = float3(0.64, 0.58, 0.48);
            lipMoss   = float3(0.28, 0.47, 0.20);
        }

        float3 rockCol = mix(rockDark, rockMid, strataWave * 0.65 + strataFine * 0.35);
        rockCol = mix(rockCol, rockLight, smoothstep(0.58, 0.92, strataWave) * 0.50);
        rockCol *= mix(0.72, 1.04, crevice);

        // Directional cliff-face contrast (south/west warm sunlit, north/east cool shade)
        float faceBias = geomN.y < -0.15 ? 1.06 : (geomN.x > 0.25 ? 0.95 : 0.84);
        rockCol *= faceBias;

        // Crisp overhanging mossy grass lip right at the upper terrace edge
        float lipBand = smoothstep(0.05, 0.24, cliffSlope) * (1.0 - smoothstep(0.32, 0.58, cliffSlope));
        float lipBreak = smoothstep(0.25, 0.75, vtNoise(wp * 1.4 + 4.3));
        rockCol = mix(rockCol, lipMoss, lipBand * (0.45 + 0.45 * lipBreak));

        col = mix(col, rockCol, cliffMask);
    }

    // Optional arena biome ground tint (tu.bossPoints[1] = rgb tint + w blend; zero in Auto-Chess)
    if (tu.biomeParams.w > 0.5 && tu.bossPoints[1].w > 0.05) {
        col = mix(col, tu.bossPoints[1].rgb, clamp(tu.bossPoints[1].w, 0.0, 0.85));
    }

    // Quantize paving & wildflower sampling subtly onto a crisp 3.0 micro-voxel sub-grid for pure voxel cohesion!
    float2 vCell = fract(wp * 3.0);
    float vSeam = 1.0 - smoothstep(0.0, 0.08, min(min(vCell.x, 1.0 - vCell.x), min(vCell.y, 1.0 - vCell.y)));
    col *= (1.0 - vSeam * 0.035);

    // Receive real 2048×2048 16-tap Vogel-disk soft penumbra shadows from all 3D trees, buildings, mountains & heroes!
    float vis = voxelShadowVisibility(in.worldPos, geomN, in.position.xy, frame, shadowMap);
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float ndl = max(dot(surfNormal, sunDir), 0.0);
    float3 sunCol, ambLow, ambHigh, shadowTint, terrainRim;
    voxelLightingMood(frame.skyHorizon.w, 1.0, sunCol, ambLow, ambHigh, shadowTint, terrainRim);
    float3 ambient = mix(ambLow, ambHigh, clamp(geomN.z * 0.5 + 0.5, 0.0, 1.0));
    float3 lightSum = ambient * mix(shadowTint, float3(1.0), clamp(vis * 0.55 + 0.45, 0.0, 1.0))
                    + sunCol * (ndl * vis * 0.78);
    float3 srgbCol = saturate(col);
    float3 linAlb = voxelSrgbToLinear(srgbCol);
    col = linAlb * lightSum;

    // Combat ground details driven by tu.bossPoints[2].x:
    //   0 = open wilderness / forest glade / country road / sky archipelago (no oval ring!)
    //   1 = rectilinear stone courtyard / shrine terrace / fortress court / sky citadel
    //   2 = volcanic obsidian causeway with jagged fractured Voronoi magma cracks
    //   3 = classic circular PvP tournament ring (explicitly reserved for arenaTournament / sunlitArena)
    if (tu.biomeParams.w > 0.5) {
        float ct = tu.biomeParams.z;
        float2 ac = wp - float2(0.0, -1.5);
        float stoneStyle = tu.bossPoints[0].w;
        float pulse = 0.62 + 0.38 * sin(ct * 2.2 - length(ac) * 0.16);
        float3 curbTint = isDarkSanctum
            ? float3(0.14, 0.11, 0.19)
            : (isSky ? (isFrost ? float3(0.68, 0.84, 0.96) : float3(0.84, 0.78, 0.56))
            : (stoneStyle > 1.5 ? float3(0.38, 0.42, 0.48)
            : (stoneStyle > 0.5 ? float3(0.58, 0.42, 0.26) : float3(0.52, 0.48, 0.40))));
        float3 fissureCol = (mood > 6.5 && mood < 7.5)
            ? float3(0.42, 0.80, 0.64)
            : ((mood > 1.5 && mood < 2.5) || (mood > 5.5 && mood < 6.5)
                ? float3(0.74, 0.60, 0.90)
                : float3(0.92, 0.62, 0.34));
        float3 runeCol = isDarkSanctum
            ? fissureCol
            : (isSky ? float3(0.36, 0.92, 1.0)
            : (stoneStyle > 1.5 ? float3(0.55, 0.82, 1.0)
            : (tu.bossPoints[0].y > 0.55 ? float3(1.0, 0.72, 0.88) : float3(1.0, 0.84, 0.40))));

        if (groundStyle >= 0.5 && groundStyle < 1.5) {
            // Style 1: Rectilinear stone terrace border trim & subtle square-grid courtyard inlay (zero oval!)
            float boxD = max(abs(ac.x) / 24.5, abs(ac.y) / 9.8);
            float outerBorder = smoothstep(0.036, 0.0, abs(boxD - 0.95));
            float innerBorder = smoothstep(0.022, 0.0, abs(boxD - 0.86));
            float cornerMask = smoothstep(0.76, 0.88, abs(ac.x) / 24.5) * smoothstep(0.62, 0.82, abs(ac.y) / 9.8);
            float inCourt = 1.0 - smoothstep(0.91, 0.96, boxD);
            float crossX = smoothstep(0.28, 0.0, abs(ac.x)) * inCourt;
            float crossY = smoothstep(0.24, 0.0, abs(ac.y)) * inCourt;
            float tileInlay = max(crossX, crossY) * 0.24;
            col = mix(col, curbTint, max(outerBorder * 0.78, max(innerBorder * 0.36, tileInlay)));
            col += runeCol * ((innerBorder * 0.22 + outerBorder * cornerMask * 0.65) * pulse);
        } else if (groundStyle >= 1.5 && groundStyle < 2.5) {
            // Style 2: Volcanic obsidian causeway with crisp fractured Voronoi tectonic magma fissures (NO swirly sin stripes!)
            float boxD = max(abs(ac.x) / 25.5, abs(ac.y) / 10.2);
            float rimMask = smoothstep(0.88, 1.04, boxD) * (1.0 - smoothstep(1.38, 1.75, boxD));
            col = mix(col, float3(0.08, 0.06, 0.11), rimMask * 0.68);
            float borderLine = smoothstep(0.032, 0.0, abs(boxD - 0.95));
            float dash = smoothstep(0.22, 0.74, sin((ac.x + ac.y) * 1.35 - ct * 0.8));
            col = mix(col, curbTint, borderLine * 0.85);
            col += runeCol * (borderLine * dash * 0.62 * pulse);
            // Sparse, razor-thin, patch-masked tectonic fault lines radiating outside the causeway (moody obsidian, NOT neon web!)
            float vCrack = 1.0 - vtVoronoi(wp * 0.28 + vtNoise(wp * 0.55) * 0.42);
            float patchMask = smoothstep(0.36, 0.78, vtNoise(wp * 0.14 + 3.1));
            float crackCore = smoothstep(0.925, 0.988, vCrack) * patchMask;
            float crackHalo = smoothstep(0.82, 0.96, vCrack) * 0.26 * patchMask;
            float fissurePulse = 0.76 + 0.24 * sin(ct * 2.6 + wp.x * 0.22 + wp.y * 0.18);
            float outerArea = smoothstep(0.95, 1.10, boxD) * (1.0 - smoothstep(1.52, 1.95, boxD));
            col += fissureCol * (crackHalo * outerArea * 0.44 * fissurePulse);
            col += mix(fissureCol, float3(1.0, 0.90, 0.64), 0.48) * (crackCore * outerArea * 0.85 * fissurePulse);
        } else if (groundStyle >= 2.5) {
            // Style 3: Classic circular PvP tournament ring (only on explicitly circular arenas)
            float dEll = length(float2(ac.x / 27.5, (wp.y + 2.0) / 11.8));
            float ang = atan2(wp.y + 2.0, ac.x);
            float outerRing = smoothstep(0.035, 0.0, abs(dEll - 0.95));
            float innerRing = smoothstep(0.028, 0.0, abs(dEll - 0.47));
            float radialSpokes = smoothstep(0.035, 0.0, abs(fract(ang * 1.90986 + 0.5) - 0.5)) * smoothstep(0.42, 0.48, dEll) * (1.0 - smoothstep(0.91, 0.96, dEll));
            col = mix(col, curbTint, max(outerRing * 0.78, max(innerRing * 0.48, radialSpokes * 0.26)));
            float runeDash = smoothstep(0.28, 0.68, sin(ang * 24.0 + ct * -0.35));
            float runeBand = smoothstep(0.022, 0.0, abs(dEll - 0.47)) * runeDash;
            float outerRune = smoothstep(0.018, 0.0, abs(dEll - 0.88)) * smoothstep(0.35, 0.75, sin(ang * 32.0 - ct * 0.22));
            col += runeCol * ((runeBand * 0.42 + outerRune * 0.26) * pulse);
        }
        // Style 0 (< 0.5): intentionally open natural wilderness/road/sky archipelago — zero rings!
    }

    // Warm/cool aerial perspective fog scaled to active camera distance
    float dist = length(frame.cameraPos.xyz - in.worldPos);
    float fogStart = frame.skyTop.w > 1.0 ? frame.skyTop.w : 76.0;
    float fogT = 1.0 - exp(-pow(max(0.0, dist - fogStart) * frame.cameraPos.w * 2.0, 2.0));
    col = mix(col, voxelSrgbToLinear(frame.skyHorizon.rgb), clamp(fogT, 0.0, 0.46));

    return float4(voxelLinearToSrgb(voxelAcesToneMap(col * 0.94)), 1.0);
}

fragment VoxelGBufferOut voxelTerrainFragmentHDR(
    VoxelTerrainRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelTerrainUniforms &tu [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]],
    texture2d<float> terrainMask [[texture(1)]]
) {
    constexpr sampler maskSamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 mask = terrainMask.sample(maskSamp, in.maskUV);
    float roadCov = mask.r;
    float plazaCov = mask.g;
    float waterDepth = mask.b;
    float islandA = mask.a;
    bool isSky = tu.biomeParams.y > 0.5;
    if (isSky && islandA < 0.08) { discard_fragment(); }

    float groundStyle = tu.biomeParams.w > 0.5 ? tu.bossPoints[2].x : 0.0;
    float mood = frame.skyHorizon.w;
    bool isDarkSanctum = (!isSky && groundStyle >= 1.5 && groundStyle < 2.5);
    bool isFrost = (mood > 3.5 && mood < 4.5);
    float phase = tu.biomeParams.x;
    float2 wp = in.worldXY;
    float3 geomN = normalize(in.worldNormal);

    float2 snapWP = floor(wp * 3.0) / 3.0 + (1.0 / 6.0);
    float2 vCell = fract(wp * 3.0);
    float vSeam = 1.0 - smoothstep(0.0, 0.085, min(min(vCell.x, 1.0 - vCell.x), min(vCell.y, 1.0 - vCell.y)));

    float3 srgbCol;
    if (isSky) {
        float3 baseGreen = isFrost ? float3(0.44, 0.58, 0.74) : float3(0.32, 0.50, 0.34);
        float3 goldenTurf = isFrost ? float3(0.58, 0.70, 0.84) : float3(0.54, 0.58, 0.36);
        float goldNoise = vtNoise(snapWP * 0.09 + phase) * 0.65 + vtNoise(snapWP * 0.24 - phase) * 0.35;
        srgbCol = mix(baseGreen, goldenTurf, smoothstep(0.42, 0.78, goldNoise) * 0.58);
        float edgeN = vtNoise(wp * 1.4) * 0.6 + vtNoise(wp * 3.6) * 0.4;
        float paved = max(smoothstep(0.18 + edgeN * 0.14, 0.56 + edgeN * 0.10, roadCov), smoothstep(0.20, 0.56, plazaCov));
        if (paved > 0.01) {
            float2 cuv = wp * float2(1.05, 1.22);
            float rowShift = fract(floor(cuv.y) * 0.5) * 0.5;
            float2 tileP = float2(cuv.x + rowShift, cuv.y);
            float2 tid = floor(tileP), tf = fract(tileP);
            float mortar = 1.0 - smoothstep(0.04, 0.11, min(min(tf.x, 1.0 - tf.x), min(tf.y, 1.0 - tf.y)));
            float3 marble = isFrost ? mix(float3(0.50, 0.62, 0.76), float3(0.66, 0.74, 0.84), vtHash(tid)) : mix(float3(0.60, 0.62, 0.60), float3(0.74, 0.72, 0.66), vtHash(tid));
            float3 mortarCol = isFrost ? float3(0.32, 0.44, 0.58) : float3(0.52, 0.46, 0.34);
            srgbCol = mix(srgbCol, mix(marble, mortarCol, mortar * 0.62), paved * 0.94);
        }
        float rimBand = 1.0 - smoothstep(0.08, 0.30, islandA);
        srgbCol = mix(srgbCol, float3(0.64, 0.67, 0.68), rimBand * 0.85);
    } else if (isDarkSanctum) {
        float tex = vtNoise(snapWP * 0.25 + phase);
        srgbCol = mix(float3(0.18, 0.15, 0.25), float3(0.30, 0.25, 0.38), tex);
        float paved = max(smoothstep(0.20, 0.56, roadCov), smoothstep(0.20, 0.56, plazaCov));
        if (paved > 0.01) {
            srgbCol = mix(srgbCol, mix(float3(0.26, 0.22, 0.34), float3(0.38, 0.32, 0.44), vtHash(floor(wp * 1.1))), paved * 0.92);
        }
    } else {
        float n1 = sin(snapWP.x * 0.068 + phase) * cos(snapWP.y * 0.072 - phase * 0.7);
        float bVal = clamp(0.5 + 0.42 * n1 + (vtNoise(snapWP * 0.25) - 0.5) * 0.20, 0.0, 1.0);
        float autumnW = tu.biomeParams.w > 0.5 ? clamp(tu.bossPoints[0].x, 0.0, 1.0) : smoothstep(0.56, 0.74, bVal) * 0.82;
        float blossomW = tu.biomeParams.w > 0.5 ? clamp(tu.bossPoints[0].y, 0.0, 1.0) : (1.0 - smoothstep(0.24, 0.42, bVal)) * 0.74;
        // Sunlit sage & warm meadow-gold base (balanced luminance for crisp ACES daylight!)
        float3 meadowCol = mix(float3(0.32, 0.48, 0.28), float3(0.54, 0.57, 0.32), vtNoise(snapWP * 0.14));
        float3 autumnCol = mix(float3(0.52, 0.38, 0.22), float3(0.68, 0.48, 0.28), vtNoise(snapWP * 0.16 + 3.1));
        float3 blossomCol = mix(float3(0.36, 0.52, 0.34), float3(0.52, 0.60, 0.38), vtNoise(snapWP * 0.18 + 7.4));
        srgbCol = mix(mix(meadowCol, autumnCol, autumnW), blossomCol, blossomW);
        // Scattered crisp storybook micro-voxel wildflower tufts (daisy cream, periwinkle, blush pink!)
        float2 flCell = floor(wp * 3.0);
        float flPick = vtHash(flCell + 13.7);
        if (flPick > 0.925 && waterDepth < 0.03) {
            float3 flHue = flPick > 0.975 ? float3(0.95, 0.84, 0.48) : (flPick > 0.955 ? float3(0.94, 0.92, 0.84) : (blossomW > 0.3 ? float3(0.94, 0.70, 0.80) : float3(0.58, 0.68, 0.92)));
            srgbCol = mix(srgbCol, flHue, 0.86);
        }
        float paved = max(smoothstep(0.18, 0.56, roadCov), smoothstep(0.18, 0.56, plazaCov));
        if (paved > 0.01) {
            float2 cuv = wp * float2(1.15, 1.32);
            float rowShift = fract(floor(cuv.y) * 0.5) * 0.5;
            float2 tileP = float2(cuv.x + rowShift, cuv.y);
            float2 tid = floor(tileP), tf = fract(tileP);
            float edgeD = min(min(tf.x, 1.0 - tf.x), min(tf.y, 1.0 - tf.y));
            float mortar = 1.0 - smoothstep(0.05, 0.13, edgeD);
            float tone = vtHash(tid * 1.9 + 3.7);
            float3 stone = tu.bossPoints[0].w >= 1.5
                ? mix(float3(0.42, 0.46, 0.52), float3(0.56, 0.59, 0.62), tone)
                : mix(float3(0.56, 0.46, 0.33), float3(0.68, 0.58, 0.42), tone);
            float3 mortarCol = tu.bossPoints[0].w >= 1.5 ? float3(0.26, 0.30, 0.34) : float3(0.36, 0.31, 0.23);
            srgbCol = mix(srgbCol, mix(stone, mortarCol, mortar * 0.68), paved * 0.92);
        }
        if (waterDepth > 0.008) {
            float3 sandBank = float3(0.76, 0.66, 0.48);
            float3 bedCol = float3(0.24, 0.36, 0.38);
            srgbCol = mix(srgbCol, sandBank, smoothstep(0.008, 0.075, waterDepth) * (1.0 - smoothstep(0.10, 0.24, waterDepth)) * 0.78);
            srgbCol = mix(srgbCol, bedCol, smoothstep(0.10, 0.28, waterDepth) * 0.85);
        }
    }

    float cliffSlope = smoothstep(0.86, 0.62, geomN.z) * (isSky ? 1.0 : (1.0 - smoothstep(0.01, 0.14, waterDepth)));
    if (cliffSlope > 0.02) {
        float strata = sin(in.worldPos.z * 2.8 + vtNoise(snapWP * 0.6) * 1.4) * 0.5 + 0.5;
        float3 rock = isSky ? mix(float3(0.74, 0.72, 0.65), float3(0.90, 0.87, 0.78), strata)
                            : mix(float3(0.42, 0.36, 0.30), float3(0.66, 0.56, 0.44), strata);
        srgbCol = mix(srgbCol, rock, cliffSlope * 0.92);
    }

    if (tu.biomeParams.w > 0.5 && tu.bossPoints[1].w > 0.05) {
        srgbCol = mix(srgbCol, tu.bossPoints[1].rgb, clamp(tu.bossPoints[1].w, 0.0, 0.85));
    }
    srgbCol *= (1.0 - vSeam * 0.042);

    float3 linAlb = voxelSrgbToLinear(saturate(srgbCol));
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float rawNdl = dot(geomN, sunDir);
    float vis = (rawNdl > 0.0) ? voxelShadowVisibility(in.worldPos, geomN, in.position.xy, frame, shadowMap) : 0.0;
    float ndl = max(rawNdl, 0.0);
    float3 sunCol, ambLow, ambHigh, shadowTint, terrainRim;
    voxelLightingMood(frame.skyHorizon.w, 1.0, sunCol, ambLow, ambHigh, shadowTint, terrainRim);
    float3 ambient = mix(ambLow, ambHigh, clamp(geomN.z * 0.5 + 0.5, 0.0, 1.0)) * mix(shadowTint, float3(1.0), 0.45 + 0.55 * vis);
    float3 lin = linAlb * (ambient + sunCol * (ndl * vis * 0.84));

    if (tu.biomeParams.w > 0.5) {
        float2 ac = wp - float2(0.0, -1.5);
        float ct = tu.biomeParams.z;
        float pulse = 0.65 + 0.35 * sin(ct * 2.2 - length(ac) * 0.16);
        if (groundStyle >= 0.5 && groundStyle < 1.5) {
            float boxD = max(abs(ac.x) / 24.5, abs(ac.y) / 9.8);
            float border = smoothstep(0.036, 0.0, abs(boxD - 0.95));
            lin = mix(lin, voxelSrgbToLinear(float3(0.84, 0.68, 0.36)) * (0.4 + 0.6 * vis), border * 0.72);
        } else if (groundStyle >= 1.5 && groundStyle < 2.5) {
            float boxD = max(abs(ac.x) / 25.5, abs(ac.y) / 10.2);
            float outer = smoothstep(0.95, 1.12, boxD) * (1.0 - smoothstep(1.52, 1.95, boxD));
            if (outer > 0.001) {
                float vCrack = 1.0 - vtVoronoi(wp * 0.28 + vtNoise(wp * 0.55) * 0.42);
                float crackCore = smoothstep(0.925, 0.988, vCrack) * smoothstep(0.36, 0.78, vtNoise(wp * 0.14 + 3.1));
                float3 fissCol = (mood > 6.5 && mood < 7.5) ? float3(0.22, 0.90, 0.62) : float3(1.15, 0.56, 0.20);
                lin += fissCol * (crackCore * outer * 1.45 * pulse);
            }
        } else if (groundStyle >= 2.5) {
            float dEll = length(float2(ac.x / 27.5, (wp.y + 2.0) / 11.8));
            float outerRing = smoothstep(0.034, 0.0, abs(dEll - 0.95));
            float innerRing = smoothstep(0.026, 0.0, abs(dEll - 0.47));
            lin = mix(lin, float3(0.92, 0.76, 0.38) * (0.45 + 0.55 * vis), max(outerRing * 0.75, innerRing * 0.42));
        }
    }

    VoxelGBufferOut out;
    out.color = float4(max(lin, float3(0.0)), 1.0);
    out.normalMat = float4(geomN * 0.5 + 0.5, 0.0);
    out.albedo = float4(linAlb, 1.0);
    return out;
}

fragment float4 voxelWaterFragment(
    VoxelTerrainRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelTerrainUniforms &tu [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]],
    texture2d<float> terrainMask [[texture(1)]]
) {
    constexpr sampler maskSamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 mask = terrainMask.sample(maskSamp, in.maskUV);
    float depth = mask.b;
    if (tu.biomeParams.y > 0.5 || depth < 0.04) {
        discard_fragment();
    }

    float t = tu.biomeParams.z;
    float2 wp = in.worldXY;
    float3 viewDir = normalize(frame.cameraPos.xyz - in.worldPos);
    float3 sunDir = normalize(frame.sunDirTime.xyz);

    // Multi-octave animated flowing waves + calm lake ripples
    float w1 = vtNoise(wp * float2(0.55, 0.85) + float2(-t * 0.62, t * 0.18));
    float w2 = vtNoise(wp * float2(1.25, 0.95) + float2(-t * 0.95, -t * 0.34) + 5.7);
    float w3 = vtNoise(wp * float2(2.40, 2.10) + float2(t * 0.48, -t * 0.72) + 13.4);
    float wave = w1 * 0.46 + w2 * 0.34 + w3 * 0.20;
    float3 waveN = normalize(float3((w2 - 0.5) * 0.22, (w3 - 0.5) * 0.22, 1.0));

    // Serene storybook porcelain-cerulean shallow -> dusty Prussian-teal deep (matches painted wave crest palette!)
    float3 shallowCol = float3(0.34, 0.60, 0.68);
    float3 deepCol = float3(0.17, 0.38, 0.50);
    float3 waterCol = mix(shallowCol, deepCol, smoothstep(0.12, 0.78, depth));

    // Sky reflection & Fresnel shimmer
    float fresnel = pow(1.0 - max(dot(waveN, viewDir), 0.0), 3.0);
    float3 skyRefl = mix(frame.skyHorizon.rgb, float3(0.84, 0.90, 0.94), 0.48);
    waterCol = mix(waterCol, skyRefl, fresnel * 0.42);

    // Warm cream-white painted foam ribbon & sunlit crest glints
    float foamEdge = (1.0 - smoothstep(0.05, 0.21, depth)) * smoothstep(0.03, 0.09, depth);
    float foamBreak = smoothstep(0.32, 0.68, wave + foamEdge * 0.25);
    float vis = voxelShadowVisibilityFast(in.worldPos, float3(0.0, 0.0, 1.0), in.position.xy, frame, shadowMap);
    float3 halfVec = normalize(sunDir + viewDir);
    float sparkle = pow(max(dot(waveN, halfVec), 0.0), 44.0) * vis;
    float crest = smoothstep(0.68, 0.92, wave) * 0.18 * vis;

    waterCol = mix(waterCol, float3(0.95, 0.94, 0.89), clamp(foamEdge * foamBreak * 0.80 + crest, 0.0, 0.90));
    waterCol *= mix(0.62, 1.04, vis);
    waterCol += float3(1.0, 0.97, 0.88) * (sparkle * 0.85);

    float alpha = smoothstep(0.04, 0.16, depth) * clamp(0.62 + depth * 0.28 + foamEdge * 0.22, 0.0, 0.94);

    // Subtle horizon fog scaled to active camera distance
    float dist = length(frame.cameraPos.xyz - in.worldPos);
    float fogStart = frame.skyTop.w > 1.0 ? frame.skyTop.w : 76.0;
    float fogT = 1.0 - exp(-pow(max(0.0, dist - fogStart) * frame.cameraPos.w * 2.0, 2.0));
    waterCol = mix(waterCol, frame.skyHorizon.rgb, clamp(fogT, 0.0, 0.46));

    return float4(saturate(waterCol), alpha);
}

fragment float4 voxelWaterFragmentHDR(
    VoxelTerrainRaster in [[stage_in]],
    constant VoxelFrameUniforms &frame [[buffer(1)]],
    constant VoxelTerrainUniforms &tu [[buffer(2)]],
    depth2d<float> shadowMap [[texture(0)]],
    texture2d<float> terrainMask [[texture(1)]]
) {
    constexpr sampler maskSamp(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 mask = terrainMask.sample(maskSamp, in.maskUV);
    float depth = mask.b;
    if (tu.biomeParams.y > 0.5 || depth < 0.04) { discard_fragment(); }

    float t = tu.biomeParams.z;
    float2 wp = in.worldXY;
    float3 viewDir = normalize(frame.cameraPos.xyz - in.worldPos);
    float3 sunDir = normalize(frame.sunDirTime.xyz);
    float w1 = vtNoise(floor(wp * 3.0) / 3.0 * float2(0.55, 0.85) + float2(-t * 0.62, t * 0.18));
    float w2 = vtNoise(wp * float2(1.25, 0.95) + float2(-t * 0.95, -t * 0.34) + 5.7);
    float wave = w1 * 0.56 + w2 * 0.44;
    float3 waveN = normalize(float3((w2 - 0.5) * 0.24, (w1 - 0.5) * 0.24, 1.0));

    float3 shallowCol = voxelSrgbToLinear(float3(0.32, 0.66, 0.80));
    float3 deepCol = voxelSrgbToLinear(float3(0.14, 0.38, 0.56));
    float3 waterCol = mix(shallowCol, deepCol, smoothstep(0.10, 0.72, depth));
    float fresnel = pow(1.0 - max(dot(waveN, viewDir), 0.0), 3.0);
    waterCol = mix(waterCol, voxelSrgbToLinear(frame.skyHorizon.rgb) * 1.15, fresnel * 0.45);

    float foamEdge = (1.0 - smoothstep(0.05, 0.20, depth)) * smoothstep(0.03, 0.09, depth);
    float foamBreak = smoothstep(0.32, 0.66, wave + foamEdge * 0.28);
    float vis = voxelShadowVisibilityFast(in.worldPos, float3(0.0, 0.0, 1.0), in.position.xy, frame, shadowMap);
    float3 halfVec = normalize(sunDir + viewDir);
    float sparkle = pow(max(dot(waveN, halfVec), 0.0), 52.0) * vis;
    waterCol = mix(waterCol, voxelSrgbToLinear(float3(0.96, 0.95, 0.88)), clamp(foamEdge * foamBreak * 0.86, 0.0, 0.92));
    waterCol *= mix(0.42, 1.25, vis);
    waterCol += float3(1.6, 1.45, 1.10) * sparkle;
    float alpha = smoothstep(0.04, 0.16, depth) * clamp(0.68 + depth * 0.24 + foamEdge * 0.20, 0.0, 0.94);
    return float4(max(waterCol, float3(0.0)), alpha);
}
