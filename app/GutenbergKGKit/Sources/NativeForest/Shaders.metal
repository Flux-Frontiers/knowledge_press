// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Shaders for the Metal forest viewer. Game coordinates: Y-up, meters.
// Lighting is deliberately simple at this step: sun, sky/ground ambient, a little
// leaf translucency, optional exponential fog. Shadows and bounce light are step 4.

#include <metal_stdlib>
using namespace metal;
using namespace metal::raytracing;

/// Set when the pipelines are made (ForestRenderer.lighting): light from rays, or from shadow
/// maps on a GPU without ray-tracing hardware, whose shaders then hold no ray code at all.
constant bool useRays [[function_constant(0)]];
constant bool useMaps = !useRays;

struct Frame {
    float4x4 viewProj;      // jittered when the temporal upscaler runs
    float4x4 invViewProj;
    float4x4 curViewProj;   // this frame, unjittered: for motion vectors
    float4x4 prevViewProj;  // last frame, unjittered
    float4 camPos;
    float4 sunDir;      // xyz toward the sun
    float4 sunColor;    // linear rgb times intensity
    float4 skyColor;
    float4 groundColor;
    float4 params;      // x fog density per meter, y exposure, z sun shadows on, w the bark's light in shade
    float4 ao;          // x rays per pixel (0 off), y range in meters, z strength, w frame number
    float4 camRight;    // xyz camera right, w tan of half the horizontal field of view
    float4 camUp;       // xyz camera up, w tan of half the vertical field of view
    float4 camFwd;      // xyz camera forward
    float4 fog;         // x density per meter at the ground (0 off), y height falloff per meter,
                        // z sun anisotropy g, w far edge of the fog volume in meters
    float4 fogGrid;     // xyz froxels across, down and deep; w ambient in-scatter strength
    float4 screen;      // xy render size in pixels
    float4 prevCamPos;  // last frame's camera; w is 1 when the fog has a history to blend with
    float4 prevCamFwd;
    float4 wind;        // x time in seconds, y last frame's time, z strength (0 still, 1 on), w last frame's strength
    float4 skySun;      // xyz toward the sun itself (sunDir is the light, the moon at night), w daylight 0 to 1
    float4 moon;        // xyz toward the moon, w its lit fraction
    float4 skyLook;     // x sunrise or sunset warmth, y star opacity, z faintest star magnitude, w night light
    float4 zenith;      // the game's sky dome colors for this daylight and season, linear
    float4 horizon;
    float4 pointPos[4];   // up to four point lights: xyz position, w range in meters (three.js distance, decay 2)
    float4 pointColor[4]; // rgb color times intensity, w 1 when on
    float4 treeAt;      // the tree lit at night: trunk x and z, the light's reach and height in meters
    float4 treeGlow;    // rgb its light's color times strength (0 off)
    float4 redwoodGlow; // rgb the redwood's floodlights, color times strength; w their 1/e height in meters
    float4 redwoodFog;  // x the share of the fog lifted off the floodlit redwood
    float4 lampPos;     // the cart's lantern, a spot light: xyz position, w 1 when on
    float4 lampDir;     // xyz where it points
    float4 lampColor;   // rgb color times intensity, w range in meters
    float4 cardMin;     // the box round the redwood's needle cards
    float4 cardMax;
    float4x4 shadowVP[4];   // world to each shadow map (ShadowMaps.swift), nearest first
    float4 shadowTexel;     // meters a texel of each covers
    float4 skyGrid;     // the sky grid's low corner, and the width of a cell
    float4 weather;     // x cloud cover 0 to 1, y how far sky and fog are fog gray, z seconds the clouds have drifted, w the part of y that is fog
    float4 fogTint;     // fog gray for this daylight
    float4 flash;       // the way to a lightning flash, and its level, 0 to 1 (ForestStorm.swift)
    float4 fall;        // x rain and y snow, 0 to 1; z the drops' clock, seconds; w how bright they are
    float4 fallWind;    // xy how far the wind has carried what falls, m (x and z); zw the wind now, m/s
};

/// The redwood's needle cards: position, rotation (x, y, z, w), scale, color.
struct Card {
    float4 pos;
    float4 quat;
    float4 scale;
    float4 color;
};

constexpr sampler cardSampler(filter::linear, mip_filter::linear, address::clamp_to_edge);

// Every fragment that traces rays takes these: the scene, the needle card's texture,
// and the card's uv at each of its triangles' corners (6 entries).
#define TRACE_ARGS instance_acceleration_structure scene [[buffer(2), function_constant(useRays)]], \
                   depth2d<float> map0 [[texture(7), function_constant(useMaps)]], \
                   depth2d<float> map1 [[texture(8), function_constant(useMaps)]], \
                   depth2d<float> map2 [[texture(9), function_constant(useMaps)]], \
                   depth2d<float> map3 [[texture(10), function_constant(useMaps)]], \
                   depth2d_array<float> movers [[texture(11), function_constant(useMaps)]], \
                   texture3d<float> skyVol [[texture(12)]], \
                   constant float2 *cardUV [[buffer(3)]], \
                   texture2d<float> cardTex [[texture(1)]]
#define TRACE scene, map0, map1, map2, map3, movers, skyVol, cardUV, cardTex
#define TRACE_PARAMS instance_acceleration_structure scene, depth2d<float> map0, depth2d<float> map1, depth2d<float> map2, \
                     depth2d<float> map3, depth2d_array<float> movers, texture3d<float> skyVol, \
                     constant float2 *cardUV, texture2d<float> cardTex

struct Spray {
    float4 posScale;    // position with lift, uniform scale
    float4 quat;        // x, y, z, w
    float4 color;
    uint proto;
    float radius;       // bounding sphere about posScale.xyz
    uint species;
    float lift;         // meters posScale.y stands above the passage leaf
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
    uint nextK;         // the next tier's k; k itself for no fade toward it
    float tierStart;    // meters at which this tier starts; it ends sqrt 2 farther out
    uint keepCover;     // whether the leaves that stay grow
    uint pad;
};

struct MeshDraw {
    float4 color;
    uint mode;          // 0 textured bark, 1 flat color, 2 flat color with vertex alpha,
                        // 3 the forest floor (texture by world x, z), 4 brick (texture and normal map),
                        // 5 the forest floor with vertex alpha (a grove's ground patch),
                        // 6 a painted decal on the ground (texture with its alpha, premultiplied),
                        // 8 added light: emissive times the texture's red, unlit (a lamp's spill)
    float uvScale;
    uint pad0, pad1;    // mode 0: pad0 is 1 for a book tree's bark, 2 for the redwood's, for their night light,
                        // 3 for the mortars and the fence, which take more of the sky's light;
                        // pad1 is how many copies stand round the hub, 0 or 1 for one;
                        // modes 3 and 5: pad0 is 1 when normalMap holds the floor's normal map,
                        // pad1 is 1 in winter: snow, with the photo's light and dark but not its color
    float4 emissive;    // light given off, linear rgb; w 1 multiplies it by the glow texture
    float4 floorMix;    // modes 3 and 5: x the share of the glow texture's floor photo over this one's,
                        // y its tile in meters (autumn's floor as its leaves come down), z how strongly
                        // the litter map's colors tint it, w the map's half-width in meters
};

static float3 qrot(float4 q, float3 v) {
    float3 t = 2.0 * cross(q.xyz, v);
    return v + q.w * t + cross(q.xyz, t);
}

static float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

/// What every scene fragment writes: tone-mapped color, and the pixel's motion from this frame
/// to the last in uv units (MetalFX scales it to pixels).
struct FragOut {
    float4 color [[color(0)]];
    float2 motion [[color(1)]];
};

static float2 motionOf(float3 world, constant Frame &f) {
    float4 c = f.curViewProj * float4(world, 1.0);
    float4 p = f.prevViewProj * float4(world, 1.0);
    return (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5);
}

static FragOut out(float3 color, float alpha, float3 world, constant Frame &f) {
    FragOut o;
    o.color = float4(color, alpha);
    o.motion = motionOf(world, f);
    return o;
}

/// For a point that moved: `prev` is where it was last frame.
static FragOut out(float3 color, float3 world, float3 prev, constant Frame &f) {
    FragOut o;
    o.color = float4(color, 1.0);
    float4 c = f.curViewProj * float4(world, 1.0);
    float4 p = f.prevViewProj * float4(prev, 1.0);
    o.motion = (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5);
    return o;
}

// --- wind: the Forest's leaf wind (web/src/game/Trees.tsx) -----------------

constant float2 WIND_DIR = float2(0.93, 0.37);

/// Slow gusts rolling across the forest; windRotors.ts gust() is the same term.
static float gustAt(float3 base, float t) { return 0.65 + 0.35 * sin(t * 0.35 + base.x * 0.02); }

/// Crown sway in x and z of a leaf at `base`: more the higher the leaf, in waves across a grove.
static float3 swayAt(float3 base, float t, float strength) {
    float sway = sin(t * 1.1 + base.x * 0.05 + base.z * 0.04) + 0.4 * sin(t * 2.3 + base.z * 0.07);
    float2 xz = WIND_DIR * sway * gustAt(base, t) * strength * 0.009 * base.y;
    return float3(xz.x, 0.0, xz.y);
}

/// A leaf's flap about its stalk, along its face normal, per meter of leaf length at the tip.
/// `gust` is the gust times the strength; a spray's leaves share their passage leaf's.
static float flapAt(float3 base, float t, float gust) {
    float phase = base.x * 0.31 + base.z * 0.27;
    return (sin(t * 4.0 + phase * 3.0) + 0.5 * sin(t * 6.4 + phase * 1.7)) * gust * 0.35;
}

/// One spray's wind this frame and last, written by swaySprays: the sway in x and z, now and
/// last frame, and the gust times the strength, now and last frame.
struct SprayWind {
    float4 sway;        // x, z now; x, z last frame
    float4 gust;        // now, last frame
};

/// The game's sky dome (web/src/game/Environment.tsx Sky): zenith to horizon by daylight and
/// season, the low sky warming toward a rising or setting sun, the sun's glow and disc, and the
/// moon. The moon is half the game's size (about 1.1 degrees across its radius, four times the
/// real one; Eric found the game's too big here), mapped with NASA's LRO color mosaic, lit from the sun's side; its dark side shows
/// faint earthshine at night.
/// The moon's angular radius, radians.
constant float MOON_R = 0.0187;

static float cloudNoise(float2 p) {
    float2 i = floor(p), u = p - i;
    u = u * u * (3.0 - 2.0 * u);
    float4 h = fract(sin(float4(dot(i, float2(127.1, 311.7)), dot(i + float2(1, 0), float2(127.1, 311.7)),
                                dot(i + float2(0, 1), float2(127.1, 311.7)), dot(i + 1.0, float2(127.1, 311.7)))) * 43758.5453);
    return mix(mix(h.x, h.y, u.x), mix(h.z, h.w, u.x), u.y);
}

/// The weather's clouds, a layer drifting east: how much of the sky is hidden this way (the game
/// draws none), and how thick they are there. Rain spreads the thickness out, so its clouds keep their shape.
static float2 cloudsAt(float3 d, constant Frame &f) {
    float cover = f.weather.x;
    if (cover <= 0.0 || d.y <= 0.0) return float2(cover, 0.5);
    float2 p = d.xz / (d.y + 0.12) * 1.3 - float2(f.weather.z * 0.006, 0.0);
    float n = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        n += a * cloudNoise(p);
        p = float2x2(1.6, 1.2, -1.2, 1.6) * p + 3.7;
        a *= 0.5;
    }
    float over = n - mix(0.68, 0.1, cover);
    // Toward the horizon they run together.
    float hidden = mix(cover, smoothstep(0.0, 0.16, over), smoothstep(0.0, 0.2, d.y)) * smoothstep(0.0, 0.1, cover);
    float falls = smoothstep(0.0, 0.25, f.fall.x + f.fall.y);
    return float2(hidden, smoothstep(mix(0.05, 0.18, falls), mix(0.45, 0.6, falls), over));
}

static float3 skyAt(float3 d, constant Frame &f, texture2d<float> moonMap) {
    float daylight = f.skySun.w, warmth = f.skyLook.x;
    float3 sunDir = f.skySun.xyz, moonDir = f.moon.xyz;
    float3 col = mix(f.horizon.rgb, f.zenith.rgb, pow(max(d.y, 0.0), 0.4));
    float2 dh = normalize(d.xz + 1e-5), sh = normalize(sunDir.xz + 1e-5);
    float toward = 0.35 + 0.65 * pow(max(dot(dh, sh), 0.0), 3.0);
    col = mix(col, float3(0.98, 0.55, 0.30), warmth * toward * pow(1.0 - max(d.y, 0.0), 3.0) * 0.75);
    float2 cloud = cloudsAt(d, f);
    float3 cloudColor = f.fogTint.rgb * mix(1.1, 0.45, cloud.y);
    cloudColor = mix(cloudColor, float3(0.98, 0.55, 0.36) * mix(0.9, 0.5, cloud.y), warmth * toward * 0.8);
    // Rain falls from a full, darker cloud, which runs into the gray of the fog low down.
    float falls = smoothstep(0.0, 0.25, f.fall.x + f.fall.y);
    cloudColor = mix(cloudColor, f.fogTint.rgb * mix(1.0, 0.35, cloud.y), falls);
    float gray = mix(f.weather.y, f.weather.w, falls * smoothstep(0.03, 0.35, d.y));
    col = mix(mix(col, cloudColor, max(cloud.x, falls)), f.fogTint.rgb, gray);
    // Lightning in the cloud, brightest the way it struck and where the cloud is thin.
    float lit = mix(1.0, mix(1.25, 0.4, cloud.y), falls * smoothstep(0.03, 0.35, d.y));
    col += float3(0.55, 0.63, 0.85) * f.flash.w * lit * (0.3 + 0.7 * pow(max(dot(d, f.flash.xyz), 0.0), 2.0));
    float clearAir = (1.0 - cloud.x) * (1.0 - f.weather.y);
    float sun = max(dot(d, sunDir), 0.0);
    float sunUp = smoothstep(-0.05, 0.02, sunDir.y) * clearAir;
    col += float3(1.0, 0.55, 0.28) * pow(sun, 6.0) * 0.3 * warmth * sunUp;
    col += float3(1.0, 0.8, 0.5) * pow(sun, 32.0) * 0.28 * daylight * sunUp;
    // Mixed in, not added, so a low sun stays orange instead of clipping to white.
    col = mix(col, mix(float3(1.0, 0.97, 0.88), float3(1.0, 0.42, 0.16), warmth) * 1.15, smoothstep(0.9992, 0.9997, sun) * sunUp);

    // Disc coordinates and the map lookup run for every pixel, so the mip level stays defined.
    float md = dot(d, moonDir);
    float moonUp = smoothstep(-0.03, 0.03, moonDir.y) * clearAir;
    float3 right = normalize(cross(moonDir, float3(0.0, 1.0, 0.0)) + float3(1e-4, 0.0, 0.0));
    float3 up = cross(right, moonDir);
    float2 p = float2(dot(d, right), dot(d, up)) / MOON_R;
    float r2 = dot(p, p);
    float z = sqrt(max(1.0 - r2, 0.0));
    // The near side faces us: longitude toward the viewer's right, latitude up; the map is
    // equirectangular, centered on longitude 0, its top row north.
    float2 muv = float2(0.5 + atan2(p.x, max(z, 1e-4)) / 6.2831853, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / 3.1415927);
    constexpr sampler ms(filter::linear, mip_filter::linear, address::repeat);
    float3 albedo = moonMap.sample(ms, muv).rgb;
    // The mosaic is normalized flat and a little blue: half its color, and more contrast for the maria.
    albedo = mix(float3(dot(albedo, float3(0.2126, 0.7152, 0.0722))), albedo, 0.5);
    albedo = pow(albedo, 1.8) * 1.45;
    if (md > cos(MOON_R * 1.2) && moonUp > 0.0 && r2 < 1.0) {
        float3 n = p.x * right + p.y * up - z * moonDir;
        float lit = smoothstep(-0.04, 0.08, dot(n, sunDir));
        float edge = smoothstep(1.0, 0.85, r2) * moonUp;
        col = mix(col, albedo * 0.1, (1.0 - lit) * edge * (1.0 - daylight) * 0.75);
        col = mix(col, albedo * 1.05, lit * edge * mix(1.0, 0.55, daylight));
    }
    col += float3(0.45, 0.5, 0.62) * pow(max(md, 0.0), 3600.0) * 0.35 * f.moon.w * (1.0 - daylight) * moonUp;
    return col;
}

// --- fog: a froxel volume -------------------------------------------------
//
// The volume is a grid over the view: x and y across the screen, z in slices whose view depth
// grows exponentially from FOG_NEAR to f.fog.w. fogInject fills each froxel with height fog
// lit by the sun (through one shadow ray: the sun shafts) and by the sky; fogIntegrate
// accumulates in-scattered light and transmittance front to back. A pixel reads the volume at
// its own depth: color times transmittance plus in-scattered light.

constant float FOG_NEAR = 0.3;

static float fogSliceDepth(float s, constant Frame &f) { return FOG_NEAR * pow(f.fog.w / FOG_NEAR, s); }

static float3 applyFog(float3 lit, float viewDepth, float2 pixel, constant Frame &f, texture3d<float> vol) {
    if (f.fog.x <= 0.0) return lit;
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float slice = log(max(viewDepth, FOG_NEAR) / FOG_NEAR) / log(f.fog.w / FOG_NEAR);
    float4 v = vol.sample(s, float3(pixel / f.screen.xy, slice - 0.5 / f.fogGrid.z));
    return lit * v.a + v.rgb;
}

/// How far the ground past the forest has given way to the sky: not at all from the cart, which
/// keeps its horizon, and fully from god's eye, high up and looking down.
static float groundGone(constant Frame &f) {
    return smoothstep(40.0, 120.0, f.camPos.y) * smoothstep(0.5, 0.85, -f.camFwd.y);
}

static float3 finish(float3 lit, float3 world, float2 pixel, constant Frame &f, texture3d<float> vol) {
    lit = applyFog(lit, dot(world - f.camPos.xyz, f.camFwd.xyz), pixel, f, vol);
    return aces(lit * f.params.y);
}

/// Trees.tsx addTreeLight: the tree nearest the rider glows at night in its own color, across its
/// crown and fading from the ground up.
static float3 treeLight(float3 albedo, float3 world, constant Frame &f) {
    if (f.treeGlow.r <= 0.0) return 0.0;
    float across = 1.0 - smoothstep(f.treeAt.z * 0.85, f.treeAt.z * 1.35, length(world.xz - f.treeAt.xy));
    float up = 0.3 + 0.7 * exp(-max(world.y, 0.0) / (f.treeAt.w * 0.9));
    return f.treeGlow.rgb * across * up * albedo;
}

/// The redwood's light with its floodlights (Uplights.tsx useUplitMaterials), finished: part of
/// the fog is lifted off it, so it still reads from across the forest.
static float3 finishRedwood(float3 lit, float3 albedo, float3 world, float2 pixel, constant Frame &f, texture3d<float> vol) {
    lit += f.redwoodGlow.rgb * exp(-max(world.y, 0.0) / f.redwoodGlow.w) * albedo;
    float3 fogged = applyFog(lit, dot(world - f.camPos.xyz, f.camFwd.xyz), pixel, f, vol);
    return aces(mix(fogged, lit, f.redwoodFog.x) * f.params.y);
}

#define FOG_ARG texture3d<float> fogVol [[texture(2)]]

/// True when anything blocks the ray. Leaves and bark (instance mask 1) are opaque and go
/// through the fixed-function intersector. The redwood's needle cards (mask 2) block only where
/// their texture's alpha passes 0.5, as the game's alphaTest does. That query walks the whole
/// scene again, so only rays that pass through the cards' box pay for it.
static bool occluded(ray r, constant Frame &f, TRACE_PARAMS) {
    intersector<triangle_data, instancing> solid;
    solid.accept_any_intersection(true);
    solid.assume_geometry_type(geometry_type::triangle);
    solid.force_opacity(forced_opacity::opaque);
    if (solid.intersect(r, scene, 1).type != intersection_type::none) return true;
    float3 a = (f.cardMin.xyz - r.origin) / r.direction, b = (f.cardMax.xyz - r.origin) / r.direction;
    float3 lo = min(a, b), hi = max(a, b);
    if (max(max3(lo.x, lo.y, lo.z), 0.0) > min(min3(hi.x, hi.y, hi.z), r.max_distance)) return false;
    intersection_params p;
    p.accept_any_intersection(true);
    p.assume_geometry_type(geometry_type::triangle);
    intersection_query<triangle_data, instancing> q(r, scene, 2, p);
    while (q.next()) {
        uint t = q.get_candidate_primitive_id() * 3;
        float2 c = q.get_candidate_triangle_barycentric_coord();
        float2 uv = cardUV[t] * (1.0 - c.x - c.y) + cardUV[t + 1] * c.x + cardUV[t + 2] * c.y;
        if (cardTex.sample(cardSampler, float2(uv.x, 1.0 - uv.y), level(0)).a >= 0.5) q.commit_triangle_intersection();
    }
    return q.get_committed_intersection_type() != intersection_type::none;
}

/// The share of the light that reaches `world` by the shadow maps: the nearest map that holds the
/// point, four filtered taps turned by a per-pixel dither the temporal upscaler averages.
///
/// :param n: The surface's normal on its sunward side, or zero in open air.
static float mapLight(float3 world, float3 n, float2 pixel, constant Frame &f, TRACE_PARAMS) {
    constexpr sampler cmp(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    float turn = 6.2831853 * fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715))) + f.ao.w * 0.618034);
    float2 a = float2(cos(turn), sin(turn)), b = float2(-a.y, a.x);
    for (uint i = 0; i < 4; i++) {
        float texel = f.shadowTexel[i];
        // Off the surface and toward the light by about a texel, and the 16-bit depth's own step.
        float3 p = world + n * (texel * 1.5) + f.sunDir.xyz * (texel * 1.5 + 0.02);
        float3 c = (f.shadowVP[i] * float4(p, 1.0)).xyz;
        if (any(abs(c.xy) > 0.995)) continue;
        float2 uv = c.xy * float2(0.5, -0.5) + 0.5;
        depth2d<float> map = i == 0 ? map0 : i == 1 ? map1 : i == 2 ? map2 : map3;
        float2 px = 1.0 / float2(map.get_width(), map.get_height());
        float lit = 0.0;
        for (uint k = 0; k < 4; k++) {
            float2 o = (k == 0 ? a * 0.5 : k == 1 ? -a * 1.1 : k == 2 ? b * 0.8 : -b * 1.4) * px;
            lit += map.sample_compare(cmp, uv + o, c.z, level(0));
        }
        lit *= 0.25;
        // The cart and the rotors, drawn afresh each frame; the farthest map holds them at rest.
        if (i < 3) lit *= movers.sample_compare(cmp, uv, i, c.z, level(0));
        return lit;
    }
    return 1.0;
}

/// 1 where the sun reaches `world`, 0 where a leaf, needle, twig or trunk is in the way.
/// The ray starts just off the surface on its sunward side, so a leaf never shadows itself.
/// No ray where the answer is never seen: a helper thread's, or, unless light comes `through`
/// the surface, on a side turned from the sun.
static float sunVisible(float3 world, float3 n, bool through, float2 pixel, constant Frame &f, TRACE_PARAMS) {
    if (f.params.z == 0.0) return 1.0;
    float3 L = f.sunDir.xyz;
    if (simd_is_helper_thread() || (!through && dot(n, L) <= 0.0)) return 0.0;
    float side = dot(n, L) >= 0.0 ? 1.0 : -1.0;
    if (useMaps) return mapLight(world, n * side, pixel, f, TRACE);
    float bias = 0.01 + 0.0005 * distance(world, f.camPos.xyz);
    return occluded(ray(world + n * side * bias, L, 0.0, 1000.0), f, TRACE) ? 0.0 : 1.0;
}

/// The share of the hemisphere about `n` open to the sky, by the sky grid, read half a cell off
/// the surface. Past the grid all is open.
static float skyGrid(float3 world, float3 n, constant Frame &f, texture3d<float> vol) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float3 size = float3(vol.get_width(), vol.get_height(), vol.get_depth());
    float3 at = ((world - f.skyGrid.xyz) / f.skyGrid.w + n * 0.5) / size;
    float3 over = max(abs(at - 0.5) - 0.5, 0.0) * size;
    float4 v = mix(vol.sample(s, at), float4(0.0, 0.25, 0.0, 0.5), saturate(max3(over.x, at.y > 0.5 ? over.y : 0.0, over.z)));
    return saturate(v.w + 2.0 * dot(v.xyz, n));
}

struct SkyCellParams {
    float4x4 viewProj;
    float4 dir;         // the direction, and its share of the sky
    float4 grid;        // the grid's low corner, and the width of a cell
    float4 jitter;      // where in each cell to look from; w the depth bias
};

/// Adds one direction of the sky to every cell that sees it: the direction in xyz, its share in w.
kernel void addSky(uint3 id [[thread_position_in_grid]],
                   constant SkyCellParams &c [[buffer(0)]],
                   constant bool &first [[buffer(1)]],
                   depth2d<float> map [[texture(0)]],
                   texture3d<float, access::read_write> vol [[texture(1)]]) {
    constexpr sampler cmp(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    float3 p = c.grid.xyz + (float3(id) + c.jitter.xyz) * c.grid.w;
    float3 at = (c.viewProj * float4(p, 1.0)).xyz;
    float open = any(abs(at.xy) > 1.0) ? 1.0 : map.sample_compare(cmp, at.xy * float2(0.5, -0.5) + 0.5, at.z - c.jitter.w, level(0));
    float4 was = first ? float4(0.0) : vol.read(id);
    vol.write(was + float4(c.dir.xyz, 1.0) * (c.dir.w * open), id);
}

/// Ambient occlusion: the share of the hemisphere about `n` open to the sky within f.ao.y
/// meters, from f.ao.x cosine-weighted rays. The rays turn by a per-pixel dither
/// (interleaved gradient noise) that also turns each frame, so the temporal upscaler averages
/// a few rays a pixel into many. With f.ao.x under 0, from the sky grid (SkyGrid.swift) instead.
///
/// :param reach: The share of f.ao.y the rays go.
static float skyOpen(float3 world, float3 n, float2 pixel, constant Frame &f, TRACE_PARAMS, float reach = 1.0) {
    if (f.ao.x < 0.0) return mix(1.0, skyGrid(world, n, f, skyVol), f.ao.z);
    uint count = uint(f.ao.x);
    if (useMaps || count == 0 || simd_is_helper_thread()) return 1.0;
    float3 t = normalize(abs(n.y) < 0.9 ? cross(n, float3(0, 1, 0)) : cross(n, float3(1, 0, 0)));
    float3 b = cross(n, t);
    float dither = fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715))) + f.ao.w * 0.618034);
    float bias = 0.01 + 0.0005 * distance(world, f.camPos.xyz);
    float3 origin = world + n * bias;
    uint open = 0;
    for (uint i = 0; i < count; i++) {
        float u = (float(i) + dither) / float(count);
        float phi = (float(i) * 2.39996323 + dither * 6.2831853);
        float rad = sqrt(u);
        float3 dir = t * (rad * cos(phi)) + b * (rad * sin(phi)) + n * sqrt(max(0.0, 1.0 - u));
        // The ground is not in the ray scene: a ray heading down meets it at y = 0.
        if (dir.y < 0.0 && origin.y > 0.0 && origin.y / -dir.y < f.ao.y * reach) continue;
        if (dir.y < 0.0 && origin.y <= 0.0) continue;
        if (!occluded(ray(origin, dir, 0.0, f.ao.y * reach), f, TRACE)) open++;
    }
    return mix(1.0, float(open) / float(count), f.ao.z);
}

/// The light of the sky above and the ground below. At night it has more than the dark sky gives,
/// as the game's has, so the forest still reads with no moon; the fog does not take it.
static float3 skyAmbient(float3 n, constant Frame &f) {
    float up = n.y * 0.5 + 0.5;
    float3 night = float3(0.6, 0.75, 1.0) * f.skyLook.w * mix(0.6, 1.0, up);
    // A lightning flash lights the side that faces it (World.tsx's fill light).
    float3 flash = float3(0.81, 0.86, 1.0) * f.flash.w * (0.25 + 0.75 * max(dot(n, f.flash.xyz), 0.0));
    return (mix(f.groundColor.rgb * 0.6, f.skyColor.rgb, up) + night) * 0.35 + flash;
}

/// More light for a book tree's bark out of the sun, or it reads as black. By daylight alone, so a
/// low winter sun or cloud takes none of it and the night has none. The sun takes back less than
/// it gives, so bark full in it changes little and a shadow is never the brighter.
static float3 barkLight(float3 albedo, float3 n, float sun, constant Frame &f) {
    float3 lit = saturate(f.sunColor.rgb * 0.5) * (sun * max(dot(n, f.sunDir.xyz), 0.0));
    return albedo * (f.params.w * f.skySun.w) * (1.0 - lit);
}

/// Lambert sun plus hemisphere ambient scaled by how open the sky is; `translucent` lets
/// back-lit leaves glow.
static float3 light(float3 albedo, float3 n, float3 world, constant Frame &f, float translucent, float sun, float sky) {
    float3 L = f.sunDir.xyz;
    float ndl = dot(n, L);
    float3 direct = f.sunColor.rgb * max(ndl, 0.0) / M_PI_F * sun;
    float3 through = f.sunColor.rgb * max(-ndl, 0.0) / M_PI_F * translucent * sun;
    float3 ambient = skyAmbient(n, f) * sky;
    for (int k = 0; k < 4 && f.pointColor[k].w > 0.0; k++) {
        // three.js's point light: inverse square, cut off smoothly at its range; no shadow, as in the game.
        float3 toL = f.pointPos[k].xyz - world;
        float d2 = max(dot(toL, toL), 0.01), d = sqrt(d2);
        float win = pow(saturate(1.0 - pow(d / f.pointPos[k].w, 4.0)), 2.0);
        direct += f.pointColor[k].rgb * max(dot(n, toL / d), 0.0) * win / d2 / M_PI_F;
    }
    if (f.lampPos.w > 0.0) {
        // three.js's spot light at Cart.tsx's angle 1.2 and penumbra 0.5; no shadow, as in the game.
        float3 toL = f.lampPos.xyz - world;
        float d2 = max(dot(toL, toL), 0.01), d = sqrt(d2);
        float cone = smoothstep(cos(1.2), cos(0.6), -dot(toL / d, f.lampDir.xyz));
        float win = pow(saturate(1.0 - pow(d / f.lampColor.w, 4.0)), 2.0);
        direct += f.lampColor.rgb * max(dot(n, toL / d), 0.0) * cone * win / d2 / M_PI_F;
    }
    return albedo * (direct + through + ambient);
}

/// The share of a high sun the trees' leaves take: all of it, and the tone curve washes the palest
/// ones out. The web forest keeps 0.55 (Trees.tsx LEAF_SUN); the sprays here shade each other, so
/// 0.75 matches it by eye. Moonlight (at most 0.55) and a low sun are left whole.
static float leafSun(constant Frame &f) {
    return mix(1.0, 0.75, smoothstep(0.55, 2.4, f.sunColor.r));
}

// --- sprays ----------------------------------------------------------------

struct LeafOut {
    float4 position [[position]];
    float3 world;
    float3 prev;        // last frame's world position, for motion vectors
    float flap;         // meters the flap moved this point along `normal`
    float3 rest [[function_constant(useMaps)]];   // where the shadow maps hold it
    float3 normal;
    float3 color;
    float needle;       // 1 on an evergreen
};

vertex LeafOut sprayVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                           const device float2 *shape [[buffer(0)]],
                           const device Spray *sprays [[buffer(1)]],
                           const device ProtoLeaf *protos [[buffer(2)]],
                           constant Frame &f [[buffer(3)]],
                           constant SprayDraw &d [[buffer(4)]],
                           const device uint *visible [[buffer(5)]],
                           const device SprayWind *wind [[buffer(6)]]) {
    uint si = visible[d.listBase + iid / d.k];
    Spray s = sprays[si];
    uint r = iid % d.k;
    ProtoLeaf p = protos[s.proto * d.protoN + r];
    // Across a tier the leaves the next one drops shrink away and the rest grow to keep the
    // cover, so a spray reaches the next tier looking as that one draws it: nothing pops.
    float grow = d.leafGrow;
    if (d.nextK > 0 && d.nextK < d.k) {
        float away = max(distance(s.posScale.xyz, f.camPos.xyz) - s.radius, 0.0);
        float stay = 1.0 - clamp(2.0 * log2(max(away, 1e-3) / d.tierStart), 0.0, 1.0);
        if (r >= d.nextK) grow *= stay;
        else if (d.keepCover) grow *= sqrt((float(d.k) - float(d.k - d.nextK) * stay * stay) / float(d.nextK));
    }
    float3 local = float3(shape[vid] * p.scale.xy * grow, 0.0);
    float3 inSpray = p.posShade.xyz + qrot(p.quat, local);
    float3 rest = s.posScale.xyz + s.posScale.w * qrot(s.quat, inSpray);
    float3 n = qrot(s.quat, qrot(p.quat, float3(0, 0, 1)));
    LeafOut o;
    if (useMaps) o.rest = rest;
    o.world = rest;
    o.prev = rest;
    o.flap = 0.0;
    if (f.wind.z + f.wind.w > 0.0) {
        // The spray sways as a whole, as the Forest sways its passage leaf; each leaf flaps
        // about its stalk (the shape's y = -1), phased by its own place in the spray.
        SprayWind w = wind[si];
        float3 center = s.posScale.xyz + s.posScale.w * qrot(s.quat, p.posShade.xyz);
        float reach = (shape[vid].y + 1.0) * 0.5 * s.posScale.w * p.scale.y * grow;
        o.flap = flapAt(center, f.wind.x, w.gust.x) * reach;
        o.world = rest + float3(w.sway.x, 0.0, w.sway.y) + n * o.flap;
        o.prev = rest + float3(w.sway.z, 0.0, w.sway.w) + n * flapAt(center, f.wind.y, w.gust.y) * reach;
    }
    o.position = f.viewProj * float4(o.world, 1.0);
    o.normal = n;
    o.needle = s.color.w < 0.0 ? 1.0 : 0.0;
    // Lighter than the game's dark greens, short of its frosted needles.
    o.color = min(s.color.rgb * (1.0 + o.needle), max(s.color.rgb, 0.3)) * mix(0.35, 1.0, p.posShade.w);
    return o;
}

fragment FragOut leafFragment(LeafOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             TRACE_ARGS, FOG_ARG) {
    float3 n = normalize(in.normal);
    // Rays start where the ray scene holds this leaf (swayed, not flapped), or a flapping leaf
    // shades itself.
    float3 rayFrom = in.world - n * in.flap;
    if (useMaps) rayFrom = in.rest;
    // Two-sided: light the face the camera sees.
    if (dot(n, f.camPos.xyz - in.world) < 0.0) n = -n;
    float sky = skyOpen(rayFrom, n, in.position.xy, f, TRACE);
    // Hardly any of an evergreen's dense crown sees the sky: light scatters in between the needles,
    // or it would be black at night.
    sky = mix(sky, 1.0, 0.6 * in.needle);
    float3 lit = light(in.color, n, in.world, f, 0.45, sunVisible(rayFrom, n, true, in.position.xy, f, TRACE) * leafSun(f), sky);
    lit += treeLight(in.color, in.world, f);
    return out(finish(lit, in.world, in.position.xy, f, fogVol), in.world, in.prev, f);
}

// --- GPU culling ------------------------------------------------------------
//
// One thread per spray: frustum test on its bounding sphere, then a tier by distance.
// Tier t draws the first drawn >> t leaves (at least 1), drawn being the species' own count
// of the protoN in the buffer; leaves per spray fall with projected area,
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
    float wind;         // the wind's strength, this frame or last, whichever is more
    float twigDistance; // meters within which a spray draws its twigs
    float density;      // the season's: a spray shows when its keep value (color.w) is under it
    float complexity;   // the share of the sprays drawn, spread evenly over every tree
    uint buckets;       // a species' buckets: its tiers, then the first tier's near and middle leaves
    uint simple;        // whether the first tier is split so
};

kernel void cullSprays(uint i [[thread_position_in_grid]],
                       const device Spray *sprays [[buffer(0)]],
                       constant CullParams &c [[buffer(1)]],
                       device atomic_uint *args [[buffer(2)]],
                       device uint *visible [[buffer(3)]],
                       const device uint *listBase [[buffer(4)]],
                       const device uint *drawn [[buffer(5)]],
                       device atomic_uint *twigArgs [[buffer(6)]],
                       device uint *twigVisible [[buffer(7)]],
                       const device uint *twigBase [[buffer(8)]],
                       constant float2 *shapeReach [[buffer(9)]]) {
    if (i >= c.sprayCount) return;
    Spray s = sprays[i];
    if (s.color.w >= c.density) return;   // a leaf the season has dropped
    // Golden-ratio steps: any share is spread evenly, and a smaller one is part of a larger.
    if (c.complexity < 1.0 && float(i * 2654435769u) * 0x1p-32 >= c.complexity) return;
    float3 p = s.posScale.xyz;
    // The wind moves a spray up to 0.0126 m per meter of height, and flaps its leaves a little.
    float r = s.radius + c.wind * (0.0126 * max(p.y, 0.0) + 0.1);
    for (uint k = 0; k < 5; k++) {
        if (dot(c.planes[k].xyz, p) + c.planes[k].w < -r) return;
    }
    float d = max(distance(p, c.camPos.xyz) - s.radius, 0.0);
    // Twigs are a centimeter or two thick: past a few tens of meters they are under a pixel.
    if (d < c.twigDistance) {
        uint ts = atomic_fetch_add_explicit(&twigArgs[s.species * 5 + 1], 1, memory_order_relaxed);
        twigVisible[twigBase[s.species] + ts] = i;
    }
    uint t = c.firstTier;
    if (c.lodDistance > 0.0) {
        float ratio = d * d / (c.lodDistance * c.lodDistance);
        if (ratio > 1.0) t += uint(floor(log2(ratio)));
    }
    t = min(t, c.tiers - 1);
    uint k = max(1u, drawn[s.species] >> t);
    uint bucket = s.species * c.buckets + t;
    if (c.simple && t == c.firstTier) {
        // In meters: within x a leaf shows its whole outline, within y the middle one.
        float2 reach = shapeReach[s.species];
        if (d < reach.x) bucket = s.species * c.buckets + c.tiers;
        else if (d < reach.y) bucket = s.species * c.buckets + c.tiers + 1;
    }
    // MTLDrawIndexedPrimitivesIndirectArguments: instanceCount is the second of five words.
    uint slot = atomic_fetch_add_explicit(&args[bucket * 5 + 1], k, memory_order_relaxed) / k;
    visible[listBase[bucket] + slot] = i;
}

// --- spray twigs --------------------------------------------------------------
//
// Each prototype's twigs are one tube mesh in the passage leaf's frame (twigSpray.ts
// sprayTwigMesh), every prototype padded to the same vertex count; one indexed draw a species
// covers the near sprays the cull pass listed. They sway with their spray and carry the
// species' bark. They are not in the ray scene.

struct TwigDraw {
    uint listBase;      // this species' first entry in the twig list
    uint protoVerts;    // vertices per prototype in the buffers
    uint pad0, pad1;
};

struct TwigOut {
    float4 position [[position]];
    float3 world;
    float3 prev;
    float3 normal;
    float2 uv;
};

vertex TwigOut twigVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device packed_float3 *pos [[buffer(0)]],
                          const device packed_float3 *normal [[buffer(1)]],
                          const device float2 *uv [[buffer(2)]],
                          const device Spray *sprays [[buffer(3)]],
                          constant Frame &f [[buffer(4)]],
                          const device uint *visible [[buffer(5)]],
                          const device SprayWind *wind [[buffer(6)]],
                          constant TwigDraw &d [[buffer(7)]]) {
    uint si = visible[d.listBase + iid];
    Spray s = sprays[si];
    uint v = s.proto * d.protoVerts + vid;
    float3 rest = s.posScale.xyz + s.posScale.w * qrot(s.quat, float3(pos[v]));
    TwigOut o;
    o.world = rest;
    o.prev = rest;
    if (f.wind.z + f.wind.w > 0.0) {
        SprayWind w = wind[si];
        o.world += float3(w.sway.x, 0.0, w.sway.y);
        o.prev += float3(w.sway.z, 0.0, w.sway.w);
    }
    o.position = f.viewProj * float4(o.world, 1.0);
    o.normal = qrot(s.quat, float3(normal[v]));
    o.uv = uv[v];
    return o;
}

fragment FragOut twigFragment(TwigOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             constant MeshDraw &d [[buffer(1)]],
                             TRACE_ARGS, FOG_ARG,
                             texture2d<float> tex [[texture(0)]],
                             sampler smp [[sampler(0)]]) {
    float3 albedo = d.color.rgb * tex.sample(smp, in.uv).rgb;
    float3 n = normalize(in.normal);
    float sun = sunVisible(in.world, n, false, in.position.xy, f, TRACE);
    float3 lit = light(albedo, n, in.world, f, 0.0, sun, skyOpen(in.world, n, in.position.xy, f, TRACE));
    lit += treeLight(albedo, in.world, f) + barkLight(albedo, n, sun, f);
    return out(finish(lit, in.world, in.position.xy, f, fogVol), in.world, in.prev, f);
}

// --- wind in the ray scene ---------------------------------------------------
//
// Once per spray per frame: its sway and gust, now and last frame, for the spray vertex
// shader; and, with a ray scene, its instance moved by the sway (the sprays are the first
// MTLAccelerationStructureInstanceDescriptors), which a refit of the instance structure follows.

struct InstanceDescriptor {
    packed_float3 columns[4];
    uint options;
    uint mask;
    uint intersectionFunctionTableOffset;
    uint accelerationStructureIndex;
};

kernel void swaySprays(uint i [[thread_position_in_grid]],
                       const device Spray *sprays [[buffer(0)]],
                       device InstanceDescriptor *instances [[buffer(1)]],
                       constant Frame &f [[buffer(2)]],
                       constant uint2 &countRays [[buffer(3)]],
                       device SprayWind *wind [[buffer(4)]],
                       constant float2 &season [[buffer(5)]]) {
    if (i >= countRays.x) return;
    Spray s = sprays[i];
    float3 passage = s.posScale.xyz - float3(0, s.lift, 0);
    float3 now = swayAt(passage, f.wind.x, f.wind.z), prev = swayAt(passage, f.wind.y, f.wind.w);
    wind[i].sway = float4(now.x, now.z, prev.x, prev.z);
    wind[i].gust = float4(gustAt(passage, f.wind.x) * f.wind.z, gustAt(passage, f.wind.y) * f.wind.w, 0, 0);
    if (countRays.y == 0) return;
    instances[i].columns[3] = packed_float3(s.posScale.xyz + now);
    // After a season change: a leaf the season drops shrinks to a speck, so it casts no shadow,
    // and one it keeps gets back its rotation and scale (RayScene builds the same matrix). Not to
    // nothing: a matrix with no inverse spoils the refit, and the kept leaves near it are lost.
    if (season.y != 0) {
        float k = s.color.w >= season.x ? 0.001 * s.posScale.w : s.posScale.w;
        instances[i].columns[0] = packed_float3(qrot(s.quat, float3(1, 0, 0)) * k);
        instances[i].columns[1] = packed_float3(qrot(s.quat, float3(0, 1, 0)) * k);
        instances[i].columns[2] = packed_float3(qrot(s.quat, float3(0, 0, 1)) * k);
    }
}

// --- the redwood's needle cards -------------------------------------------

struct CardOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float3 color;
};

vertex CardOut cardVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device packed_float3 *pos [[buffer(0)]],
                          const device float2 *uv [[buffer(1)]],
                          const device Card *cards [[buffer(2)]],
                          constant Frame &f [[buffer(3)]]) {
    Card c = cards[iid];
    float3 world = c.pos.xyz + qrot(c.quat, float3(pos[vid]) * c.scale.xyz);
    CardOut o;
    o.position = f.viewProj * float4(world, 1.0);
    o.world = world;
    o.normal = qrot(c.quat, float3(0, 1, 0));   // the card lies in its x-z plane
    o.uv = uv[vid];
    o.color = c.color.rgb;
    return o;
}

fragment FragOut cardFragment(CardOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             TRACE_ARGS, FOG_ARG) {
    float4 t = cardTex.sample(cardSampler, float2(in.uv.x, 1.0 - in.uv.y));
    if (t.a < 0.5) discard_fragment();
    float3 n = normalize(in.normal);
    if (dot(n, f.camPos.xyz - in.world) < 0.0) n = -n;
    float3 lit = light(in.color * t.rgb, n, in.world, f, 0.45, sunVisible(in.world, n, true, in.position.xy, f, TRACE),
                       skyOpen(in.world, n, in.position.xy, f, TRACE));
    return out(finishRedwood(lit, in.color * t.rgb, in.world, in.position.xy, f, fogVol), 1.0, in.world, f);
}

// --- floor litter: grass tufts, rocks and fallen leaves (forestFloor.ts) ---
//
// Each is one mesh instanced with a position, rotation, scale and color each (the Card
// layout). Grass is vertex-shaded, two-sided and sways; rocks are textured and cast shadows.
// Fallen leaves (LeafFall) are vertex-shaded and two-sided like grass but lie still; one lies
// once its spray's keep (scale.w) is at or past the season's density, and while its own
// share (color.w) is within the share still lying (LeafFall.lying).

struct LitterOut {
    float4 position [[position]];
    float3 world;
    float3 prev;
    float3 normal;
    float2 uv;
    float3 color;
};

/// Environment.tsx ForestFloor's grass sway, in the tuft's own frame: more toward the tip.
static float3 tuftSway(float3 local, float3 at, float t, float strength) {
    float ph = at.x * 0.21 + at.z * 0.17;
    float bend = local.y * local.y * strength;
    return local + float3(sin(t * 2.1 + ph) * 0.12 * bend, 0.0, cos(t * 1.7 + ph) * 0.07 * bend);
}

vertex LitterOut litterVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                              const device packed_float3 *pos [[buffer(0)]],
                              const device packed_float3 *normal [[buffer(1)]],
                              const device float2 *uv [[buffer(2)]],
                              const device packed_float3 *shade [[buffer(3)]],
                              const device Card *items [[buffer(4)]],
                              constant Frame &f [[buffer(5)]],
                              constant uint &grass [[buffer(6)]],
                              constant float2 &fall [[buffer(7)]]) {
    Card c = items[iid];
    LitterOut o;
    if (grass == 2 && (c.scale.w < fall.x || c.color.w > fall.y)) {
        // Still on its tree, or not this season's: out of the view.
        o.position = float4(2.0, 2.0, 2.0, 1.0);
        o.world = o.prev = o.normal = o.color = float3(0.0);
        o.uv = float2(0.0);
        return o;
    }
    float3 local = float3(pos[vid]), before = local;
    if (grass == 2) {
        // Fallen leaves shrink away from 50 to 70 m, where a cluster is a few pixels: no edge to pop.
        float far = 1.0 - smoothstep(50.0, 70.0, distance(c.pos.xz, f.camPos.xz));
        local *= far;
        before = local;
    }
    if (grass == 1) {
        before = tuftSway(local, c.pos.xyz, f.wind.y, f.wind.w);
        local = tuftSway(local, c.pos.xyz, f.wind.x, f.wind.z);
    }
    o.world = c.pos.xyz + qrot(c.quat, local * c.scale.xyz);
    o.prev = c.pos.xyz + qrot(c.quat, before * c.scale.xyz);
    o.position = f.viewProj * float4(o.world, 1.0);
    o.normal = qrot(c.quat, float3(normal[vid]) / c.scale.xyz);
    o.uv = grass != 0 ? float2(0.0) : uv[vid];
    o.color = c.color.rgb * (grass != 0 ? float3(shade[vid]) : float3(1.0));
    return o;
}

fragment FragOut litterFragment(LitterOut in [[stage_in]],
                               constant Frame &f [[buffer(0)]],
                               constant uint &grass [[buffer(1)]],
                               TRACE_ARGS, FOG_ARG,
                               texture2d<float> tex [[texture(0)]],
                               sampler smp [[sampler(0)]]) {
    float3 albedo = in.color;
    if (grass == 0) albedo *= tex.sample(smp, in.uv).rgb;
    float3 n = normalize(in.normal);
    if (grass != 0 && dot(n, f.camPos.xyz - in.world) < 0.0) n = -n;
    float3 lit = light(albedo, n, in.world, f, 0.0, sunVisible(in.world, n, false, in.position.xy, f, TRACE),
                       skyOpen(in.world, n, in.position.xy, f, TRACE));
    return out(finish(lit, in.world, in.position.xy, f, fogVol), in.world, in.prev, f);
}

// --- meshes: bark, roads, grove grounds, ground ----------------------------

struct MeshOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float alpha;
};

/// Copy `i` of `n` round the hub.
static float3 roundHub(float3 v, uint i, uint n) {
    if (i == 0) return v;
    float a = 2.0 * M_PI_F * float(i) / float(n), c = cos(a), s = sin(a);
    return float3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
}

vertex MeshOut meshVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device packed_float3 *pos [[buffer(0)]],
                          const device packed_float3 *normal [[buffer(1)]],
                          const device float2 *uv [[buffer(2)]],
                          const device float *alpha [[buffer(3)]],
                          constant Frame &f [[buffer(4)]],
                          constant MeshDraw &d [[buffer(5)]]) {
    MeshOut o;
    float3 w = roundHub(float3(pos[vid]), iid, d.pad1);
    o.position = f.viewProj * float4(w, 1.0);
    o.world = w;
    o.normal = d.mode == 0 ? roundHub(float3(normal[vid]), iid, d.pad1) : float3(0, 1, 0);
    o.uv = uv[vid] * d.uvScale;
    o.alpha = d.mode == 2 || d.mode == 5 ? alpha[vid] : 1.0;
    return o;
}

/// Three copies of a floor photo, each shifted and turned at random by the corner of a triangle
/// grid it belongs to, so its repeat does not show (Heitz and Neyret's by-example noise; the
/// sharpened blend is Mikkelsen's hex tiling).
struct FloorTiles {
    float2 uv[3], dx[3], dy[3];
    /// Each copy's turn, as a cosine and sine.
    float2 turn[3];
    float3 weight;
};

static FloorTiles floorTiles(float2 uv) {
    FloorTiles t;
    float2 dx = dfdx(uv), dy = dfdy(uv), p = uv * 3.4641016;
    float2 skew = float2(p.x - 0.57735027 * p.y, 1.1547005 * p.y), cell = floor(skew), q = skew - cell;
    float rest = 1.0 - q.x - q.y;
    bool upper = rest < 0.0;
    t.weight = upper ? float3(-rest, 1.0 - q.y, 1.0 - q.x) : float3(rest, q.y, q.x);
    float2 corner[3] = {cell + (upper ? float2(1, 1) : float2(0, 0)), cell + (upper ? float2(1, 0) : float2(0, 1)),
                        cell + (upper ? float2(0, 1) : float2(1, 0))};
    for (int k = 0; k < 3; k++) {
        uint h = uint(int(corner[k].x)) * 0x9E3779B1u ^ uint(int(corner[k].y)) * 0x85EBCA77u;
        h = (h ^ (h >> 15)) * 0x2C1B3C6Du;
        h = (h ^ (h >> 12)) * 0x297A2D39u;
        h ^= h >> 15;
        float angle = float(h & 1023u) * (2.0 * M_PI_F / 1024.0);
        float2 c = float2(cos(angle), sin(angle)), shift = float2(h >> 10 & 2047u, h >> 21) / 2048.0;
        float2x2 turn = float2x2(float2(c.x, c.y), float2(-c.y, c.x));
        t.uv[k] = turn * uv + shift;
        t.dx[k] = turn * dx;
        t.dy[k] = turn * dy;
        t.turn[k] = c;
    }
    return t;
}

/// The photo's color; leaves in `t.weight` how much of each copy shows, for the normal map.
static float3 floorColor(texture2d<float> tex, sampler smp, thread FloorTiles &t) {
    float3 c[3], w = pow(t.weight, 7.0);
    for (int k = 0; k < 3; k++) {
        c[k] = tex.sample(smp, t.uv[k], gradient2d(t.dx[k], t.dy[k])).rgb;
        w[k] *= mix(1.0, dot(c[k], float3(0.2126, 0.7152, 0.0722)), 0.6);
    }
    t.weight = w / (w.x + w.y + w.z);
    return c[0] * t.weight.x + c[1] * t.weight.y + c[2] * t.weight.z;
}

fragment FragOut meshFragment(MeshOut in [[stage_in]],
                             constant Frame &f [[buffer(0)]],
                             constant MeshDraw &d [[buffer(1)]],
                             TRACE_ARGS, FOG_ARG,
                             texture2d<float> tex [[texture(0)]],
                             texture2d<float> normalMap [[texture(4)]],
                             texture2d<float> glow [[texture(5)]],
                             texture2d<float> litter [[texture(6)]],
                             sampler smp [[sampler(0)]]) {
    if (d.mode == 8) {
        FragOut o;
        o.color = float4(d.emissive.rgb * tex.sample(smp, in.uv).r * f.params.y, 0.0);
        o.motion = float2(0.0);
        return o;
    }
    float3 albedo = d.color.rgb;
    float3 n = normalize(in.normal);
    if (d.mode == 0) albedo *= tex.sample(smp, in.uv).rgb;
    float alpha = in.alpha * d.color.a;
    if (d.mode == 6) {
        float4 t = tex.sample(smp, in.uv);
        albedo *= t.rgb / max(t.a, 1e-4);
        alpha *= t.a;
    }
    if (d.mode == 3 || d.mode == 5) {
        // The game's ground (Environment.tsx useGroundTexture): a photographed 2 m square of
        // litter at its true size, times the season's ground color. v runs as three.js's flipped
        // image does. Its bump comes from the photo's brightness, as the game's bumpMap.
        float2 uv = float2(in.world.x, -in.world.z) / d.uvScale;
        const float3 luma = float3(0.2126, 0.7152, 0.0722);
        FloorTiles tiles = floorTiles(uv);
        float3 photo = floorColor(tex, smp, tiles);
        if (d.floorMix.x > 0.0) {
            // The summer floor, at its own size, under the litter still to come down.
            FloorTiles other = floorTiles(float2(in.world.x, -in.world.z) / d.floorMix.y);
            photo = mix(photo, floorColor(glow, smp, other), d.floorMix.x);
        }
        if (d.floorMix.z > 0.0) {
            // The fallen leaves' hue (the litter map), at the photo's own light and dark.
            float2 at = saturate(float2(in.world.x, in.world.z) / (2.0 * d.floorMix.w) + 0.5);
            float4 lm = litter.sample(smp, at);
            float3 hue = lm.rgb / max(dot(lm.rgb, luma), 1e-3);
            photo = mix(photo, dot(photo, luma) * hue, 0.6 * lm.a * d.floorMix.z);
        }
        if (d.pad1 == 1) {
            // About the photo's mean (its last mip), at a third of the contrast: litter under snow.
            float mean = dot(tex.sample(smp, uv, level(16.0)).rgb, luma);
            photo = float3(mix(1.0, min(dot(photo, luma) / max(mean, 1e-3), 2.0), 0.33));
        }
        albedo *= photo;
        if (d.pad0 == 1) {
            // The map leans a little as a whole (its last mip). Only the detail is turned, or the
            // copies would differ in brightness.
            float2 lean = normalMap.sample(smp, uv, level(16.0)).xy * 2.0 - 1.0;
            n = float3(lean.x, 0.0, lean.y);
            for (int k = 0; k < 3; k++) {
                float3 m = normalMap.sample(smp, tiles.uv[k], gradient2d(tiles.dx[k], tiles.dy[k])).xyz * 2.0 - 1.0;
                m.xy -= lean;
                // Turned back from the copy's axes; green points up the image, along +z.
                float2 c = tiles.turn[k];
                n += tiles.weight[k] * float3(c.x * m.x - c.y * m.y, m.z, c.y * m.x + c.x * m.y);
            }
            n = normalize(n);
        } else {
        float texel = 1.0 / float(tex.get_width());
        float hx = 0.0, hz = 0.0;
        for (int k = 0; k < 3; k++) {
            float2 c = tiles.turn[k] * texel, at = tiles.uv[k];
            gradient2d g = gradient2d(tiles.dx[k], tiles.dy[k]);
            float2 x = c, z = float2(c.y, -c.x);
            hx += tiles.weight[k] * dot(tex.sample(smp, at + x, g).rgb - tex.sample(smp, at - x, g).rgb, luma);
            hz += tiles.weight[k] * dot(tex.sample(smp, at + z, g).rgb - tex.sample(smp, at - z, g).rgb, luma);
        }
        // Rise over run in meters, for a litter layer about 5 mm deep.
        float run = 2.0 * texel * d.uvScale;
        n = normalize(float3(-hx * 0.005 / run, 1.0, -hz * 0.005 / run));
        }
        // Snow lies smooth over the litter: a quarter of its bumps. Under a low sun at dawn and dusk
        // the litter's full bumps turn single pixels from the light, and they crawl as the cart moves.
        if (d.pad1 == 1) n = normalize(mix(float3(0.0, 1.0, 0.0), n, 0.25));
    }
    if (d.mode == 4) {
        // The game's brick (World.tsx brickMaterial): planar uvs on flat ground, so the tangent
        // is +x and the image's up is +z. OpenGL normal map: green points up the image.
        float2 uv = float2(in.uv.x, -in.uv.y);
        albedo *= tex.sample(smp, uv).rgb;
        float3 m = normalMap.sample(smp, uv).xyz * 2.0 - 1.0;
        n = normalize(float3(m.x, m.z, m.y));
    }
    // On snow the one ray a pixel reaches a twentieth as far (5 m): out in the open a ray that
    // finds a far grove darkens a lone pixel, and on pale snow under a low sun those pixels sparkle.
    // What stands close, a trunk or a curb, still shades it. Bare ground keeps the full reach, or
    // the shade under the trees turns pale.
    bool snow = (d.mode == 3 || d.mode == 5) && d.pad1 == 1;
    float open = skyOpen(in.world, n, in.position.xy, f, TRACE, snow ? 0.05 : 1.0);
    // Nothing stands near them to throw light back, and their dark paint would read as black.
    if (d.mode == 0 && d.pad0 == 3) open *= 2.5;
    float sun = sunVisible(in.world, n, false, in.position.xy, f, TRACE);
    float3 lit = light(albedo, n, in.world, f, 0.0, sun, open);
    if (d.mode == 0 && d.pad0 == 2) return out(finishRedwood(lit, albedo, in.world, in.position.xy, f, fogVol), alpha, in.world, f);
    if (d.mode == 0 && d.pad0 == 1) lit += treeLight(albedo, in.world, f) + barkLight(albedo, n, sun, f);
    lit += d.emissive.rgb * (d.emissive.w > 0.5 ? glow.sample(smp, in.uv).rgb : float3(1.0));
    float3 shown = finish(lit, in.world, in.position.xy, f, fogVol);
    if (d.mode == 3) {
        float r = length(in.uv) / d.uvScale, soft = max(fwidth(r), 0.002);
        float3 sky = applyFog(mix(f.horizon.rgb, f.fogTint.rgb, f.weather.y), f.fog.w * 2.0, in.position.xy, f, fogVol);
        shown = mix(shown, aces(sky * f.params.y), smoothstep(1.0 - soft, 1.0 + soft, r) * groundGone(f));
    }
    return out(shown, alpha, in.world, f);
}

// --- exhibits (export_exhibits.mjs): the game's MeshStandardMaterial, moved by their groups ---

struct ExhibitDraw {
    float4x4 model;     // this part's group, this frame (identity for still parts)
    float4x4 prevModel; // and last frame, for motion vectors
    float4 color;       // linear rgb, opacity
    float4 emissive;    // linear rgb
    float4 uplight;     // the game's floodlight: linear rgb times strength, w its 1/e height in meters
    float2 normalScale;
    float metalness, roughness;
    uint flags;         // 1 color map, 2 normal map, 4 metal-rough map (g rough, b metal), 8 unlit, 16 added light,
                        // 32 with 8: shown as its own color, with no fog or tone curve (three.js fog and toneMapped false)
    uint pad0, pad1, pad2;
};

struct ExhibitOut {
    float4 position [[position]];
    float3 world;
    float3 prev;
    float3 normal;
    float2 uv;
};

vertex ExhibitOut exhibitVertex(uint vid [[vertex_id]],
                                const device packed_float3 *pos [[buffer(0)]],
                                const device packed_float3 *normal [[buffer(1)]],
                                const device float2 *uv [[buffer(2)]],
                                constant Frame &f [[buffer(4)]],
                                constant ExhibitDraw &d [[buffer(5)]]) {
    float4 p = float4(float3(pos[vid]), 1.0);
    ExhibitOut o;
    o.world = (d.model * p).xyz;
    o.prev = (d.prevModel * p).xyz;
    o.position = f.viewProj * float4(o.world, 1.0);
    // Divided by the squared scale, as three.js does its instances: right for the Wheel's stretched studs.
    float3 scale2 = float3(length_squared(d.model[0].xyz), length_squared(d.model[1].xyz), length_squared(d.model[2].xyz));
    o.normal = (d.model * float4(float3(normal[vid]) / scale2, 0.0)).xyz;
    o.uv = d.flags & 7 ? uv[vid] : float2(0.0);
    return o;
}

/// GGX specular for the sun, and the sky in the reflection, blurred toward the hemisphere's
/// ambient as the surface roughens; the game's envMap was a painted sky, this is the real one.
fragment FragOut exhibitFragment(ExhibitOut in [[stage_in]], bool front [[front_facing]],
                                 constant Frame &f [[buffer(0)]],
                                 constant ExhibitDraw &d [[buffer(1)]],
                                 TRACE_ARGS, FOG_ARG,
                                 texture2d<float> tex [[texture(0)]],
                                 texture2d<float> moonMap [[texture(3)]],
                                 texture2d<float> normalMap [[texture(4)]],
                                 texture2d<float> metalRough [[texture(6)]],
                                 sampler smp [[sampler(0)]]) {
    float3 albedo = d.color.rgb;
    if (d.flags & 1) albedo *= tex.sample(smp, in.uv).rgb;
    if (d.flags & 16) {
        FragOut o;
        o.color = float4(albedo * d.color.a * f.params.y, 0.0);
        o.motion = float2(0.0);
        return o;
    }
    if (d.flags & 8) {
        // Its opacity counts only where the pipeline blends (the lantern trail).
        FragOut o = out(d.flags & 32 ? albedo : finish(albedo, in.world, in.position.xy, f, fogVol), in.world, in.prev, f);
        o.color.a = d.color.a;
        return o;
    }
    float3 n = normalize(in.normal);
    if (!front) n = -n;
    if (d.flags & 2) {
        // three.js perturbNormal2Arb: the tangent frame from screen derivatives, no tangents needed.
        // Metal's y runs down the screen and GLSL's up, so dfdy is negated to match.
        float3 q0 = dfdx(in.world), q1 = -dfdy(in.world);
        float2 st0 = dfdx(in.uv), st1 = -dfdy(in.uv);
        float3 q1perp = cross(q1, n), q0perp = cross(n, q0);
        float3 T = q1perp * st0.x + q0perp * st1.x;
        float3 B = q1perp * st0.y + q0perp * st1.y;
        float det = max(dot(T, T), dot(B, B));
        float scale = det == 0.0 ? 0.0 : rsqrt(det);
        float3 m = normalMap.sample(smp, in.uv).xyz * 2.0 - 1.0;
        m.xy *= d.normalScale * (front ? 1.0 : -1.0);
        n = normalize(T * (m.x * scale) + B * (m.y * scale) + n * m.z);
    }
    float metal = d.metalness, rough = d.roughness;
    if (d.flags & 4) {
        float4 mr = metalRough.sample(smp, in.uv);
        rough *= mr.g;
        metal *= mr.b;
    }
    float sun = sunVisible(in.world, n, false, in.position.xy, f, TRACE);
    float sky = skyOpen(in.world, n, in.position.xy, f, TRACE);
    float3 lit = light(albedo * (1.0 - metal), n, in.world, f, 0.0, sun, sky);

    float3 V = normalize(f.camPos.xyz - in.world), L = f.sunDir.xyz, H = normalize(V + L);
    float3 F0 = mix(float3(0.04), albedo, metal);
    float a = max(rough * rough, 0.002), a2 = a * a;
    float ndh = max(dot(n, H), 0.0), ndl = max(dot(n, L), 0.0), ndv = max(dot(n, V), 1e-3);
    float D = a2 / (M_PI_F * pow(ndh * ndh * (a2 - 1.0) + 1.0, 2.0));
    float k = a * 0.5;
    float G = ndl / (ndl * (1.0 - k) + k) * ndv / (ndv * (1.0 - k) + k);
    float3 F = F0 + (1.0 - F0) * pow(1.0 - max(dot(H, V), 0.0), 5.0);
    lit += D * G * F / (4.0 * ndl * ndv + 1e-4) * f.sunColor.rgb * ndl * sun;
    float3 R = reflect(-V, n);
    float3 ambient = skyAmbient(n, f);
    float3 mirror = R.y >= 0.0 ? skyAt(R, f, moonMap) * 0.35 : f.groundColor.rgb * 0.6 * 0.35;
    float3 Fr = F0 + (max(float3(1.0 - rough), F0) - F0) * pow(1.0 - ndv, 5.0);
    // Half the sky's occlusion: one AO ray a pixel is noisy, and a mirror shows it plainly.
    lit += mix(mirror, ambient, rough) * Fr * mix(1.0, sky, 0.5);

    lit += d.emissive.rgb;
    lit += d.uplight.rgb * exp(-max(in.world.y, 0.0) / max(d.uplight.w, 1e-3)) * albedo;
    return out(finish(lit, in.world, in.position.xy, f, fogVol), in.world, in.prev, f);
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

fragment FragOut skyFragment(SkyOut in [[stage_in]], constant Frame &f [[buffer(0)]], FOG_ARG,
                             texture2d<float> moonMap [[texture(3)]]) {
    float4 h = f.invViewProj * float4(in.ndc, 0.5, 1.0);
    float3 dir = normalize(h.xyz / h.w - f.camPos.xyz);
    // The sky stands behind the whole volume.
    float3 sky = applyFog(skyAt(dir, f, moonMap), f.fog.w * 2.0, in.position.xy, f, fogVol);
    return out(aces(sky * f.params.y), 1.0, f.camPos.xyz + dir * 1.0e5, f);
}

// --- stars: the Yale Bright Star catalog as points (Environment.tsx) ---------

struct StarOut {
    float4 position [[position]];
    float size [[point_size]];
    float3 color;
};

/// Brighter stars are bigger and stronger; twilight washes out the faint ones first; the air
/// dims them near the horizon; the moon's disc and the clouds hide the ones behind them. A planet
/// (tint.w 1) is a little larger and stronger than a star.
vertex StarOut starVertex(uint vid [[vertex_id]], const device float4 *star [[buffer(0)]],
                          const device float4 *tint [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    float3 d = star[vid].xyz;
    float mag = star[vid].w;
    float bright = clamp(6.0 - mag, 0.0, 7.5);
    bool planet = tint[vid].w > 0.5;
    float level = (planet ? clamp(0.6 + 0.12 * bright, 0.6, 1.15) : clamp(0.45 + 0.13 * bright, 0.45, 1.0)) * smoothstep(0.0, 0.12, d.y)
                * smoothstep(f.skyLook.z + 0.6, f.skyLook.z - 0.6, mag) * f.skyLook.y * (1.0 - cloudsAt(d, f).x);
    if (f.moon.y > -0.03) level *= step(dot(d, f.moon.xyz), cos(MOON_R * 1.15));
    StarOut o;
    // A direction, w 0: at infinity, so it turns with the camera and never moves with it.
    o.position = level > 0.0 ? f.viewProj * float4(d, 0.0) : float4(0.0, 0.0, -1.0, 1.0);
    // The game's sizes are CSS pixels on a 2x screen; this is a 900-point-high window's worth,
    // never under 1.5 render pixels, so the temporal upscaler's jitter cannot lose a star.
    o.size = max((planet ? clamp(2.0 + 0.8 * bright, 2.0, 8.0) : clamp(1.3 + 0.7 * bright, 1.3, 6.0)) * f.screen.y / 900.0, 1.5);
    o.color = tint[vid].rgb * level;
    return o;
}

/// Meteors.swift MeteorDraw: the trail runs along a great circle from angle start.w to along.w.
struct Meteor {
    float4 start;
    float4 along;
    float4 color;   // w: the head's size
    float4 before;  // the two angles last frame
};

struct MeteorOut {
    float4 position [[position]];
    float size [[point_size]];
    float3 color;
    float2 motion;
};

/// A meteor's trail as 64 points, tail to head (MeteorSky.tsx), dimmed near the horizon and hidden
/// by the clouds like the stars.
vertex MeteorOut meteorVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                            const device Meteor *meteors [[buffer(0)]], constant Frame &f [[buffer(2)]]) {
    Meteor m = meteors[iid];
    float t = float(vid) / 63.0, a = mix(m.start.w, m.along.w, t);
    float3 d = m.start.xyz * cos(a) + m.along.xyz * sin(a);
    MeteorOut o;
    o.position = f.viewProj * float4(d, 0.0);
    // Without its motion the temporal upscaler dims the head.
    float b = mix(m.before.x, m.before.y, t);
    float4 c = f.curViewProj * float4(d, 0.0), p = f.prevViewProj * float4(m.start.xyz * cos(b) + m.along.xyz * sin(b), 0.0);
    o.motion = c.w > 0.0 && p.w > 0.0 ? (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5) : float2(0.0);
    o.size = max(m.color.w * (0.5 + 0.5 * t) * f.screen.y / 900.0, 1.5);
    o.color = m.color.rgb * t * t * smoothstep(0.0, 0.12, d.y) * (1.0 - cloudsAt(d, f).x);
    return o;
}

struct StarFrag {
    float4 color [[color(0)]];
};

static float3 pointLight(float3 color, float2 pc, float4 position, constant Frame &f, texture3d<float> fogVol) {
    float a = smoothstep(1.0, 0.0, length(pc - 0.5) * 2.0);
    float3 c = color * a * a;
    if (f.fog.x > 0.0) {
        // Seen through the fog as the sky is: its transmittance at the sky's depth.
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        c *= fogVol.sample(s, float3(position.xy / f.screen.xy, 1.0 - 0.5 / f.fogGrid.z)).a;
    }
    return c;
}

fragment StarFrag starFragment(StarOut in [[stage_in]], float2 pc [[point_coord]], constant Frame &f [[buffer(0)]], FOG_ARG) {
    return { float4(pointLight(in.color, pc, in.position, f, fogVol), 0.0) };
}

struct MeteorFrag {
    float4 color [[color(0)]];
    float2 motion [[color(1)]];
};

fragment MeteorFrag meteorFragment(MeteorOut in [[stage_in]], float2 pc [[point_coord]], constant Frame &f [[buffer(0)]], FOG_ARG) {
    return { float4(pointLight(in.color, pc, in.position, f, fogVol), 0.0), in.motion };
}

/// Fireworks.swift Spark.
struct Spark {
    float4 from;    // w: when it sets off
    float4 way;     // w: its size, over 0 for a climbing shell, from -5 to 0 for glitter
    float4 color;   // w: how long it lives
};

static bool isGlitter(Spark s) { return s.way.w < 0.0 && s.way.w > -5.0; }

static float3 sparkAt(Spark s, float age) {
    // A shell slows to its burst; a spark slows in the air, so the burst holds its round shape, and falls,
    // glitter at 20 m a second in the end.
    if (s.way.w > 0.0) return s.from.xyz + s.way.xyz * (1.0 - pow(1.0 - age / s.color.w, 2.0));
    float fall = isGlitter(s) ? -20.0 * (age - 1.0 + exp(-age)) : 1.715 * s.way.w * age * age;
    return s.from.xyz + s.way.xyz * (1.0 - exp(-1.6 * age)) / 1.6 + float3(0.0, fall, 0.0);
}

/// A spark and its tail: where it was over the last moments, fainter and smaller going back.
///
/// :param time: Seconds into the volley, now and last frame.
vertex MeteorOut sparkVertex(uint vid [[vertex_id]], uint iid [[instance_id]], const device Spark *sparks [[buffer(0)]],
                             constant float2 &time [[buffer(1)]], constant Frame &f [[buffer(2)]], constant uint &tail [[buffer(3)]]) {
    Spark s = sparks[iid];
    float back = float(vid) / float(tail), lag = back * (s.way.w > 0.0 ? 0.12 : 0.2);
    float age = time.x - s.from.w, a = age - lag;
    MeteorOut o;
    float3 at = sparkAt(s, max(a, 0.0));
    // Not yet, over, or fallen to the ground.
    if (age < 0.0 || age > s.color.w || a < 0.0 || at.y < 0.0) {
        o.position = float4(0.0, 0.0, -1.0, 1.0);
        o.size = 0.0;
        o.color = float3(0.0);
        o.motion = float2(0.0);
        return o;
    }
    o.position = f.viewProj * float4(at, 1.0);
    float4 c = f.curViewProj * float4(at, 1.0), p = f.prevViewProj * float4(sparkAt(s, max(a + time.y - time.x, 0.0)), 1.0);
    o.motion = c.w > 0.0 && p.w > 0.0 ? (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5) : float2(0.0);
    float fade = 1.0 - age / s.color.w, level = s.way.w > 0.0 ? 1.0 : fade * fade;
    if (isGlitter(s)) level = min(1.0, 3.0 * fade) * (0.2 + 1.3 * pow(0.5 + 0.5 * sin(age * (14.0 + fmod(abs(s.way.x) * 7.0, 10.0)) + s.way.z * 5.0), 4.0));
    // Bright enough to show by day; white-hot as it bursts.
    float3 color = mix(s.color.rgb, float3(1.0, 0.9, 0.75), s.way.w > 0.0 ? 0.0 : exp(-9.0 * age) * 0.6);
    o.size = clamp(260.0 * abs(s.way.w) / c.w, 1.5, 8.0) * (1.0 - 0.6 * back) * f.screen.y / 900.0;
    o.color = color * level * (1.0 - back) * (1.0 - back) * 3.0;
    return o;
}

fragment MeteorFrag sparkFragment(MeteorOut in [[stage_in]], float2 pc [[point_coord]], constant Frame &f [[buffer(0)]], FOG_ARG) {
    float a = smoothstep(1.0, 0.0, length(pc - 0.5) * 2.0);
    // The fog's own light is already there.
    float3 lit = applyFog(in.color * a * a, 1.0 / in.position.w, in.position.xy, f, fogVol) - applyFog(float3(0.0), 1.0 / in.position.w, in.position.xy, f, fogVol);
    return { float4(lit, 0.0), in.motion };
}

/// DroneShow.swift Light.
struct Drone {
    float4 at;
    float4 was;     // last frame
    float4 color;
};

/// A drone of the show (DroneShow.tsx): shown as its own color, with no fog or tone curve.
vertex MeteorOut droneVertex(uint vid [[vertex_id]], const device Drone *drones [[buffer(0)]], constant Frame &f [[buffer(1)]]) {
    float4 at = float4(drones[vid].at.xyz, 1.0);
    MeteorOut o;
    o.position = f.viewProj * at;
    float4 c = f.curViewProj * at, p = f.prevViewProj * float4(drones[vid].was.xyz, 1.0);
    o.motion = c.w > 0.0 && p.w > 0.0 ? (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5) : float2(0.0);
    o.size = clamp(730.0 / max(c.w, 0.01), 7.0, 19.0) * f.screen.y / 900.0;
    o.color = drones[vid].color.rgb;
    return o;
}

fragment MeteorFrag droneFragment(MeteorOut in [[stage_in]], float2 pc [[point_coord]]) {
    // A small bright core in a faint glow.
    float d = length(pc - 0.5) * 2.0;
    float core = 1.0 - smoothstep(0.16, 0.42, d), glow = pow(max(0.0, 1.0 - d), 3.0);
    return { float4(in.color * (core * 1.1 + glow * 0.26) + core * 0.03 * max(in.color.r, in.color.g), 0.0), in.motion };
}

/// One of the holiday lights on the book trees (ForestLights.tsx).
struct ForestLight {
    float4 at;
    float4 color;
};

vertex MeteorOut forestLightVertex(uint vid [[vertex_id]], const device ForestLight *lights [[buffer(0)]],
                                   constant float4 &night [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    float4 at = float4(lights[vid].at.xyz, 1.0);
    MeteorOut o;
    o.position = f.viewProj * at;
    // Over the foliage it hangs in: the depth of a point 1 m nearer.
    float4 near = f.viewProj * float4(at.xyz + normalize(f.camPos.xyz - at.xyz), 1.0);
    if (near.w > 0.1) o.position.z = near.z / near.w * o.position.w;
    float4 c = f.curViewProj * at, p = f.prevViewProj * at;
    o.motion = c.w > 0.0 && p.w > 0.0 ? (p.xy / p.w - c.xy / c.w) * float2(0.5, -0.5) : float2(0.0);
    // The glow is 0.35 m in radius. Past the smallest point it dims instead, and the haze takes some.
    float zoom = length(float3(f.curViewProj[0][1], f.curViewProj[1][1], f.curViewProj[2][1]));
    float size = f.screen.y * zoom * 0.35 / max(c.w, 0.01);
    o.size = clamp(size, 3.0, 64.0);
    o.color = lights[vid].color.rgb * night.x * clamp(size / 3.0, 0.35, 1.0) * exp(-c.w * 0.004);
    // The redwood's lighting ends by lighting them, from the forest's edge in.
    float rim = min(length(at.xz) / night.z, 1.0);
    o.color *= saturate((night.y - 1.5 * (1.0 - rim)) / 0.3);
    // They dim for the New Year's drop. The great shell's gold lights them again as it lands, from the
    // redwood out: 6 s after NewYear.shell.
    o.color *= max(1.0 - 0.9 * min(night.w, 1.0), saturate((night.w - 19.0 - 3.0 * rim) / 0.3));
    return o;
}

fragment MeteorFrag forestLightFragment(MeteorOut in [[stage_in]], float2 pc [[point_coord]]) {
    float r = length(pc - 0.5) * 2.0;
    // The bulb, then its glow.
    float a = 1.0 - smoothstep(0.3, 0.45, r) + 0.3 * pow(max(1.0 - r, 0.0), 2.0);
    return { float4(in.color * a, 0.0), in.motion };
}

// --- fog volume passes -------------------------------------------------------

kernel void fogInject(uint3 id [[thread_position_in_grid]],
                      constant Frame &f [[buffer(0)]],
                      TRACE_ARGS,
                      texture3d<half, access::write> vol [[texture(0)]],
                      texture3d<float> history [[texture(2)]]) {
    uint3 dim = uint3(f.fogGrid.xyz);
    if (any(id >= dim)) return;
    // Each froxel samples a point jittered anywhere within its cell, a new one every frame
    // (R2 sequence across, interleaved noise in depth), and blends with its own past, so a
    // shaft's edge resolves finer than the cell.
    float n = f.ao.w;
    float2 across = fract(float2(0.7548777, 0.5698403) * n + float2(id.z) * float2(0.3819660, 0.6180340));
    float jitter = fract(52.9829189 * fract(dot(float2(id.xy), float2(0.06711056, 0.00583715))) + n * 0.618034);
    float depth = fogSliceDepth((float(id.z) + jitter) / float(dim.z), f);
    float2 ndc = (float2(id.xy) + across) / float2(dim.xy) * 2.0 - 1.0;
    float3 dir = f.camFwd.xyz + ndc.x * f.camRight.w * f.camRight.xyz - ndc.y * f.camUp.w * f.camUp.xyz;
    float3 p = f.camPos.xyz + dir * depth;   // dir's forward part is 1, so this is view depth
    float density = p.y < 0.0 ? 0.0 : f.fog.x * exp(-p.y * f.fog.y);
    float sun = 1.0;
    if (f.params.z != 0.0 && density > 0.0) {
        if (useMaps) sun = mapLight(p, float3(0.0), float2(id.xy), f, TRACE);
        else sun = occluded(ray(p, f.sunDir.xyz, 0.0, 1000.0), f, TRACE) ? 0.0 : 1.0;
    }
    float g = f.fog.z, c = dot(normalize(dir), f.sunDir.xyz);
    float phase = (1.0 - g * g) / (4.0 * M_PI_F * pow(1.0 + g * g - 2.0 * g * c, 1.5));
    // Thick fog is gray-white, lit by the day, not the blue of the haze.
    float3 ambient = mix(mix(f.skyColor.rgb, float3(1.0), 0.35) * f.fogGrid.w, f.fogTint.rgb, f.weather.y);
    float4 now = float4((f.sunColor.rgb * phase * sun + ambient) * density, density);
    // The same point in last frame's volume.
    if (f.prevCamPos.w > 0.0) {
        float4 c = f.prevViewProj * float4(p, 1.0);
        float2 uv = float2(c.x / c.w * 0.5 + 0.5, 0.5 - c.y / c.w * 0.5);
        float d = dot(p - f.prevCamPos.xyz, f.prevCamFwd.xyz);
        float w = log(max(d, FOG_NEAR) / FOG_NEAR) / log(f.fog.w / FOG_NEAR);
        if (c.w > 0.0 && all(uv >= 0.0) && all(uv <= 1.0) && w >= 0.0 && w <= 1.0) {
            constexpr sampler s(filter::linear, address::clamp_to_edge);
            now = mix(history.sample(s, float3(uv, w)), now, 0.1);
        }
    }
    vol.write(half4(now), id);
}

kernel void fogIntegrate(uint2 id [[thread_position_in_grid]],
                         constant Frame &f [[buffer(0)]],
                         texture3d<half, access::read> inject [[texture(0)]],
                         texture3d<half, access::write> vol [[texture(1)]]) {
    uint3 dim = uint3(f.fogGrid.xyz);
    if (id.x >= dim.x || id.y >= dim.y) return;
    float2 ndc = (float2(id) + 0.5) / float2(dim.xy) * 2.0 - 1.0;
    float stretch = length(f.camFwd.xyz + ndc.x * f.camRight.w * f.camRight.xyz - ndc.y * f.camUp.w * f.camUp.xyz);
    float3 light = 0.0;
    float trans = 1.0;
    float near = FOG_NEAR;
    for (uint z = 0; z < dim.z; z++) {
        float far = fogSliceDepth(float(z + 1) / float(dim.z), f);
        float4 v = float4(inject.read(uint3(id, z)));
        float step = (far - near) * stretch;
        float t = exp(-v.a * step);
        // Light scattered within the slice, integrated exactly for constant density.
        float3 within = v.a > 1e-6 ? v.rgb * (1.0 - t) / v.a : v.rgb * step;
        light += trans * within;
        trans *= t;
        vol.write(half4(half3(light), half(trans)), uint3(id, z));
        near = far;
    }
}

// --- shadow maps (ShadowMaps.swift) ---------------------------------------------

vertex float4 shadowSprayVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                const device float2 *shape [[buffer(0)]],
                                const device Spray *sprays [[buffer(1)]],
                                const device ProtoLeaf *protos [[buffer(2)]],
                                constant float4x4 &vp [[buffer(3)]],
                                constant SprayDraw &d [[buffer(4)]],
                                const device uint *visible [[buffer(5)]]) {
    Spray s = sprays[visible[d.listBase + iid / d.k]];
    ProtoLeaf p = protos[s.proto * d.protoN + iid % d.k];
    float3 inSpray = p.posShade.xyz + qrot(p.quat, float3(shape[vid] * p.scale.xy * d.leafGrow, 0.0));
    return vp * float4(s.posScale.xyz + s.posScale.w * qrot(s.quat, inSpray), 1.0);
}

vertex float4 shadowMeshVertex(uint vid [[vertex_id]],
                               const device packed_float3 *pos [[buffer(0)]],
                               constant float4x4 &vp [[buffer(3)]]) {
    return vp * float4(float3(pos[vid]), 1.0);
}

/// The mortars and the fence: `copies` of a mesh round the hub.
vertex float4 shadowRingVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                               const device packed_float3 *pos [[buffer(0)]],
                               constant float4x4 &vp [[buffer(3)]],
                               constant uint &copies [[buffer(4)]]) {
    return vp * float4(roundHub(float3(pos[vid]), iid, copies), 1.0);
}

struct ShadowCardOut {
    float4 position [[position]];
    float2 uv;
};

/// The needle cards and the rocks: one mesh, placed by each Card.
vertex ShadowCardOut shadowCardVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                      const device packed_float3 *pos [[buffer(0)]],
                                      const device float2 *uv [[buffer(1)]],
                                      const device Card *cards [[buffer(2)]],
                                      constant float4x4 &vp [[buffer(3)]]) {
    Card c = cards[iid];
    return { vp * float4(c.pos.xyz + qrot(c.quat, float3(pos[vid]) * c.scale.xyz), 1.0), uv[vid] };
}

fragment void shadowCardFragment(ShadowCardOut in [[stage_in]], texture2d<float> cardTex [[texture(1)]]) {
    if (cardTex.sample(cardSampler, float2(in.uv.x, 1.0 - in.uv.y)).a < 0.5) discard_fragment();
}

// --- present: the (upscaled) frame into the drawable or a snapshot ----------

struct PresentOut {
    float4 position [[position]];
    float2 uv;
};

vertex PresentOut presentVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2) * 2.0 - 1.0;
    PresentOut o;
    o.position = float4(p, 0.0, 1.0);
    o.uv = float2(p.x, -p.y) * 0.5 + 0.5;
    return o;
}

fragment float4 presentFragment(PresentOut in [[stage_in]], texture2d<float> frame [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    return float4(frame.sample(s, in.uv).rgb, 1.0);
}

// --- rain and snow (Precipitation.tsx), and the lightning bolt (Lightning.tsx) ---------

struct FallOut {
    float4 position [[position]];
    float2 uv;
    float alpha;
    float snow [[flat]];
};

static float fallHash(uint n) {
    n = (n ^ 61u) ^ (n >> 16u);
    n *= 9u;
    n ^= n >> 4u;
    n *= 0x27d4eb2du;
    n ^= n >> 15u;
    return float(n & 0xffffffu) / 16777216.0;
}

/// Wraps a place that stands still in the world into the box of width `w` about `eye`.
static float fallWrap(float at, float eye, float w) { return eye + (fract((at - eye) / w + 0.5) - 0.5) * w; }

/// One raindrop's streak or one snowflake, out of nothing but its number: each keeps its place in
/// the world and the box of them, 24 m high, follows the camera. Speeds come in steps and the clock
/// wraps at 480 s, so a drop is where it was when the clock comes round.
///
/// :param what: x 1 for snow; y the box's half width, m; z half the width of the crowns' map, m.
/// :param roof: The height of the crown over each square meter (Renderer.swift crownRoof).
vertex FallOut fallVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant float4 &what [[buffer(1)]],
                          constant Frame &f [[buffer(2)]], texture2d<float> roof [[texture(0)]]) {
    const float2 corners[6] = { float2(-1, 0), float2(1, 0), float2(1, 1), float2(-1, 0), float2(1, 1), float2(-1, 1) };
    bool snow = what.x > 0.5;
    uint k = iid * 4u + (snow ? 7919u : 0u);
    float3 h = float3(fallHash(k), fallHash(k + 1u), fallHash(k + 2u));
    float mass = fallHash(k + 3u), R = what.y, W = 2.0 * R, H = 24.0, t = f.fall.z;
    float3 eye = f.camPos.xyz;
    // Rain 11 to 19 m/s, snow 0.7 to 1.65: whole turns of the box in the clock's 480 s.
    float speed = snow ? 0.05 * (14.0 + floor(mass * 20.0)) : 0.5 * (22.0 + floor(mass * 17.0));
    float drag = snow ? 0.77 + 0.22 * h.y : 0.49 + 0.26 * (1.0 - mass);
    float3 p = float3(fallWrap(h.x * W + f.fallWind.x * drag, eye.x, W),
                      fallWrap(h.y * H - speed * t, eye.y, H),
                      fallWrap(h.z * W + f.fallWind.y * drag, eye.z, W));
    if (snow) {
        // A flake wanders as it falls; whole swings in the clock's 480 s.
        float swing = 6.2831853 * (t * (24.0 + 4.0 * floor(h.x * 20.0)) / 480.0 + h.z);
        p.x += 0.22 * sin(swing);
        p.z += 0.22 * cos(swing * 0.5 + 2.0 * h.y);
    }
    float3 sight = p - eye;
    float dist = length(sight), away = length(sight.xz);
    // Gone at the box's edges, right at the eye, under the ground and under a crown.
    float alpha = smoothstep(R, 0.8 * R, away) * smoothstep(0.5 * H, 0.4 * H, abs(sight.y)) * smoothstep(0.3, 1.2, dist);
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float top = roof.sample(s, (p.xz + what.z) / (2.0 * what.z), level(0.0)).r;
    if (p.y < 0.0 || p.y < top) alpha = 0.0;
    float2 c = corners[vid];
    float pixel = 2.0 * f.camUp.w * dist / f.screen.y;
    float3 at;
    if (snow) {
        float size = (0.018 + 0.044 * mass) * (1.0 + 0.5 * f.fall.y), reach = max(0.5 * size, 0.9 * pixel);
        alpha *= 0.88 * min(1.0, (0.5 * size) / reach);
        at = p + (f.camRight.xyz * c.x + f.camUp.xyz * (2.0 * c.y - 1.0)) * reach;
    } else {
        float size = 0.004 + 0.007 * mass, width = max(size, dist * 0.00135);
        float3 v = float3(f.fallWind.z * drag, -speed, f.fallWind.w * drag);
        float3 side = normalize(cross(v, sight));
        alpha *= (0.57 + 0.33 * f.fall.x) * sqrt(size / width);
        // The streak a drop leaves in a 30th of a second.
        at = p - v * (c.y / 30.0) + side * (c.x * 0.5 * width);
    }
    FallOut o;
    o.position = alpha > 0.0 ? f.viewProj * float4(at, 1.0) : float4(0.0, 0.0, -1.0, 1.0);
    o.uv = float2(c.x, snow ? 2.0 * c.y - 1.0 : c.y);
    o.alpha = alpha;
    o.snow = what.x;
    return o;
}

fragment MeteorFrag fallFragment(FallOut in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    // A flake is a soft disc; a streak tapers to its tail.
    float a = in.snow > 0.5 ? smoothstep(1.0, 0.25, length(in.uv)) : (1.0 - abs(in.uv.x)) * smoothstep(1.0, 0.0, in.uv.y) * 2.0;
    // A lightning flash lights them as it does the cloud behind, or at night they show as dark streaks.
    float3 color = (in.snow > 0.5 ? float3(1.0) : float3(0.86, 0.9, 1.0)) * max(f.fall.w, 0.9 * f.flash.w);
    return { float4(color, min(1.0, in.alpha * a)), float2(0.0) };
}

/// ForestStorm.swift BoltPiece: one straight piece of a bolt, from the eye.
struct BoltPiece {
    float4 a;   // one end, and the piece's half width, m
    float4 b;   // the other, and its level
};

struct BoltOut {
    float4 position [[position]];
    float2 uv;
    float level [[flat]];
};

vertex BoltOut boltVertex(uint vid [[vertex_id]], uint iid [[instance_id]], const device BoltPiece *pieces [[buffer(0)]],
                          constant Frame &f [[buffer(2)]]) {
    const float2 corners[6] = { float2(-1, 0), float2(1, 0), float2(1, 1), float2(-1, 0), float2(1, 1), float2(-1, 1) };
    BoltPiece p = pieces[iid];
    float2 c = corners[vid];
    float3 along = p.b.xyz - p.a.xyz, mid = mix(p.a.xyz, p.b.xyz, 0.5);
    float3 side = normalize(cross(along, mid));
    // Wide enough for the glow round the core, and a little long so the pieces join.
    float3 at = p.a.xyz + along * (c.y * 1.08 - 0.04) + side * (c.x * p.a.w * 5.0);
    BoltOut o;
    o.position = f.viewProj * float4(f.camPos.xyz + at, 1.0);
    o.uv = c;
    o.level = p.b.w * f.flash.w;
    return o;
}

fragment MeteorFrag boltFragment(BoltOut in [[stage_in]]) {
    float u = abs(in.uv.x);
    float core = smoothstep(0.2, 0.05, u), glow = exp(-5.0 * u) * (1.0 - u);
    return { float4(float3(0.78, 0.84, 1.0) * in.level * (4.0 * core + 0.7 * glow), 0.0), float2(0.0) };
}
