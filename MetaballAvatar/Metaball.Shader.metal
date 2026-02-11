#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float time;
    float2 resolution;
    float thinking; // 1 = thinking, 0 = idle
};

struct VertexOut {
    float4 position [[position]];
};

// Fullscreen triangle strip as two triangles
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

// ---------------- NOISE ----------------

float hash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

float noise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);

    float a = hash(i);
    float b = hash(i + float2(1.0, 0.0));
    float c = hash(i + float2(0.0, 1.0));
    float d = hash(i + float2(1.0, 1.0));

    float2 u = f * f * (3.0 - 2.0 * f);

    return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

// Metaball field: r controls strength/size; denom controls stickiness/decay
float metaball(float2 p, float2 c, float r, float seed, float t) {
    float d = length(p - c);

    // keep wobble subtle (premium)
    float wobble = noise(p * 4.0 + seed + t * 0.22) * 0.0035;

    float dd = d + wobble;

    // slightly higher padding reduces long-range stickiness
    return r / (dd * dd + 0.0045);
}

// ---------------- FRAGMENT ----------------

fragment float4 fragment_main(VertexOut in [[stage_in]],
                              constant Uniforms &u [[buffer(0)]])
{
    // ✅ IMPORTANT: [[position]] in fragment is in PIXELS
    float2 fragCoord = in.position.xy;
    float2 uv = fragCoord / u.resolution;  // 0..1

    // center to -0.5..0.5, aspect-correct
    uv -= 0.5;
    uv.x *= (u.resolution.x / u.resolution.y);

    float dist = length(uv);

    // ===== Membrane mask (avatar circle) =====
    float membraneRadius = 0.22; // <-- adjust avatar size here (smaller = smaller avatar)
    float maskFeather = max(0.06, membraneRadius * 0.45);
    float mask = smoothstep(membraneRadius, membraneRadius - maskFeather, dist);

    // ===== Base gradient colors (your palette feel) =====
    float3 centerColor = float3(0.854, 0.812, 0.765);
    float3 edgeColor   = float3(0.576, 0.584, 0.776);

    // drifting internal glow offset
    float2 glowOffset = float2(
        0.07 * sin(u.time * 0.18) + 0.02 * sin(u.time * 0.07),
        0.06 * cos(u.time * 0.16) + 0.015 * cos(u.time * 0.09)
    );

    // low-frequency warp
    float2 warp = float2(
        noise(uv * 2.0 + u.time * 0.08),
        noise(uv * 2.0 - u.time * 0.06)
    );
    warp = (warp - 0.5) * 0.08;

    float2 warpedUV = uv + warp;
    float shiftedDist = length(warpedUV - glowOffset);
    float glowMix = smoothstep(membraneRadius, 0.0, shiftedDist);

    float3 baseColor = mix(edgeColor, centerColor, glowMix);

    // ===== Idle metaball (smaller + constrained) =====
    float2 idlePos = float2(
        0.12 * sin(u.time * 0.18),
        0.11 * cos(u.time * 0.22)
    );

    // keep it safely inside the membrane (never crosses the edge)
    float idleMax = membraneRadius * 0.55;                // travel radius
    float idleLen = length(idlePos);
    if (idleLen > idleMax) idlePos *= (idleMax / idleLen);

    // smaller orb energy (size)
    float idleField = metaball(uv, idlePos, 0.0072, 11.0, u.time);


    // ===== Thinking orbs: independent motion =====
    float safeRadius = membraneRadius * 0.68;
    float t = u.time;

    // desynced angular motion
    float2 raw1 = normalize(float2(sin(t * 0.21),        cos(t * 0.27)));
    float2 raw2 = normalize(float2(cos(t * 0.33 + 2.1),  sin(t * 0.18)));
    float2 raw3 = normalize(float2(sin(t * 0.15 + 1.7), -cos(t * 0.29)));

    // separated rings (avoid meeting in center)
    float r1 = safeRadius * (0.78 + 0.07 * sin(t * 0.23 + 0.2));
    float r2 = safeRadius * (0.58 + 0.06 * sin(t * 0.19 + 1.7));
    float r3 = safeRadius * (0.40 + 0.05 * sin(t * 0.17 + 3.1));

    float2 p1 = raw1 * r1;
    float2 p2 = raw2 * r2;
    float2 p3 = raw3 * r3;

    // OPTIONAL: gentle repulsion to keep independence
    {
        float repel = 0.045 * safeRadius;

        float2 d12 = p1 - p2;
        float2 d13 = p1 - p3;
        float2 d23 = p2 - p3;

        float l12 = max(length(d12), 0.0001);
        float l13 = max(length(d13), 0.0001);
        float l23 = max(length(d23), 0.0001);

        p1 += (d12 / l12) * (repel / (l12 + 0.12)) + (d13 / l13) * (repel / (l13 + 0.12));
        p2 += (-d12 / l12) * (repel / (l12 + 0.12)) + (d23 / l23) * (repel / (l23 + 0.12));
        p3 += (-d13 / l13) * (repel / (l13 + 0.12)) + (-d23 / l23) * (repel / (l23 + 0.12));
    }

    // orb "energy" (strong enough to be visible alone)
    float e1 = 0.0065 + 0.0005 * sin(t * 0.60);
    float e2 = 0.0062 + 0.0005 * sin(t * 0.70 + 1.7);
    float e3 = 0.0059 + 0.0005 * sin(t * 0.65 + 2.8);


    // trail positions
    float trailTime = t - 0.18;

    float tr1 = safeRadius * (0.78 + 0.07 * sin(trailTime * 0.23 + 0.2));
    float tr2 = safeRadius * (0.58 + 0.06 * sin(trailTime * 0.19 + 1.7));
    float tr3 = safeRadius * (0.40 + 0.05 * sin(trailTime * 0.17 + 3.1));

    float2 tp1 = raw1 * tr1;
    float2 tp2 = raw2 * tr2;
    float2 tp3 = raw3 * tr3;

    // ---------------- THE FIX ----------------
    // Compute each orb separately, threshold each, then combine via max()
    // so each orb stays visible even when separated (no "only visible when stuck")

    float f1  = metaball(uv,  p1,  e1, 1.0, t);
    float f2  = metaball(uv,  p2,  e2, 2.0, t);
    float f3  = metaball(uv,  p3,  e3, 3.0, t);

    float tf1 = metaball(uv, tp1, e1 * 1.25, 4.0, t);
    float tf2 = metaball(uv, tp2, e2 * 1.25, 5.0, t);
    float tf3 = metaball(uv, tp3, e3 * 1.25, 6.0, t);

    float o1 = f1 + tf1 * 0.26;
    float o2 = f2 + tf2 * 0.26;
    float o3 = f3 + tf3 * 0.26;

    // Per-orb threshold: tighter range -> more defined orbs
    float b1 = smoothstep(1.30, 1.60, o1);
    float b2 = smoothstep(1.30, 1.60, o2);
    float b3 = smoothstep(1.30, 1.60, o3);


    float thinkBlob = max(b1, max(b2, b3));

    // idle blob (matches per-orb thresholding)
    float idleBlob = smoothstep(1.16, 1.62, idleField);


    float blob = mix(idleBlob, thinkBlob, u.thinking);

    // ===== Grain (membrane only) =====
    float grain = noise(uv * u.resolution * 1.6 + t * 0.12);
    grain = (grain - 0.5) * 0.012;

    float3 texturedBase = clamp(baseColor + grain, 0.0, 1.0);

    // ===== Organism fill mix =====
    float3 organismColor = float3(0.97, 0.94, 0.90);

    // more definition (slightly steeper curve)
    float blobCurve = pow(blob, 1.10);

    float3 color = mix(texturedBase, organismColor, blobCurve * 0.92);

    // Alpha: transparent background
    return float4(color, mask);
}
