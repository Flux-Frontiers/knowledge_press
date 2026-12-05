// Shaders for the Metal forest viewer. Game coordinates: Y-up, meters.
// Lighting is deliberately simple at this step: sun, sky/ground ambient, a little
// leaf translucency, optional exponential fog. Shadows and bounce light are step 4.

#include <metal_stdlib>
using namespace metal;
using namespace metal::raytracing;

struct Frame {
    float4x4 viewProj;
    float4x4 invViewProj;
    float4 camPos;
    float4 sunDir;      // xyz toward the sun
    float4 sunColor;    // linear rgb times intensity
    float4 skyColor;
    float4 groundColor;
    float4 params;      // x fog density per meter, y exposure, z sun shadows on
};

struct Spray {
    float4 posScale;    // position with lift, uniform scale
    float4 quat;        // x, y, z, w
    float4 color;
    uint proto;
    float radius;       // bounding sphere about posScale.xyz
    uint species;
    uint pad;
};

struct ProtoLeaf {
    float4 posShade;
    float4 quat;
    float4 scale;
};

struct SprayDraw {
    uint listBase;      // this bucket's first entry in the visible list
    uint k;             // leaves drawn per spray: the first k in rank order
    uint protoN;        // leaves per prototype in the buffer
    float leafGrow;     // leaf size factor that keeps coverage when k < protoN
};

struct MeshDraw {
    float4 color;
    uint mode;          // 0 textured bark, 1 flat color, 2 flat color with vertex alpha
    float uvScale;
    uint pad0, pad1;
};

static float3 qrot(float4 q, float3 v) {
    float3 t = 2.0 * cross(q.xyz, v);
    return v + q.w * t + cross(q.xyz, t);
}

static float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

static float3 skyAt(float3 dir, constant Frame &f) {
    float h = saturate(dir.y);
    float3 zenith = f.skyColor.rgb * 0.55;
    float3 horizon = mix(f.skyColor.rgb, float3(1.0), 0.35);
    float3 c = mix(horizon, zenith, pow(h, 0.6));
    float sun = pow(saturate(dot(dir, f.sunDir.xyz)), 900.0) * 40.0;
    return c + f.sunColor.rgb * sun;
}

static float3 finish(float3 lit, float3 world, constant Frame &f) {
    float3 toEye = world - f.camPos.xyz;
    float dist = length(toEye);
    float fog = 1.0 - exp(-f.params.x * dist);
    lit = mix(lit, skyAt(normalize(float3(toEye.x, max(toEye.y, 0.0), toEye.z)), f), fog);
    return aces(lit * f.params.y);
}

/// 1 where the sun reaches `world`, 0 where any leaf, twig or trunk is in the way.
/// The ray starts just off the surface on its sunward side, so a leaf never shadows itself.
static float sunVisible(float3 world, float3 n, constant Frame &f, instance_acceleration_structure scene) {
    if (f.params.z == 0.0) return 1.0;
    float3 L = f.sunDir.xyz;
    float side = dot(n, L) >= 0.0 ? 1.0 : -1.0;
    float bias = 0.01 + 0.0005 * distance(world, f.camPos.xyz);
    ray r(world + n * side * bias, L, 0.0, 1000.0);
    intersector<triangle_data, instancing> shadow;
    shadow.accept_any_intersection(true);
    shadow.assume_geometry_type(geometry_type::triangle);
    shadow.force_opacity(forced_opacity::opaque);
    return shadow.intersect(r, scene).type == intersection_type::none ? 1.0 : 0.0;
}

/// Lambert sun plus hemisphere ambient; `translucent` lets back-lit leaves glow.
static float3 light(float3 albedo, float3 n, float3 world, constant Frame &f, float translucent, float sun) {
    float3 L = f.sunDir.xyz;
    float ndl = dot(n, L);
    float3 direct = f.sunColor.rgb * max(ndl, 0.0) / M_PI_F * sun;
    float3 through = f.sunColor.rgb * max(-ndl, 0.0) / M_PI_F * translucent * sun;
    float3 ambient = mix(f.groundColor.rgb * 0.6, f.skyColor.rgb, n.y * 0.5 + 0.5) * 0.35;
    return albedo * (direct + through + ambient);
}

// --- sprays ----------------------------------------------------------------

struct LeafOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 color;
};

vertex LeafOut sprayVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                           const device float2 *shape [[buffer(0)]],
                           const device Spray *sprays [[buffer(1)]],
                           const device ProtoLeaf *protos [[buffer(2)]],
                           constant Frame &f [[buffer(3)]],
                           constant SprayDraw &d [[buffer(4)]],
                           const device uint *visible [[buffer(5)]]) {
    Spray s = sprays[visible[d.listBase + iid / d.k]];
    uint r = iid % d.k;
    ProtoLeaf p = protos[s.proto * d.protoN + r];
    float3 local = float3(shape[vid] * p.scale.xy * d.leafGrow, 0.0);
    float3 inSpray = p.posShade.xyz + qrot(p.quat, local);
    float3 world = s.posScale.xyz + s.posScale.w * qrot(s.quat, inSpray);
    LeafOut o;
    o.position = f.viewProj * float4(world, 1.0);
    o.world = world;
    o.normal = qrot(s.quat, qrot(p.quat, float3(0, 0, 1)));
    o.color = s.color.rgb * mix(0.35, 1.0, p.posShade.w);
    return o;
}

fragment float4 leafFragment(LeafOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             instance_acceleration_structure scene [[buffer(2)]]) {
    float3 n = normalize(in.normal);
    // Two-sided: light the face the camera sees.
    if (dot(n, f.camPos.xyz - in.world) < 0.0) n = -n;
    float3 lit = light(in.color, n, in.world, f, 0.45, sunVisible(in.world, n, f, scene));
    return float4(finish(lit, in.world, f), 1.0);
}

// --- GPU culling ------------------------------------------------------------
//
// One thread per spray: frustum test on its bounding sphere, then a tier by distance.
// Tier t draws the first protoN >> t leaves; leaves per spray fall with projected area,
// halving each time the distance grows by sqrt 2 past lodDistance. Each (species, tier)
// bucket is one indirect draw whose instanceCount the kernel grows by k per spray; the
// spray's place in the bucket's visible list is that count over k.

struct CullParams {
    float4 planes[5];
    float4 camPos;
    uint sprayCount;
    uint tiers;         // tier t draws protoN >> t leaves
    uint firstTier;     // the nearest tier: the k dial
    uint protoN;
    float lodDistance;  // meters at full (dial) density; 0 keeps every spray at firstTier
    uint pad0, pad1, pad2;
};

kernel void cullSprays(uint i [[thread_position_in_grid]],
                       const device Spray *sprays [[buffer(0)]],
                       constant CullParams &c [[buffer(1)]],
                       device atomic_uint *args [[buffer(2)]],
                       device uint *visible [[buffer(3)]],
                       const device uint *listBase [[buffer(4)]]) {
    if (i >= c.sprayCount) return;
    Spray s = sprays[i];
    float3 p = s.posScale.xyz;
    for (uint k = 0; k < 5; k++) {
        if (dot(c.planes[k].xyz, p) + c.planes[k].w < -s.radius) return;
    }
    uint t = c.firstTier;
    if (c.lodDistance > 0.0) {
        float d = max(distance(p, c.camPos.xyz) - s.radius, 0.0);
        float ratio = d * d / (c.lodDistance * c.lodDistance);
        if (ratio > 1.0) t += uint(floor(log2(ratio)));
    }
    t = min(t, c.tiers - 1);
    uint k = c.protoN >> t;
    uint bucket = s.species * c.tiers + t;
    // MTLDrawIndexedPrimitivesIndirectArguments: instanceCount is the second of five words.
    uint slot = atomic_fetch_add_explicit(&args[bucket * 5 + 1], k, memory_order_relaxed) / k;
    visible[listBase[bucket] + slot] = i;
}

// --- meshes: bark, roads, grove grounds, ground ----------------------------

struct MeshOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float alpha;
};

vertex MeshOut meshVertex(uint vid [[vertex_id]],
                          const device packed_float3 *pos [[buffer(0)]],
                          const device packed_float3 *normal [[buffer(1)]],
                          const device float2 *uv [[buffer(2)]],
                          const device float *alpha [[buffer(3)]],
                          constant Frame &f [[buffer(4)]],
                          constant MeshDraw &d [[buffer(5)]]) {
    MeshOut o;
    float3 w = float3(pos[vid]);
    o.position = f.viewProj * float4(w, 1.0);
    o.world = w;
    o.normal = d.mode == 0 ? float3(normal[vid]) : float3(0, 1, 0);
    o.uv = uv[vid] * d.uvScale;
    o.alpha = d.mode == 2 ? alpha[vid] : 1.0;
    return o;
}

fragment float4 meshFragment(MeshOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             constant MeshDraw &d [[buffer(1)]],
                             instance_acceleration_structure scene [[buffer(2)]],
                             texture2d<float> tex [[texture(0)]],
                             sampler smp [[sampler(0)]]) {
    float3 albedo = d.color.rgb;
    if (d.mode == 0) albedo *= tex.sample(smp, in.uv).rgb;
    float3 n = normalize(in.normal);
    float3 lit = light(albedo, n, in.world, f, 0.0, sunVisible(in.world, n, f, scene));
    return float4(finish(lit, in.world, f), in.alpha * d.color.a);
}

// --- sky: one full-screen triangle at the far plane ------------------------

struct SkyOut {
    float4 position [[position]];
    float2 ndc;
};

vertex SkyOut skyVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2) * 2.0 - 1.0;
    SkyOut o;
    o.position = float4(p, 0.0, 1.0);   // reversed Z: 0 is infinitely far
    o.ndc = p;
    return o;
}

fragment float4 skyFragment(SkyOut in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float4 h = f.invViewProj * float4(in.ndc, 0.5, 1.0);
    float3 dir = normalize(h.xyz / h.w - f.camPos.xyz);
    return float4(aces(skyAt(dir, f) * f.params.y), 1.0);
}
