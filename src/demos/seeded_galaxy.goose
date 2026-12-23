namespace seeded_galaxy_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Nothing about the galaxy is stored. Every star is worked out from two numbers: the seed and the
// star's index. The same two numbers always give the same star, so you can ask for any star you
// like. The planets around it come from the same sequence, a few draws further on.

let STARS = 256;
let TAU = 6.2831853;
let TRIP = 18.0; // one flight to a star lasts this many seconds

// A random number generator in a few lines. `rs` is its whole memory.
var rs = 0;

fn mix(a: i64) -> i64 {
    var x = a & 0xFFFFFFFF;
    x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
    x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF;
    return x ^ (x >> 16);
}

// Start the sequence from the seed and the star's index.
fn begin(seed: i64, index: i64) { rs = mix(seed * 65599 + index * 40503 + 17); }

// Each call gives the next number of the sequence, between 0 and 1.
fn next() -> f64 {
    rs = mix(rs + 0x9E3779B9);
    return (rs & 0xFFFFFF) / 16777216.0;
}

// The galaxy's own shape also comes from the seed: how many arms, and how tightly they wind.
fn arms_of(seed: i64) -> f64 { return 2.0 + mix(seed) % 3; }
fn twist_of(seed: i64) -> f64 { return 4.4 + (mix(seed + 99) % 100) / 28.0; }

struct Star {
    p: float3 = float3 { 0.0, 0.0, 0.0 }, size: f64 = 1, kind: i64 = 0, tech: i64 = 0,
    parts: i64 = 2, a: i64 = 0, b: i64 = 0, c: i64 = 0, planets: i64 = 0,
}

// Everything about one star, in a fixed order of draws from the sequence.
fn star(seed: i64, index: i64) -> Star {
    begin(seed, index);
    var r = 0.0;
    var a = 0.0;
    if next() < 0.16 {
        r = 0.05 + next() * 0.22;       // a round bulge in the middle
        a = next() * TAU;
    } else {
        r = 0.16 + 0.80 * sqrt(next());
        a = floor(next() * arms_of(seed)) * TAU / arms_of(seed) + r * twist_of(seed) + (next() - 0.5) * 0.75;
    }
    var s = Star {};
    s.size = 0.6 + next() * 0.9;
    s.kind = floor(next() * 6) as i64;
    s.tech = 1 + floor(next() * 12) as i64;
    s.parts = 2 + floor(next() * 2) as i64;
    s.a = floor(next() * 18) as i64;
    s.b = floor(next() * 18) as i64;
    s.c = floor(next() * 18) as i64;
    s.p = float3 { (cos(a) * r) as f32, ((next() - 0.5) * 0.03) as f32, (sin(a) * r) as f32 };
    s.planets = 2 + floor(next() * 3) as i64;
    return s;
}

// My own table of syllables. A name is two or three of them glued together.
let SYL = ["ka", "ve", "lu", "dor", "mi", "sa", "tho", "ri", "en", "quo", "za", "bel", "nar", "ix", "om", "ul", "ta", "pe"];
var name: u8[>..] = [];

fn make_name(s: Star) {
    name.clear();
    name.append(SYL[s.a]);
    name.append(SYL[s.b]);
    if s.parts == 3 { name.append(SYL[s.c]); }
    name[0] = (name[0] - 32) as u8;
}

let KIND = ["Farming", "Mining", "Trade hub", "Factories", "Pirate nest", "Research"];
let TINT = ["#7ee08a", "#ffab5e", "#ffe07a", "#aebcf0", "#ff6d7c", "#74d4ff"];
let HALO = ["rgba(126,224,138,0.75)", "rgba(255,171,94,0.75)", "rgba(255,224,122,0.75)", "rgba(174,188,240,0.75)", "rgba(255,109,124,0.75)", "rgba(116,212,255,0.75)"];
let NONE = "rgba(0,0,0,0)";
let SUN_R = [1.0, 1.0, 1.0, 0.75, 1.0, 0.55];
let SUN_G = [0.86, 0.56, 0.80, 0.84, 0.36, 0.80];
let SUN_B = [0.55, 0.24, 0.42, 1.0, 0.22, 1.0];

// ---- drawing the glow ----
// The shader is only told the seed's shape numbers and where the camera is. It fills in the haze
// of unresolved stars, dust and gas between the 256 you can visit, using the same spiral.
// The disc glows softly and is slow to add up, so it is drawn on a picture with half the width and
// height, a quarter of the pixels. The next shader stretches it and adds everything sharp.
let GLOW = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 shape;       // arms, twist, a number for colours, time
        vec4 eye;         // where the camera is, and how close it is to the star it visits
        vec4 ahead;       // the way it looks
        vec4 across;      // its right
        vec4 above;       // its up
        vec4 sun;         // the star it visits, and that star's radius
        vec4 sun_colour;
        vec4 planets[4];  // place and radius
        vec4 skins[4];    // colour, and 1 for a planet with a ring
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // The disc at p: rgb is the light it gives off, a is how much dust is in the way.
    vec4 disc(vec3 p) {
        float r = length(p.xz);
        float turn = atan(p.z, p.x);
        // Distance along the spiral. The stars were placed with this same formula.
        float wave = 0.5 + 0.5 * cos(shape.x * (turn - r * shape.y));
        float trail = 0.5 + 0.5 * cos(shape.x * (turn - r * shape.y + 0.30));
        vec2 q = p.xz * 9.0;
        float puff = noise(q) * 0.55 + noise(q * 2.7 + 3.0) * 0.30 + noise(q * 7.1) * 0.15;
        float arm = pow(wave, 2.4) * smoothstep(0.02, 0.16, r);
        float thin = exp(-abs(p.y) * (105.0 - 40.0 * arm));
        float edge = smoothstep(1.12, 0.55, r);
        vec3 cool = mix(vec3(0.22, 0.42, 1.0), vec3(0.40, 0.24, 1.0), shape.z);
        vec3 hot = mix(vec3(1.0, 0.22, 0.42), vec3(0.15, 0.95, 0.80), step(0.62, fract(shape.z * 7.0)));
        vec3 light = cool * (0.55 + 5.2 * arm * smoothstep(0.22, 0.80, puff)) * edge * thin;
        // Knots of glowing gas along the arms, and clusters of young stars inside them.
        float knot = smoothstep(0.58, 0.92, noise(p.xz * 17.0 + 20.0)) * arm * (0.35 + 1.1 * noise(p.xz * 60.0));
        light += hot * knot * 7.0 * edge * thin;
        // The bulge of old yellow stars.
        float core = exp(-dot(p * vec3(1.0, 2.6, 1.0), p * vec3(1.0, 2.6, 1.0)) * 75.0);
        light += vec3(1.0, 0.62, 0.30) * core * 5.0 + vec3(1.0, 0.88, 0.70) * core * core * core * 16.0;
        light += vec3(1.0, 0.58, 0.34) * exp(-r * 5.0) * 4.0 * thin;
        // Dust collects on the inner edge of each arm.
        float dust = pow(trail, 5.0) * smoothstep(0.30, 0.65, puff) * edge * smoothstep(0.07, 0.18, r) * exp(-abs(p.y) * 110.0);
        return vec4(light, dust * 60.0);
    }

    void main() {
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 ro = eye.xyz;
        vec3 rd = normalize(ahead.xyz * 1.25 + across.xyz * s.x + above.xyz * s.y);
        float visit = eye.w;

        // Step through the slab the galaxy fills, adding light and letting dust absorb it.
        const float HALF = 0.055;
        float t0 = (-HALF * sign(rd.y) - ro.y) / rd.y, t1 = (HALF * sign(rd.y) - ro.y) / rd.y;
        t0 = max(t0, 0.0);
        t1 = min(t1, 3.6);
        vec3 col = vec3(0.0);
        float through = 1.0;
        if (t1 > t0) {
            const int STEPS = 30;
            float pace = (t1 - t0) / float(STEPS);
            // Four different starts, repeated over every 2 x 2 pixels. The stretch averages them.
            vec2 odd = mod(floor(gl_FragCoord.xy), 2.0);
            float t = t0 + pace * (0.125 + 0.5 * abs(odd.x - odd.y) + 0.25 * odd.y);
            for (int i = 0; i < STEPS; i++) {
                vec3 p = ro + rd * t;
                if (dot(p.xz, p.xz) < 1.3) {
                    vec4 d = disc(p);
                    // Up close, the haze thins out so it does not drown the star being visited.
                    float fade = mix(1.0, smoothstep(0.02, 0.35, t) * 0.55, visit);
                    through *= exp(-d.a * pace * fade);
                    col += d.rgb * pace * through * 4.4 * fade;
                }
                t += pace;
            }
        }
        // The picture stores 0 to 1. The square root leaves room for light up to 4, and keeps the dark end fine.
        color = vec4(sqrt(min(col * 0.25, 1.0)), through);
    }
    """);

let GALAXY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D glow;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 shape;       // arms, twist, a number for colours, time
        vec4 eye;         // where the camera is, and how close it is to the star it visits
        vec4 ahead;       // the way it looks
        vec4 across;      // its right
        vec4 above;       // its up
        vec4 sun;         // the star it visits, and that star's radius
        vec4 sun_colour;
        vec4 planets[4];  // place and radius
        vec4 skins[4];    // colour, and 1 for a planet with a ring
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // Stars far beyond this galaxy. They depend only on the direction.
    vec3 backdrop(vec3 rd) {
        vec3 a = abs(rd);
        vec2 s = a.x > a.y && a.x > a.z ? rd.yz / rd.x : a.y > a.z ? rd.xz / rd.y : rd.xy / rd.z;
        vec3 c = vec3(0.0);
        for (int i = 0; i < 2; i++) {
            float size = i == 0 ? 46.0 : 105.0;
            vec2 cell = floor(s * size), f = fract(s * size) - 0.5;
            float pick = hash(cell + float(i) * 37.0);
            f += (vec2(hash(cell + 5.0), hash(cell + 9.0)) - 0.5) * 0.6;
            vec3 tint = mix(vec3(1.0, 0.75, 0.55), vec3(0.65, 0.8, 1.0), hash(cell + 2.0));
            c += tint * step(0.90, pick) * smoothstep(0.14, 0.0, length(f)) * (0.2 + 1.2 * fract(pick * 77.0));
        }
        float veil = noise(s * 1.7 + 2.0) * noise(s * 4.1 + 6.0);
        return c * 0.8 + vec3(0.05, 0.018, 0.085) * veil + vec3(0.004, 0.005, 0.014);
    }

    // Ray against a ball. Returns the near distance, or a very large number.
    float ball(vec3 ro, vec3 rd, vec3 at, float r) {
        vec3 o = ro - at;
        float b = dot(o, rd), h = b * b - dot(o, o) + r * r;
        return h < 0.0 || -b - sqrt(h) < 0.0 ? 1e5 : -b - sqrt(h);
    }

    void main() {
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 ro = eye.xyz;
        vec3 rd = normalize(ahead.xyz * 1.25 + across.xyz * s.x + above.xyz * s.y);
        float visit = eye.w;

        // The soft picture of the disc. Four blended reads average its four different ray starts.
        vec2 px = 0.5 / vec2(textureSize(glow, 0));
        vec4 soft = 0.25 * (texture(glow, uv + px * vec2(-1.0, -1.0)) + texture(glow, uv + px * vec2(1.0, -1.0))
                          + texture(glow, uv + px * vec2(-1.0, 1.0)) + texture(glow, uv + px * vec2(1.0, 1.0)));
        vec3 col = soft.rgb * soft.rgb * 4.0;
        float through = soft.a;
        // Thousands of stars too faint to visit, scattered on the disc and thickest along the arms.
        float mid = -ro.y / rd.y;
        if (mid > 0.0) {
            vec2 p = (ro + rd * mid).xz;
            float r = length(p);
            float wave = 0.5 + 0.5 * cos(shape.x * (atan(p.y, p.x) - r * shape.y));
            for (int i = 0; i < 2; i++) {
                float size = i == 0 ? 95.0 : 190.0;
                vec2 cell = floor(p * size), f = fract(p * size) - 0.5;
                f += (vec2(hash(cell + 1.0), hash(cell + 6.0)) - 0.5) * 0.6;
                float on = step(0.93 - 0.45 * wave * wave, hash(cell + 3.0)) * smoothstep(1.02, 0.6, r);
                vec3 tint = mix(vec3(1.0, 0.80, 0.62), vec3(0.62, 0.78, 1.0), smoothstep(0.1, 0.45, r));
                col += tint * on * smoothstep(0.20, 0.02, length(f)) * 0.75 * (0.3 + through) * smoothstep(0.1, 0.8, mid);
            }
        }
        col += backdrop(rd) * through * (1.0 - 0.6 * min(1.0, dot(col, vec3(0.5))));

        // At the end of the flight: the sun and its planets.
        if (visit > 0.01) {
            vec3 o = ro - sun.xyz;
            float along = -dot(o, rd);
            float miss = length(o + rd * along);
            float size = sun.w;
            float reach = 1e5;
            // Orbits are circles in one flat plane.
            float tp = -o.y / rd.y;
            if (tp > 0.0) {
                vec3 q = o + rd * tp;
                float r = length(q.xz), pixel = tp * 0.0011 / max(abs(rd.y), 0.12);
                for (int i = 0; i < 4; i++) {
                    if (planets[i].w <= 0.0) break;
                    float orbit = length(planets[i].xz - sun.xz);
                    vec2 to = planets[i].xz - sun.xz;
                    float behind = fract((atan(to.y, to.x) - atan(q.z, q.x)) / 6.2832);
                    col += skins[i].rgb * smoothstep(pixel * 1.6, 0.0, abs(r - orbit)) * (0.12 + 0.75 * pow(1.0 - behind, 3.0)) * visit;
                }
            }
            for (int i = 0; i < 4; i++) {
                if (planets[i].w <= 0.0) break;
                vec3 at = planets[i].xyz;
                float r = planets[i].w;
                float t = ball(ro, rd, at, r);
                vec3 to_sun = normalize(sun.xyz - at);
                if (t < reach) {
                    reach = t;
                    vec3 n = (ro + rd * t - at) / r;
                    float bands = noise(vec2(n.y * 7.0 + noise(n.xz * 4.0) * 1.3, 3.0 + float(i)));
                    float spots = noise(n.xy * 5.0 + n.z * 3.0 + shape.w * 0.1);
                    vec3 skin = skins[i].rgb * (0.45 + 0.75 * mix(spots, bands, skins[i].w));
                    float day = smoothstep(-0.08, 0.75, dot(n, to_sun));
                    float rim = pow(1.0 - max(0.0, dot(n, -rd)), 3.0);
                    col = mix(col, skin * (0.085 + 1.5 * day) + skins[i].rgb * rim * (0.10 + 0.9 * day), visit);
                }
                if (skins[i].w > 0.5) {
                    // A tilted ring, cut into bands by distance, shaded where the planet blocks the sun.
                    vec3 axis = normalize(vec3(0.35, 1.0, 0.22));
                    float ringed = dot(at - ro, axis) / dot(rd, axis);
                    vec3 q = ro + rd * ringed - at;
                    float d = length(q) / r;
                    if (ringed > 0.0 && ringed < reach && d > 1.35 && d < 2.35) {
                        float lane = (0.35 + 0.65 * noise(vec2(d * 26.0, 1.0))) * smoothstep(1.35, 1.45, d) * smoothstep(2.35, 2.2, d) * (1.0 - 0.8 * smoothstep(0.05, 0.02, abs(d - 1.9)));
                        float shade = length(cross(q, to_sun)) < r && dot(q, to_sun) < 0.0 ? 0.12 : 1.0;
                        col = mix(col, (skins[i].rgb * 0.7 + 0.25) * shade, lane * 0.85 * visit);
                    }
                }
            }
            float t = ball(ro, rd, sun.xyz, size);
            if (t < reach) {
                vec3 n = (ro + rd * t - sun.xyz) / size;
                float boil = noise(n.xy * 7.0 + shape.w * 0.25) * 0.6 + noise(n.yz * 17.0 - shape.w * 0.4) * 0.4;
                float facing = max(0.0, dot(n, -rd));
                col = mix(col, sun_colour.rgb * (0.9 + 1.7 * boil) * (0.55 + 1.0 * facing) + 0.55 * facing * boil, visit);
            } else if (along > 0.0 && along < reach) {
                float d = max(miss / size - 1.0, 0.0);
                float ray = 0.75 + 0.5 * noise(vec2(atan(dot(o + rd * along, above.xyz), dot(o + rd * along, across.xyz)) * 6.0, shape.w * 0.3));
                col += sun_colour.rgb * (1.1 * exp(-d * 3.2) * ray + 0.34 / (1.0 + d * d * 0.55)) * visit;
            }
        }

        vec2 c = uv - 0.5;
        col *= 1.12 - 0.8 * dot(c, c);
        col = 1.0 - exp(-col * 1.35);
        col = pow(col, vec3(0.80));
        color = vec4(col + (hash(gl_FragCoord.xy + 17.0) - 0.5) / 160.0, 1.0);
    }
    """);

struct Numbers {
    shape: float4, eye: float4, ahead: float4, across: float4, above: float4,
    sun: float4, sun_colour: float4, planets: float4[4], skins: float4[4],
}

struct Camera { eye: float3, ahead: float3, across: float3, above: float3, close: f64 }
struct Spot { x: f64, y: f64, depth: f64 }

let EMPTY = float4 { 0.0, 0.0, 0.0, 0.0 };
var glow = gfx::Pipeline { 0 };
var effect = gfx::Pipeline { 0 };
var soft = gfx::Texture { 0 };
var smooth_reads = gfx::Sampler { 0 };
var built = false;

fn wide(v: float3, w: f64) -> float4 { return float4 { v.x, v.y, v.z, w as f32 }; }

// Look at a star from `away`, turned by `yaw` and tilted by `lift`. Far away means the whole
// galaxy is in view, so the point looked at slides back to the middle.
fn aim(target: float3, away: f64, yaw: f64, lift: f64) -> Camera {
    let back = float3 { (cos(yaw) * cos(lift)) as f32, sin(lift) as f32, (sin(yaw) * cos(lift)) as f32 };
    let pull = clamp((FAR - away) / (FAR - NEAR), 0.0, 1.0);
    let ahead = back * -1.0;
    let across = normalize(cross(ahead, float3 { 0.0, 1.0, 0.0 }));
    return Camera { target * (pull as f32) + back * (away as f32), ahead, across, cross(across, ahead), 0.0 };
}

// Where a point lands on the 160 by 100 stage. The shader uses the same lens.
fn project(c: Camera, p: float3) -> Spot {
    let d = p - c.eye;
    let depth: f64 = dot(d, c.ahead);
    if depth < 0.001 { return Spot { -99.0, -99.0, -1.0 }; }
    return Spot { 80 + 125 * dot(d, c.across) / depth, 50 - 125 * dot(d, c.above) / depth, depth };
}

let FAR = 1.95;
let NEAR = 0.115;

fn paint(seed: i64, target: Star, index: i64, cam: Camera, time: f64) {
    if !gpu_ready() { return; }
    if !built {
        glow = screen_shader(GLOW);
        effect = screen_shader(GALAXY);
        soft = gfx::texture2d(480, 300, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        smooth_reads = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let size = 0.0085 + 0.004 * target.size;
    var pack = Numbers {
        float4 { arms_of(seed) as f32, twist_of(seed) as f32, ((mix(seed + 5) % 1000) / 1000.0) as f32, time as f32 },
        wide(cam.eye, cam.close), wide(cam.ahead, 0), wide(cam.across, 0), wide(cam.above, 0),
        wide(target.p, size),
        float4 { SUN_R[target.kind] as f32, SUN_G[target.kind] as f32, SUN_B[target.kind] as f32, 0.0 },
        [EMPTY; 4], [EMPTY; 4],
    };
    // The planets are the next draws after the star's own, so they never change either.
    begin(seed + 7777, index);
    for i in target.planets {
        let orbit = 0.024 + 0.0125 * i + 0.004 * next();
        let a = next() * TAU + time * (0.55 - 0.1 * i);
        let r = 0.0022 + 0.0026 * next();
        let hue = next() * TAU;
        pack.planets[i] = wide(target.p + float3 { (cos(a) * orbit) as f32, 0.0, (sin(a) * orbit) as f32 }, r);
        pack.skins[i] = float4 {
            (0.60 + 0.38 * cos(hue)) as f32, (0.55 + 0.32 * cos(hue - 2.1)) as f32, (0.60 + 0.38 * cos(hue - 4.2)) as f32,
            if next() < 0.42 { 1.0 } else { 0.0 },
        };
    }
    var small = gfx::PassDesc { .. };
    small.color[0] = soft;
    gfx::begin_pass(small);
    gfx::bind(glow);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, soft, smooth_reads);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}

export "seeded-galaxy" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let seed = number_control("seed", 1984) as i64;
    let names = toggle("names");
    let fly = toggle("fly");

    // The camera is a plain function of time, so scrubbing the timeline just works.
    let trip = floor(time / TRIP) as i64;
    let p = (time % TRIP) / TRIP;
    let index = mix(seed + trip * 7) % STARS;
    let target = star(seed, index);
    var k = 0.0;
    if fly && p > 0.18 && p < 0.9 {
        k = if p < 0.4 { ease_in_out((p - 0.18) / 0.22) } else if p < 0.74 { 1.0 } else { 1.0 - ease_in_out((p - 0.74) / 0.16) };
    }
    // Each step of the zoom multiplies the distance, so it feels equally fast all the way in.
    let away = FAR * pow(NEAR / FAR, k);
    var cam = aim(target.p, away, 0.6 + time * 0.055, 0.80 - 0.50 * k);
    cam.close = clamp((k - 0.72) / 0.28, 0.0, 1.0);
    paint(seed, target, index, cam, time);

    // Ask for every star in turn. None of them is kept.
    var best = -1;
    var best_d = 6.0;
    let zoom = clamp(0.8 + 1.1 * k, 0.8, 1.9);
    additive(true);
    for i in STARS {
        if i == index && cam.close > 0.02 { continue; }
        let s = star(seed, i);
        let at = project(cam, s.p);
        if at.depth < 0.02 || at.x < -4 || at.x > 164 || at.y < -4 || at.y > 104 { continue; }
        let r = s.size * zoom * clamp(1.0 / (0.45 + at.depth), 0.6, 1.5);
        radial_glow(at.x, at.y, r * 2.1, HALO[s.kind], NONE);
        ell(at.x, at.y, r * 0.42, r * 0.42, "#ffffff");
        if hover {
            let d = hypot(px - at.x, py - at.y);
            if d < best_d { best_d = d; best = i; }
        }
    }
    additive(false);

    label("seed", 5, 5, "#a5abd4", 4.0);
    label_number(seed, 0, 17, 4, "#ffffff", 5.4);
    if !names { return; }
    label("256 stars, 0 stored", 155, 5, "#a5abd4", 4.0, 2.0);

    // The card: the pointer's star if there is one, otherwise the star the camera flies to.
    var pick = best;
    if pick < 0 && fly && k > 0.02 { pick = index; }

    // Names appear once you are close enough to read them.
    if k > 0.35 {
        opacity(clamp((k - 0.35) * 3, 0.0, 0.85));
        var taken = [Spot { -99.0, -99.0, 0.0 }; 9];
        var used = 0;
        for i in STARS {
            let s = star(seed, i);
            let at = project(cam, s.p);
            if used == 9 || at.depth < 0.03 || at.depth > 0.42 || at.x < 8 || at.x > 140 || at.y < 14 || s.size < 0.95 || at.y > 94 || i == pick { continue; }
            if at.x < 66 && at.y > 60 { continue; }
            // Leave out a name that would land on top of another.
            var free = true;
            for t in taken { if abs(t.x - at.x) < 21 && abs(t.y - at.y) < 4.5 { free = false; } }
            if !free { continue; }
            taken[used] = at;
            used += 1;
            make_name(s);
            label(name[..], at.x + 2.8, at.y - 1.8, "#d3d8f8", 3.2);
        }
        opacity(1);
    }

    if pick >= 0 {
        let s = star(seed, pick);
        let at = project(cam, s.p);
        if pick != index || cam.close < 0.02 {
            ring(at.x, at.y, 3.8 + 0.4 * sin(time * 5), "#ffffff", 1.6, 1.1);
        }
        let show = if pick == index && best < 0 { clamp(k * 4, 0.0, 1.0) } else { 1.0 };
        opacity(0.80 * show);
        round_rect(5, 66, 62, 29, 2.0, "#070a1e");
        opacity(show);
        rect(5, 69, 0.9, 23, TINT[s.kind]);
        make_name(s);
        label(name[..], 9.5, 69, "#ffffff", 7.0);
        label(KIND[s.kind], 9.5, 78, TINT[s.kind], 4.5);
        label("star", 9.5, 85.5, "#8d93b8", 3.4);
        label("tech", 28, 85.5, "#8d93b8", 3.4);
        label("planets", 44, 85.5, "#8d93b8", 3.4);
        label_number(pick, 0, 9.5, 89.5, "#f3f4ff", 4.0);
        label_number(s.tech, 0, 28, 89.5, "#f3f4ff", 4.0);
        label_number(s.planets, 0, 44, 89.5, "#f3f4ff", 4.0);
        opacity(1);
    }
}
