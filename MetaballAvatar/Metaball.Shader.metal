//
//  Metaball.Shader.metal
//  MetaballAvatar
//
//  Created by Caiu on 11/02/2026.
//

#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float time;
    float2 resolution;
    float thinking; // (lo dejamos aunque hoy no lo uses en el fragment; lo podés reintroducir)
};

struct VertexOut {
    float4 position [[position]];
};

vertex VertexOut vertex_main(uint vertexID [[vertex_id]]) {
    float2 pos[6] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2(-1.0,  1.0),
        float2( 1.0, -1.0),
        float2( 1.0,  1.0)
    };

    VertexOut out;
    out.position = float4(pos[vertexID], 0.0, 1.0);
    return out;
}

// --- Noise helpers (igual que tu shader) ---
float hash(float2 p) {
    return fract(sin(dot(p, float2(127.1,311.7))) * 43758.5453123);
}

float noise(float2 p){
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash(i);
    float b = hash(i + float2(1.0,0.0));
    float c = hash(i + float2(0.0,1.0));
    float d = hash(i + float2(1.0,1.0));
    float2 u = f*f*(3.0-2.0*f);
    return mix(a,b,u.x) + (c-a)*u.y*(1.0-u.x) + (d-b)*u.x*u.y;
}

float metaball(float2 p, float2 c, float r, float seed, float t) {
    float d = length(p - c);
    float wobble = noise(p * 5.0 + seed + t * 0.3) * 0.006;
    float dd = (d + wobble);
    return r / (dd * dd + 0.003);
}

fragment float4 fragment_main(VertexOut in [[stage_in]],
                              constant Uniforms &u [[buffer(0)]])
{
    // ✅ Metal fragment [[position]] is in pixel coords
    float2 fragCoord = in.position.xy;
    float2 uv = fragCoord / u.resolution;   // 0..1

    uv -= 0.5;
    uv.x *= u.resolution.x / u.resolution.y;


    float dist = length(uv);
    float membraneRadius = 0.22;
    float mask = smoothstep(membraneRadius, membraneRadius - membraneRadius * 0.45, dist);


    float3 centerColor = float3(0.854, 0.812, 0.765);
    float3 edgeColor   = float3(0.576, 0.584, 0.776);

    // drifting internal glow center
    float2 glowOffset = float2(
        0.07 * sin(u.time * 0.18) + 0.02 * sin(u.time * 0.07),
        0.06 * cos(u.time * 0.16) + 0.015 * cos(u.time * 0.09)
    );

    // low-frequency distortion field
    float2 warp = float2(
        noise(uv * 2.0 + u.time * 0.08),
        noise(uv * 2.0 - u.time * 0.06)
    );
    warp = (warp - 0.5) * 0.08;

    float2 warpedUV = uv + warp;
    float shiftedDist = length(warpedUV - glowOffset);
    float glowMix = smoothstep(membraneRadius, 0.0, shiftedDist);
    float3 baseColor = mix(edgeColor, centerColor, glowMix);

    // --- THINKING core (lo dejé fiel a tu versión "thinking" fija) ---
    float safeRadius = membraneRadius - 0.12;

    float2 raw1 = normalize(float2(sin(u.time * 0.35), cos(u.time * 0.4)));
    float2 raw2 = normalize(float2(cos(u.time * 0.42 + 2.1), sin(u.time * 0.33)));
    float2 raw3 = normalize(float2(sin(u.time * 0.31 + 1.7), -cos(u.time * 0.37)));

    float r1 = safeRadius * (0.6 + 0.4 * sin(u.time * 0.3));
    float r2 = safeRadius * (0.6 + 0.4 * sin(u.time * 0.28 + 1.3));
    float r3 = safeRadius * (0.6 + 0.4 * sin(u.time * 0.32 + 2.1));

    float2 p1 = raw1 * r1;
    float2 p2 = raw2 * r2;
    float2 p3 = raw3 * r3;

    float e1 = 0.010 + 0.0015 * sin(u.time * 0.6);
    float e2 = 0.010 + 0.0015 * sin(u.time * 0.7 + 1.7);
    float e3 = 0.010 + 0.0015 * sin(u.time * 0.65 + 2.8);

    float coreField =
        metaball(uv, p1, e1, 1.0, u.time) +
        metaball(uv, p2, e2, 2.0, u.time) +
        metaball(uv, p3, e3, 3.0, u.time);

    // ghostly trail
    float trailTime = u.time - 0.25;

    float tr1 = safeRadius * (0.6 + 0.4 * sin(trailTime * 0.3));
    float tr2 = safeRadius * (0.6 + 0.4 * sin(trailTime * 0.28 + 1.3));
    float tr3 = safeRadius * (0.6 + 0.4 * sin(trailTime * 0.32 + 2.1));

    float2 tp1 = raw1 * tr1;
    float2 tp2 = raw2 * tr2;
    float2 tp3 = raw3 * tr3;

    float trailField =
        metaball(uv, tp1, e1 * 1.3, 4.0, u.time) +
        metaball(uv, tp2, e2 * 1.3, 5.0, u.time) +
        metaball(uv, tp3, e3 * 1.3, 6.0, u.time);

    float thinkField = coreField + trailField * 0.40;

    // idle (muy sutil) — si querés reintroducir el idle real, lo hago después
    float2 idlePos = float2(
        0.22 * sin(u.time * 0.18),
        0.20 * cos(u.time * 0.22)
    );
    float idleField = metaball(uv, idlePos, 0.020, 1.0, u.time);

    float field = mix(idleField, thinkField, u.thinking);
    float blob = smoothstep(3.8, 5.5, field);

    // grain (membrane only)
    float grain = noise(uv * u.resolution * 2.5 + u.time * 0.2);
    grain = (grain - 0.5) * 0.02;

    float3 texturedBase = clamp(baseColor + grain, 0.0, 1.0);

    float3 organismColor = float3(0.97, 0.94, 0.90);
    float3 color = mix(texturedBase, organismColor, blob * 0.82);

    return float4(color, mask * 0.95);


}
