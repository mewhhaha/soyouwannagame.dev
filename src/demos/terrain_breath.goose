namespace terrain_breath_lesson;
import stage;
import std;
import math;
import gfx;
import sculpt;

// From Dust-inspired environment manipulation: a four-layer volcanic island heightfield.
// Every grid cell holds bedrock (rock), loose slumping sand, flowing freshwater, and
// incandescent volcanic lava. The Breath orb scoops whichever layer lies under the reticle
// and pours it elsewhere. Loose sand slumps to its angle of repose, freshwater carves
// rivers and blooms lush greenery, and lava meeting water quenches into solid black
// volcanic basalt dams with billowing steam.

let GW = 80;
let GH = 50;
let N = 4000;
let STEP = 1.0 / 30.0;
let LOOP = 30.0;
let PRE = 130;

let WMAX = 0.40;
let LMAX = 0.36;
let HS = 32.0;
let P0 = 24.0;
let PS = 1.48;
let SEA_LEVEL = 0.145;

let KIND_NONE = 0;
let KIND_SAND = 1;
let KIND_WATER = 2;
let KIND_LAVA = 3;

var rock: f64[4000] = [0.0; 4000];
var sand: f64[4000] = [0.0; 4000];
var water: f64[4000] = [0.0; 4000];
var lava: f64[4000] = [0.0; 4000];
var veg: f64[4000] = [0.0; 4000];
var steam: f64[4000] = [0.0; 4000];
var cool_glow: f64[4000] = [0.0; 4000];
var wet: f64[4000] = [0.0; 4000];
var delta: f64[4000] = [0.0; 4000];
var delta2: f64[4000] = [0.0; 4000];

var terrain_px: u8[16000] = [0; 16000];
var extra_px: u8[16000] = [0; 16000];

var tick = 0;
var ready = false;

var orb_x = 26.0;
var orb_y = 32.0;
var held_kind = 0;
var held_amt = 0.0;
var action_mode = 0; // 0=idle, 1=scoop, 2=pour
var user_mode = 0;   // 0=scoop on hold, 1=pour on hold
var was_down = false;
var last_cool = true;
var last_slump = true;

// The island is a height map seen from the side at a fixed slant: a place (x, y) that is z high is drawn
// at (x, y - z). So one pixel looks at a slanted line through the island, and the first thing on that
// line that is lower than the ground is what you see.
let ISLAND_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_scene;   // time, what the orb holds
        vec4 u_orb;     // where the orb hovers over the map (0 to 1), how full it is, scooping or pouring
        vec4 u_ball;    // the orb on the screen: x, y, radius
    };
    layout(set = 2, binding = 0) uniform sampler2D u_layers;
    layout(set = 2, binding = 1) uniform sampler2D u_extra;
    """, sculpt::TOOLS, """
    const float TALL = 32.0, TOP = 24.0, STRETCH = 74.0, WMAX = 0.40, LMAX = 0.36, SEA = 0.145;
    const float HORIZON = 0.1936;
    const vec3 SUN = vec3(-0.752, -0.342, 0.564);

    vec2 place(vec2 p) { return vec2(p.x / 160.0, (p.y - TOP) / STRETCH); }
    // Four soft samples, placed so that they add up to a smooth curve through 16 cells.
    vec4 layers(vec2 p) {
        vec2 g = clamp(place(p), 0.006, 0.994) * vec2(80.0, 50.0) - 0.5, i = floor(g), f = g - i;
        vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0, w3 = f * f * f / 6.0;
        vec2 w1 = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f), a = w0 + w1, b = 1.0 - a, w2 = b - w3;
        vec2 h0 = (i - 0.5 + w1 / a) / vec2(80.0, 50.0), h1 = (i + 1.5 + w3 / b) / vec2(80.0, 50.0);
        vec4 c = a.y * (a.x * textureLod(u_layers, h0, 0.0) + b.x * textureLod(u_layers, vec2(h1.x, h0.y), 0.0))
               + b.y * (a.x * textureLod(u_layers, vec2(h0.x, h1.y), 0.0) + b.x * textureLod(u_layers, h1, 0.0));
        return c * vec4(1.0, 1.0, WMAX, LMAX);
    }
    vec4 extra(vec2 p) { return textureLod(u_extra, clamp(place(p), 0.006, 0.994), 0.0); }

    // Treetops: one round crown in every small cell where enough grows.
    float crowns(vec2 p, float green, out float kind) {
        kind = 0.0;
        if (green < 0.30) return 0.0;
        float best = 0.0;
        for (int i = 0; i < 2; i++) {
            vec2 g = p / 3.1 + float(i) * vec2(0.5, 0.47) + float(i) * 9.0, id = floor(g);
            float h = hash21(id);
            if (h > (green - 0.22) * 1.5) continue;
            vec2 c = (fract(g) - 0.5 - 0.25 * (vec2(hash21(id + 1.0), hash21(id + 2.0)) - 0.5)) / 0.46;
            float r = length(c), a = atan(c.y, c.x);
            r *= 1.0 + 0.10 * sin(a * 6.0 + h * 30.0);
            float up = r < 1.0 ? (2.3 + 2.2 * hash21(id + 4.0)) * (0.45 + 0.55 * sqrt(1.0 - r * r)) : 0.0;
            if (up > best) { best = up; kind = 1.0 + hash21(id + 5.0); }
        }
        return best;
    }
    // The height of the land with fine detail added, in screen units.
    float land(vec2 p, out float kind) {
        vec4 l = layers(p);
        float rough = fbm(p * 0.17), bare = 1.0 - smoothstep(0.004, 0.035, l.g);
        float h = (l.r + l.g) * TALL;
        // Rock is full of ridges. Sand only has small ripples.
        float above = smoothstep(SEA, SEA + 0.06, l.r + l.g);
        h += bare * above * (3.2 * (0.5 - abs(rough - 0.5) * 2.0) + 0.7 * (vnoise(p * 0.8) - 0.5));
        h += (1.0 - bare) * above * 0.05 * sin(p.x * 0.9 + p.y * 2.3 + 5.0 * vnoise(p * 0.12));
        return h + crowns(p, extra(p).r * above, kind);
    }
    // The most that `land` and `water` can come to here. Cheap, so rays pass high above in few steps.
    float roof(vec2 p) {
        vec4 l = layers(p);
        return max((l.r + l.g + l.b) * TALL + 2.1 + (extra(p).r > 0.29 ? 4.6 : 0.0), SEA * TALL + 0.4);
    }
    float land(vec2 p) { float k; return land(p, k); }
    float wave(vec2 p) {
        float t = u_scene.x;
        return 0.46 * sin(p.x * 0.16 + p.y * 0.42 + t * 1.1) + 0.20 * sin(p.x * 0.31 - p.y * 0.55 + t * 1.6) + 0.30 * (vnoise(p * vec2(0.45, 0.9) + vec2(t * 0.5, t * 0.3)) - 0.5) + 0.16 * (vnoise(p * vec2(1.1, 2.3) - vec2(t * 0.8, -t * 0.5)) - 0.5);
    }
    // The top of the water: the sea, or a river on top of the land.
    float water(vec2 p, out float fresh) {
        vec4 l = layers(p);
        fresh = smoothstep(0.004, 0.012, l.b) * step(SEA - 0.004, l.r + l.g);
        return fresh > 0.0 ? (l.r + l.g + l.b) * TALL + 0.5 : SEA * TALL + wave(p) * 0.35;
    }
    vec3 sky(vec2 at) {
        float k = clamp(1.0 - at.y / HORIZON, 0.0, 1.0);
        vec3 c = mix(vec3(1.0, 0.44, 0.17), vec3(0.42, 0.38, 0.44), smoothstep(0.0, 0.42, k));
        c = mix(c, vec3(0.05, 0.17, 0.38), smoothstep(0.3, 1.0, k));
        vec2 s = (at - vec2(0.13, 0.125)) * vec2(1.6, 1.0);
        float r = length(s);
        c += vec3(0.9, 0.38, 0.09) * exp(-r * 7.0);
        // Towers of cloud, lit from the side of the sun.
        vec2 q = vec2(at.x * 5.0 + u_scene.x * 0.01, at.y * 13.0);
        float low = fbm(q + 0.4 * fbm(q * 2.0)), lit = fbm(q + vec2(-0.16, -0.22) + 0.4 * fbm(q * 2.0 + vec2(-0.3, -0.4)));
        float cover = smoothstep(0.46, 0.62, low + 0.10 * sin(at.x * 7.0 + 1.0) - 0.10 * smoothstep(0.55, 1.0, k));
        vec3 puff = mix(vec3(0.23, 0.16, 0.25), vec3(1.25, 0.62, 0.32), clamp(0.5 + (low - lit) * 4.5, 0.0, 1.0));
        c = mix(c, puff, cover * 0.9);
        c = mix(c, vec3(5.0, 3.0, 1.2), smoothstep(0.030, 0.024, r) * (1.0 - 0.6 * cover));
        // Islands far away.
        float ridge = 0.045 * exp(-pow((at.x - 0.80) * 8.0, 2.0)) + 0.024 * exp(-pow((at.x - 0.90) * 15.0, 2.0)) + 0.020 * exp(-pow((at.x - 0.55) * 14.0, 2.0)) + 0.004 * vnoise(vec2(at.x * 60.0, 1.0));
        if (at.y > HORIZON - ridge) c = mix(vec3(0.20, 0.14, 0.24), vec3(0.62, 0.30, 0.20), 0.35 + 0.4 * smoothstep(ridge, 0.0, HORIZON - at.y));
        return c;
    }
    vec3 vivid(vec3 c, float much) { return max(mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, much), 0.0); }
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }
    float shade(vec2 p, float z) {
        float open = 1.0;
        for (int i = 1; i < 22; i++) {
            float far = 0.7 * float(i) + 0.05 * float(i * i);
            vec3 q = vec3(p, z + 0.3) + SUN * far;
            if (q.z - roof(q.xy) > 1.6) continue;
            open = min(open, 0.5 + (q.z - land(q.xy)) * 1.6 / (0.6 + far * 0.18));
            if (open < 0.0) break;
        }
        return smoothstep(0.0, 1.0, open);
    }
    vec3 lava(vec2 p, float deep) {
        float t = u_scene.x;
        vec2 q = p * 0.34;
        float a = fbm(q + vec2(t * 0.10, -t * 0.16) + 1.6 * fbm(q * 1.3 - t * 0.07)), crust = smoothstep(0.42, 0.60, a);
        return mix(mix(vec3(5.0, 1.9, 0.25), vec3(2.6, 0.32, 0.02), smoothstep(0.28, 0.46, a)), vec3(0.10, 0.020, 0.012), crust * (0.92 - 0.5 * smoothstep(0.05, 0.3, deep)));
    }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        float t = u_scene.x;
        vec3 col = sky(uv);
        float z = 40.0, last = z, kind = 0.0, fresh = 0.0;
        bool hit = false;
        // Walk down the slanted line until the ground or the water is higher than the line.
        for (int i = 0; i < 110; i++) {
            vec2 p = vec2(s.x, s.y + z);
            if (p.y < TOP) break;
            float room = z - roof(p);
            if (room > 0.5) { last = z; z -= clamp(room * 0.36, 0.16, 1.6); continue; }
            float top = max(land(p), water(p, fresh)), gap = z - top;
            if (gap < 0.0) { hit = true; break; }
            last = z;
            z -= clamp(gap * 0.36, 0.16, 1.6);
        }
        if (hit) {
            for (int j = 0; j < 6; j++) {
                float mid = 0.5 * (z + last);
                vec2 p = vec2(s.x, s.y + mid);
                if (mid < max(land(p), water(p, fresh))) z = mid; else last = mid;
            }
            vec2 p = vec2(s.x, s.y + z);
            float ground = land(p, kind), wet = water(p, fresh);
            vec4 l = layers(p), e = extra(p);
            float k = 0.16;
            vec3 n = normalize(vec3(land(p - vec2(k, 0.0)) - land(p + vec2(k, 0.0)), land(p - vec2(0.0, k)) - land(p + vec2(0.0, k)), 2.0 * k));
            float solid = l.r + l.g, open = shade(p, ground);
            // Light from the sun, the sky, and the glow of lava close by.
            float hot = 0.0;
            for (int i = 0; i < 6; i++) { float a = float(i) * 1.047; hot += layers(p + 3.2 * vec2(cos(a), sin(a))).a + layers(p + 6.5 * vec2(cos(a + 0.5), sin(a + 0.5))).a; }
            float dip = clamp(0.62 + (ground - 0.25 * (land(p + vec2(1.6, 0.0)) + land(p - vec2(1.6, 0.0)) + land(p + vec2(0.0, 1.6)) + land(p - vec2(0.0, 1.6)))) * 0.45, 0.25, 1.15);
            vec3 lit = vec3(1.30, 0.86, 0.50) * 2.3 * max(dot(n, SUN), 0.0) * open + vec3(0.26, 0.32, 0.46) * dip * (0.6 + 0.4 * n.z);
            lit += vec3(1.0, 0.24, 0.03) * min(hot * 1.7, 2.6);
            float grain = fbm(p * 0.7), fine = vnoise(p * 3.1);
            vec3 rock = mix(vec3(0.055, 0.050, 0.060), vec3(0.20, 0.155, 0.145), smoothstep(0.3, 0.7, grain)) * (0.7 + 0.5 * sin(ground * 2.6 + grain * 5.0) * 0.4 + 0.2 * fine);
            vec3 sand = mix(vec3(0.62, 0.40, 0.20), vec3(0.92, 0.68, 0.38), grain * 0.7 + fine * 0.3);
            float damp = clamp(e.a + smoothstep(0.035, 0.0, solid - SEA), 0.0, 1.0);
            sand *= mix(vec3(1.0), vec3(0.50, 0.44, 0.40), damp * 0.8);
            vec3 paint = mix(rock, sand, smoothstep(0.006, 0.032, l.g) * smoothstep(0.30, 0.62, n.z));
            float moss = smoothstep(0.04, 0.34, e.r + 0.20 * (grain - 0.5)) * smoothstep(0.30, 0.6, n.z);
            paint = mix(paint, mix(vec3(0.08, 0.20, 0.04), vec3(0.34, 0.46, 0.09), grain) * (0.7 + 0.5 * fine), moss);
            if (kind > 0.5) paint = mix(vec3(0.045, 0.17, 0.05), vec3(0.30, 0.44, 0.08), (kind - 1.0) * 0.7 + 0.3 * fine) * (0.55 + 0.6 * smoothstep(0.3, 0.95, n.z));
            vec3 dry = paint * lit;
            if (e.b > 0.02) {
                float crack = pow(1.0 - abs(2.0 * fbm(p * 0.55 + 4.0) - 1.0), 7.0);
                dry += vec3(3.2, 0.55, 0.04) * e.b * (0.12 + 1.9 * crack);
            }
            if (l.a > 0.004) dry = mix(dry, lava(p, l.a), smoothstep(0.004, 0.012, l.a));
            col = dry;
            if (wet > ground - 0.02 && l.a < 0.01) {
                float deep = max(wet - ground, 0.0), run = fresh > 0.5 ? 1.0 : 0.0;
                vec2 flow = run > 0.5 ? vec2(0.0, -t * 5.0) : vec2(0.0);
                vec2 q = p + flow;
                vec3 w = normalize(vec3(wave(q - vec2(0.3, 0.0)) - wave(q + vec2(0.3, 0.0)), wave(q - vec2(0.0, 0.3)) - wave(q + vec2(0.0, 0.3)), 1.5));
                // Light that goes down loses red first. What comes back is turquoise over sand and blue where it is deep.
                vec3 through = exp(-deep * vec3(0.95, 0.26, 0.20) * mix(0.62, 0.9, run));
                float net = caustic(p * 0.055 + 0.3, t * 0.7);
                vec3 bed = paint * (lit + vec3(1.0, 0.9, 0.6) * net * 0.22 * open);
                vec3 body = mix(vec3(0.006, 0.075, 0.15), vec3(0.02, 0.34, 0.38), exp(-deep * 0.16));
                vec3 look = normalize(vec3(0.0, 0.72, 0.70)), back = reflect(-look, w);
                float skim = 0.03 + 0.97 * pow(1.0 - max(dot(look, w), 0.0), 4.0);
                skim = mix(skim, min(skim + 0.30, 1.0), smoothstep(44.0, TOP, p.y));
                vec3 mirror = mix(vec3(0.95, 0.46, 0.22), vec3(0.16, 0.27, 0.44), smoothstep(0.1, 0.9, back.z));
                vec3 sea = bed * through + body * (1.0 - through);
                sea = mix(sea, mirror, skim);
                float glint = pow(max(dot(back, normalize(vec3(-0.16, -0.78, 0.62))), 0.0), 420.0) * smoothstep(90.0, 10.0, abs(p.x - 22.0));
                sea += vec3(1.9, 1.15, 0.55) * glint * 1.4;
                // Foam: a line that breathes at the shore, and streaks where a river runs steeply.
                float line = 0.5 + 0.5 * sin(deep * 3.2 - t * 1.7 + 4.0 * vnoise(p * 0.13)), lace = vnoise(p * 1.4 + t * 0.3) * 0.6 + 0.4 * vnoise(p * 3.7 - t * 0.4);
                float foam = smoothstep(2.4, 0.0, deep) * smoothstep(0.55, 0.95, line + 0.35 * lace) + smoothstep(0.55, 0.0, deep);
                foam = max(foam * (1.0 - 0.6 * run), run * smoothstep(0.62, 0.85, vnoise(vec2(p.x * 1.1, (p.y - t * 9.0) * 0.32))) * 0.7);
                sea = mix(sea, vec3(1.15, 1.0, 0.88) * (0.45 + 0.55 * open), clamp(foam * (0.45 + 0.75 * lace), 0.0, 0.92));
                col = mix(dry, sea, smoothstep(-0.02, 0.10, wet - ground));
            }
            // The orb throws its own light down.
            vec2 off = (place(p) - u_orb.xy) * vec2(160.0, 100.0);
            vec3 tint = u_scene.y < 0.5 ? vec3(0.35, 0.80, 1.0) : u_scene.y < 1.5 ? vec3(1.0, 0.62, 0.18) : u_scene.y < 2.5 ? vec3(0.10, 0.70, 1.0) : vec3(1.0, 0.22, 0.03);
            col += tint * (0.25 + 0.6 * u_orb.z + 0.5 * step(0.5, u_orb.w)) * exp(-dot(off, off) * 0.012) * (0.25 + paint);
            col = mix(col, vec3(0.86, 0.38, 0.17), 0.42 * smoothstep(38.0, TOP + 2.0, p.y) * smoothstep(20.0, 5.0, z));
        }
        // Steam over quenched lava and smoke from the crater: walk along the line again and add up what is there.
        float seen_through = 1.0;
        vec3 mist = vec3(0.0);
        for (int i = 0; i < 26; i++) {
            float up = 58.0 - 1.9 * (float(i) + hash21(gl_FragCoord.xy + fract(t) * 60.0));
            if (hit && up < z) break;
            vec2 p = vec2(s.x, s.y + up);
            float rise = up - 12.0;
            vec2 lean = vec2(p.x - max(rise, 0.0) * 0.28, p.y);
            float some = extra(lean).g * smoothstep(26.0, 6.0, up) * 1.3;
            vec2 c = p - vec2(40.0 + max(up - 20.0, 0.0) * 0.55, 50.6);
            float wide = 3.0 + max(up - 20.0, 0.0) * 0.26, stem = exp(-dot(c, c) / (wide * wide)) * smoothstep(19.0, 25.0, up);
            float thick = (some + stem * 1.1) * smoothstep(0.30, 0.72, fbm(vec2(p.x * 0.17 - t * 0.25, (p.y - up) * 0.19 + up * 0.02 + t * 0.55)));
            if (thick < 0.005) continue;
            float a = 1.0 - exp(-thick * 0.75);
            vec3 puff = mix(mix(vec3(0.30, 0.24, 0.27), vec3(0.85, 0.50, 0.33), 0.2 + 0.7 * vnoise(vec2(p.x * 0.3 - t * 0.35, up * 0.26 - t * 0.5))), vec3(1.9, 0.42, 0.06), stem * smoothstep(30.0, 20.0, up) * 0.8);
            if (some > stem) puff = vec3(1.25, 1.10, 1.0);
            mist += puff * a * seen_through;
            seen_through *= 1.0 - a;
        }
        col = col * seen_through + mist;
        // The Breath: a ball of whatever it holds.
        vec2 b = (s - u_ball.xy) / u_ball.z;
        float r = length(b);
        vec3 tint = u_scene.y < 0.5 ? vec3(0.25, 0.75, 1.0) : u_scene.y < 1.5 ? vec3(1.0, 0.58, 0.16) : u_scene.y < 2.5 ? vec3(0.08, 0.62, 1.0) : vec3(1.0, 0.20, 0.02);
        col += tint * 0.35 * exp(-max(r - 1.0, 0.0) * 2.6);
        if (r < 1.0) {
            vec3 n = vec3(b, sqrt(1.0 - r * r));
            vec2 q = n.xy / (0.5 + n.z) * 1.6;
            q = turn(t * 0.7 + 1.6 * r) * q;
            float swirl = fbm(q * 1.5 + 1.5 * fbm(q * 1.2 + t * 0.4));
            vec3 stuff = u_scene.y < 0.5 ? mix(vec3(0.03, 0.10, 0.22), vec3(0.30, 0.65, 0.85), swirl) : u_scene.y < 1.5 ? mix(vec3(0.35, 0.17, 0.06), vec3(1.05, 0.72, 0.34), swirl * 1.2) : u_scene.y < 2.5 ? mix(vec3(0.0, 0.10, 0.30), vec3(0.20, 0.85, 1.05), swirl * 1.2) : mix(vec3(4.0, 1.2, 0.10), vec3(0.22, 0.03, 0.01), smoothstep(0.35, 0.6, swirl));
            float lit = max(dot(n, normalize(vec3(-0.6, -0.55, 0.6))), 0.0);
            vec3 ball = stuff * (u_scene.y > 2.5 ? 1.0 : 0.35 + 1.3 * lit) + tint * pow(1.0 - n.z, 2.2) * 1.5;
            ball += vec3(1.6, 1.4, 1.2) * pow(max(dot(n, normalize(vec3(-0.42, -0.50, 0.76))), 0.0), 60.0);
            col = mix(col, ball, smoothstep(1.0, 0.93, r));
        }
        col = film(vivid(col * 0.86, 1.10));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.5 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct BreathUniforms { u_scene: float4, u_orb: float4, u_ball: float4 }

fn fill_island(numbers: BreathUniforms) {
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, terrain_tex, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, extra_tex, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
}

fn orb_height(time: f64) -> f64 { return 15.0 + 1.1 * sin(time * 3.4) - (if action_mode != 0 { 1.8 } else { 0.0 }); }

var effect = gfx::Pipeline { 0 };
var terrain_tex = gfx::Texture { 0 };
var extra_tex = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };

fn gauss(x: f64, y: f64, cx: f64, cy: f64, rx: f64, ry: f64) -> f64 {
    let dx = (x - cx) / rx;
    let dy = (y - cy) / ry;
    return exp(-0.5 * (dx * dx + dy * dy));
}

fn hash2(x: f64, y: f64) -> f64 {
    let v = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - floor(v);
}

fn noise2(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let a = hash2(ix, iy);
    let b = hash2(ix + 1.0, iy);
    let c = hash2(ix, iy + 1.0);
    let d = hash2(ix + 1.0, iy + 1.0);
    return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy;
}

fn smooth01(u: f64) -> f64 {
    let c = clamp(u, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

fn build_island() {
    for y in GH {
        for x in GW {
            let u = x / 80.0;
            let v = y / 50.0;
            let i = y * GW + x;

            let border = smooth01(u / 0.12) * smooth01((1.0 - u) / 0.12)
                       * smooth01(v / 0.15) * smooth01((1.0 - v) / 0.14);

            let dx = (u - 0.50) / 0.38;
            let dy = (v - 0.55) / 0.33;
            let dome = max(0.0, 1.0 - (dx * dx + dy * dy));
            let base = 0.03 + 0.28 * pow(dome, 0.72);

            let vol = 0.50 * gauss(u, v, 0.25, 0.36, 0.105, 0.115);
            let crater = 0.24 * gauss(u, v, 0.25, 0.36, 0.044, 0.050);

            let highland = 0.32 * gauss(u, v, 0.56, 0.28, 0.14, 0.11);
            let lake_basin = 0.12 * gauss(u, v, 0.51, 0.32, 0.068, 0.060);

            let gorge_cx = 0.49 - 0.045 * sin((v - 0.28) * 6.5);
            let gorge_env = smooth01((v - 0.24) / 0.10) * smooth01((0.92 - v) / 0.12);
            let gorge = 0.18 * exp(-0.5 * pow((u - gorge_cx) / 0.048, 2.0)) * gorge_env;

            let east_plateau = 0.15 * gauss(u, v, 0.74, 0.60, 0.12, 0.13);
            let rough = 0.055 * (noise2(x / 7.5, y / 7.5) - 0.5)
                      + 0.022 * (noise2(x / 3.2 + 13.0, y / 3.2 + 7.0) - 0.5);

            var r_h = 0.03 + max(0.0, (base + vol - crater + highland - lake_basin + east_plateau - gorge + rough - 0.03)) * border;

            var s_h = 0.0;
            if r_h > 0.08 {
                let west_dune = 0.14 * gauss(u, v, 0.30, 0.67, 0.10, 0.11);
                let east_sand = 0.08 * gauss(u, v, 0.74, 0.60, 0.15, 0.15);
                let valley_sand = 0.042 * (1.0 - clamp((r_h - 0.36) * 3.5, 0.0, 1.0));
                s_h = max(0.0, (west_dune + east_sand + valley_sand) * border);
            }
            let crater_mask = clamp(1.0 - gauss(u, v, 0.25, 0.36, 0.092, 0.102) * 1.45, 0.0, 1.0);
            s_h = s_h * crater_mask;

            rock[i] = clamp(r_h, 0.02, 0.82);
            sand[i] = clamp(s_h, 0.0, 0.90 - rock[i]);
            water[i] = 0.0;
            lava[i] = 0.0;
            veg[i] = 0.0;
            steam[i] = 0.0;
            cool_glow[i] = 0.0;
            wet[i] = 0.0;

            let cd = hypot((u - 0.25) / 0.044, (v - 0.36) / 0.050);
            if cd < 1.0 {
                lava[i] = 0.11 * (1.0 - cd * cd);
            }

            let north_veg = gauss(u, v, 0.58, 0.36, 0.14, 0.10) + 0.7 * gauss(u, v, 0.42, 0.44, 0.08, 0.11);
            if rock[i] + sand[i] > SEA_LEVEL + 0.04 && crater_mask > 0.6 && north_veg > 0.22 {
                veg[i] = clamp((north_veg - 0.22) * 1.4, 0.0, 0.82);
            }
        }
    }
}

fn solid_at(i: i64) -> f64 { return rock[i] + sand[i]; }

fn sand_slump_pass() {
    let TALUS = 0.028;
    let RATE = 0.36;
    for i in N { delta[i] = 0.0; }
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let si = sand[i];
            if si < 0.0005 { continue; }
            let h = rock[i] + si;
            var fe = max(0.0, h - solid_at(i + 1) - TALUS);
            var fw = max(0.0, h - solid_at(i - 1) - TALUS);
            var fs = max(0.0, h - solid_at(i + GW) - TALUS);
            var fn_ = max(0.0, h - solid_at(i - GW) - TALUS);
            let sum = fe + fw + fs + fn_;
            if sum <= 0.0 { continue; }
            let give = min(si, sum * RATE);
            let k = give / sum;
            fe *= k; fw *= k; fs *= k; fn_ *= k;
            delta[i] -= give;
            delta[i + 1] += fe;
            delta[i - 1] += fw;
            delta[i + GW] += fs;
            delta[i - GW] += fn_;
        }
    }
    for i in N { sand[i] = clamp(sand[i] + delta[i], 0.0, max(0.0, 0.90 - rock[i])); }
}

fn fluids_step(cool_on: bool) {
    // 1. Mountain freshwater spring feeding the central highland lake & river
    for dy in 3 {
        for dx in 3 {
            let at = (14 + dy) * GW + (40 + dx);
            water[at] = min(WMAX, water[at] + 0.011);
        }
    }
    // 2. Caldera magma pool (kept neatly contained inside the volcanic crater)
    for dy in 3 {
        for dx in 3 {
            let at = (17 + dy) * GW + (19 + dx);
            if lava[at] < 0.11 {
                lava[at] = min(0.11, lava[at] + 0.0018);
            }
        }
    }

    // 3. Water shallow-heightfield flow (2 passes)
    let KW = 0.22;
    for pass in 2 {
        for i in N { delta[i] = 0.0; }
        for y in 1..(GH - 1) {
            for x in 1..(GW - 1) {
                let i = y * GW + x;
                let wi = water[i];
                if wi < 0.0002 { continue; }
                let s = rock[i] + sand[i] + wi;
                let s_e = max(rock[i + 1] + sand[i + 1] + water[i + 1], SEA_LEVEL);
                let s_w = max(rock[i - 1] + sand[i - 1] + water[i - 1], SEA_LEVEL);
                let s_s = max(rock[i + GW] + sand[i + GW] + water[i + GW], SEA_LEVEL);
                let s_n = max(rock[i - GW] + sand[i - GW] + water[i - GW], SEA_LEVEL);
                var fe = max(0.0, (s - s_e) * KW);
                var fw = max(0.0, (s - s_w) * KW);
                var fs = max(0.0, (s - s_s) * KW);
                var fn_ = max(0.0, (s - s_n) * KW);
                let tot = fe + fw + fs + fn_;
                if tot <= 0.0 { continue; }
                let sc = min(1.0, wi / tot);
                fe *= sc; fw *= sc; fs *= sc; fn_ *= sc;
                delta[i] -= (fe + fw + fs + fn_);
                delta[i + 1] += fe;
                delta[i - 1] += fw;
                delta[i + GW] += fs;
                delta[i - GW] += fn_;
            }
        }
        for i in N {
            var w = max(0.0, water[i] + delta[i]);
            if rock[i] + sand[i] < SEA_LEVEL - 0.008 {
                w = w * 0.65;
            }
            water[i] = min(WMAX, w);
        }
    }

    // 4. Viscous lava flow
    let KL = 0.075;
    for i in N { delta2[i] = 0.0; }
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let li = lava[i];
            if li < 0.0008 { continue; }
            let s = rock[i] + sand[i] + li;
            var fe = max(0.0, (s - (rock[i + 1] + sand[i + 1] + lava[i + 1])) * KL);
            var fw = max(0.0, (s - (rock[i - 1] + sand[i - 1] + lava[i - 1])) * KL);
            var fs = max(0.0, (s - (rock[i + GW] + sand[i + GW] + lava[i + GW])) * KL);
            var fn_ = max(0.0, (s - (rock[i - GW] + sand[i - GW] + lava[i - GW])) * KL);
            let tot = fe + fw + fs + fn_;
            if tot <= 0.0 { continue; }
            let sc = min(1.0, li / tot);
            fe *= sc; fw *= sc; fs *= sc; fn_ *= sc;
            delta2[i] -= (fe + fw + fs + fn_);
            delta2[i + 1] += fe;
            delta2[i - 1] += fw;
            delta2[i + GW] += fs;
            delta2[i - GW] += fn_;
        }
    }
    for i in N { lava[i] = clamp(lava[i] + delta2[i], 0.0, LMAX); }

    // Keep outer ocean rim clean
    for x in GW {
        lava[x] = 0.0; lava[(GH - 1) * GW + x] = 0.0;
        water[x] = 0.0; water[(GH - 1) * GW + x] = 0.0;
    }
    for y in GH {
        lava[y * GW] = 0.0; lava[y * GW + (GW - 1)] = 0.0;
        water[y * GW] = 0.0; water[y * GW + (GW - 1)] = 0.0;
    }

    // 5. Phase reaction: Lava + Water -> Solid Dark Volcanic Basalt Dam + White Steam!
    // Also naturally cools thin spread-out lava outside the volcano into permanent basalt rock!
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let li = lava[i];
            let wi = water[i];
            let in_caldera = (x - 20) * (x - 20) + (y - 18) * (y - 18) <= 18;
            let in_sea = (rock[i] + sand[i]) < SEA_LEVEL + 0.008;
            let adj_w = wi + 0.55 * (water[i + 1] + water[i - 1] + water[i + GW] + water[i - GW]);

            if cool_on && li > 0.003 && (adj_w > 0.004 || in_sea) {
                // Fast decisive quenching right at the water boundary -> solid basalt dam!
                let react = min(li, 0.042 + adj_w * 0.55);
                lava[i] = max(0.0, li - react);
                water[i] = max(0.0, wi - react * 0.25);
                rock[i] = min(0.76, rock[i] + react * 1.05);
                // Keep sand underneath capped cleanly so basalt emerges visibly on top!
                sand[i] = max(0.0, sand[i] - react * 0.75);
                cool_glow[i] = min(1.0, cool_glow[i] + 0.75);
                steam[i] = min(1.0, steam[i] + 0.82);
                veg[i] = max(0.0, veg[i] - 0.5);
            } else if cool_on && li > 0.002 && !in_caldera {
                // Gradually cool exposed poured lava into dark basalt rock over ~3 seconds!
                let air_cool = min(li, 0.0042);
                lava[i] = max(0.0, li - air_cool);
                rock[i] = min(0.76, rock[i] + air_cool * 0.95);
                sand[i] = max(0.0, sand[i] - air_cool * 0.65);
                cool_glow[i] = min(1.0, cool_glow[i] + 0.14);
                veg[i] = max(0.0, veg[i] - 0.15);
            } else if li > 0.006 && in_caldera {
                steam[i] = min(0.38, steam[i] + 0.018);
            }

            let moist = wi * 5.2 + 0.44 * (wet[i + 1] + wet[i - 1] + wet[i + GW] + wet[i - GW]) * 0.25;
            wet[i] = clamp(wet[i] * 0.90 + min(1.0, moist) * 0.12, 0.0, 1.0);
            let h = rock[i] + sand[i];
            if sand[i] > 0.012 && h > SEA_LEVEL + 0.015 && wi < 0.014 && li < 0.003 && wet[i] > 0.20 {
                veg[i] = min(1.0, veg[i] + 0.018 * (wet[i] - 0.16));
            } else if wi > 0.024 {
                veg[i] = max(0.0, veg[i] - 0.010);
            }

            steam[i] = max(0.0, steam[i] * 0.935 - 0.004);
            cool_glow[i] = max(0.0, cool_glow[i] * 0.985 - 0.0014);
        }
    }
}

fn scoop_at(cx: f64, cy: f64, radius: f64) {
    if held_amt >= 0.98 { return; }
    let x0 = max(1.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 2.0, ceil(cx + radius)) as i64;
    let y0 = max(1.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 2.0, ceil(cy + radius)) as i64;

    if held_kind == KIND_NONE || held_amt < 0.02 {
        var sum_l = 0.0;
        var sum_w = 0.0;
        var sum_s = 0.0;
        for y in y0..(y1 + 1) {
            for x in x0..(x1 + 1) {
                let d = hypot(x - cx, y - cy) / radius;
                if d < 1.0 {
                    let i = y * GW + x;
                    let w = 1.0 - d * d;
                    sum_l += lava[i] * w;
                    sum_w += (water[i] + max(0.0, SEA_LEVEL - solid_at(i)) * 0.5) * w;
                    sum_s += sand[i] * w;
                }
            }
        }
        if sum_l > 0.04 { held_kind = KIND_LAVA; }
        else if sum_w > 0.06 && sum_w > sum_s * 0.55 { held_kind = KIND_WATER; }
        else if sum_s > 0.03 { held_kind = KIND_SAND; }
        else { held_kind = KIND_WATER; }
    }

    var gained = 0.0;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                let falloff = 1.0 - d * d;
                if held_kind == KIND_SAND {
                    let take = min(sand[i], 0.015 * falloff);
                    sand[i] -= take;
                    veg[i] = max(0.0, veg[i] - take * 4.0);
                    gained += take;
                } else if held_kind == KIND_LAVA {
                    let take = min(lava[i], 0.012 * falloff);
                    lava[i] -= take;
                    gained += max(take, 0.008 * falloff);
                } else if held_kind == KIND_WATER {
                    let take = min(water[i], 0.016 * falloff);
                    water[i] -= take;
                    let ocean_avail = if solid_at(i) < SEA_LEVEL + 0.02 { 0.012 * falloff } else { 0.0 };
                    gained += max(take, ocean_avail);
                }
            }
        }
    }
    held_amt = clamp(held_amt + gained * 0.26, 0.0, 1.0);
}

fn pour_at(cx: f64, cy: f64, radius: f64) {
    if held_amt <= 0.005 || held_kind == KIND_NONE {
        held_amt = 0.0;
        held_kind = KIND_NONE;
        return;
    }
    let x0 = max(1.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 2.0, ceil(cx + radius)) as i64;
    let y0 = max(1.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 2.0, ceil(cy + radius)) as i64;

    var spent = 0.0;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                let falloff = 1.0 - d * d;
                if held_kind == KIND_SAND {
                    let add = 0.012 * falloff;
                    sand[i] = min(max(0.0, 0.84 - rock[i]), sand[i] + add);
                    spent += add;
                } else if held_kind == KIND_LAVA {
                    // Balanced lava pour volume so it quenches cleanly into a solid basalt ridge!
                    let add = 0.0068 * falloff;
                    lava[i] = min(LMAX, lava[i] + add);
                    spent += add * 1.65;
                } else if held_kind == KIND_WATER {
                    let add = 0.011 * falloff;
                    water[i] = min(WMAX, water[i] + add);
                    wet[i] = min(1.0, wet[i] + 0.32 * falloff);
                    spent += add;
                }
            }
        }
    }
    held_amt = max(0.0, held_amt - spent * 0.036);
    if held_amt <= 0.005 {
        held_amt = 0.0;
        held_kind = KIND_NONE;
    }
}

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }

// Clean 30-second choreography matching the 0:30 player timeline:
// 1) Scoop golden sand -> pour sloped causeway across lower gorge
// 2) Scoop molten volcano lava -> pour across river -> solid black volcanic basalt dam + steam!
// 3) Watch highland turquoise water pool behind the new rock dam, scoop water -> bloom eastern oasis!
fn autopilot_step(t: f64, brush: f64) {
    action_mode = 0;
    if t < 1.6 {
        let u = smooth01(t / 1.6);
        orb_x = lerp(34.0, 24.0, u);
        orb_y = lerp(28.0, 33.5, u);
    } else if t < 4.5 {
        let u = (t - 1.6) / 2.9;
        orb_x = 24.0 + 3.0 * sin(u * 4.5);
        orb_y = 33.5 + 1.8 * cos(u * 3.8);
        action_mode = 1;
        if held_kind == KIND_NONE { held_kind = KIND_SAND; }
        scoop_at(orb_x, orb_y, brush);
    } else if t < 5.7 {
        let u = smooth01((t - 4.5) / 1.2);
        orb_x = lerp(24.0, 35.0, u);
        orb_y = lerp(33.5, 34.5, u);
    } else if t < 8.8 {
        let u = (t - 5.7) / 3.1;
        orb_x = lerp(35.0, 44.5, u);
        orb_y = 34.5 + 1.0 * sin(u * 5.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush); }
    } else if t < 10.2 {
        let u = smooth01((t - 8.8) / 1.4);
        orb_x = lerp(44.5, 20.0, u);
        orb_y = lerp(34.5, 18.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    } else if t < 13.0 {
        let u = (t - 10.2) / 2.8;
        orb_x = 20.0 + 1.4 * sin(u * 6.0);
        orb_y = 18.0 + 1.0 * cos(u * 5.5);
        action_mode = 1;
        held_kind = KIND_LAVA;
        scoop_at(orb_x, orb_y, brush);
    } else if t < 14.2 {
        let u = smooth01((t - 13.0) / 1.2);
        orb_x = lerp(20.0, 34.5, u);
        orb_y = lerp(18.0, 24.5, u);
    } else if t < 17.8 {
        // Pour molten lava straight across the flowing river -> solid black volcanic rock dam!
        let u = (t - 14.2) / 3.6;
        orb_x = lerp(34.5, 43.5, u);
        orb_y = 24.5 + 0.6 * sin(u * 6.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush * 0.85); }
    } else if t < 20.2 {
        // Hover calmly watching the lava quench into dark basalt rock while turquoise river pools behind it!
        let u = smooth01((t - 17.8) / 2.4);
        orb_x = lerp(43.5, 40.5, u);
        orb_y = lerp(24.5, 18.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    } else if t < 22.8 {
        let u = (t - 20.2) / 2.6;
        orb_x = 40.5 + 1.8 * sin(u * 5.0);
        orb_y = 18.0 + 1.1 * cos(u * 4.5);
        action_mode = 1;
        held_kind = KIND_WATER;
        scoop_at(orb_x, orb_y, brush);
    } else if t < 24.0 {
        let u = smooth01((t - 22.8) / 1.2);
        orb_x = lerp(40.5, 58.0, u);
        orb_y = lerp(18.0, 29.0, u);
    } else if t < 27.6 {
        let u = (t - 24.0) / 3.6;
        orb_x = 58.0 + 3.6 * sin(u * 4.0);
        orb_y = 29.0 + 2.0 * cos(u * 4.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush); }
    } else {
        let u = smooth01((t - 27.6) / 2.4);
        orb_x = lerp(58.0, 34.0, u);
        orb_y = lerp(29.0, 28.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    }
}

fn world_step(cool_on: bool, slump_on: bool) {
    if slump_on { sand_slump_pass(); }
    fluids_step(cool_on);
    tick += 1;
}

fn rebuild(cool_on: bool, slump_on: bool) {
    build_island();
    held_kind = KIND_NONE;
    held_amt = 0.0;
    action_mode = 0;
    user_mode = 0;
    orb_x = 34.0;
    orb_y = 28.0;
    tick = 0;
    for i in PRE {
        if slump_on && i % 2 == 0 { sand_slump_pass(); }
        fluids_step(cool_on);
    }
    tick = 0;
}

fn pick(sx: f64, sy: f64) -> f64, f64, bool {
    let cx = clamp(sx / 2.0, 2.0, 77.0);
    var z = 44.0;
    while z > -2.0 {
        let cy = (sy + z - P0) / PS;
        if cy < 0.0 { return 0.0, 0.0, false; }
        if cy <= 49.0 {
            let ix = clamp(cx, 0.0, 79.0) as i64;
            let iy = clamp(cy, 0.0, 49.0) as i64;
            let i = iy * GW + ix;
            let h = max(rock[i] + sand[i] + water[i] + lava[i], SEA_LEVEL);
            if z <= h * HS { return cx, clamp(cy, 2.0, 47.0), true; }
        }
        z -= 0.35;
    }
    return 0.0, 0.0, false;
}

fn surface_screen(gx: f64, gy: f64) -> f64, f64, f64 {
    let ix = clamp(gx, 0.0, 79.0) as i64;
    let iy = clamp(gy, 0.0, 49.0) as i64;
    let i = iy * GW + ix;
    let h = max(rock[i] + sand[i] + water[i] + lava[i], SEA_LEVEL);
    return gx * 2.0, P0 + gy * PS - h * HS, h;
}

fn upload() {
    for i in N {
        terrain_px[i * 4]     = (clamp(rock[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 1] = (clamp(sand[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 2] = (clamp(water[i] / WMAX, 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 3] = (clamp(lava[i] / LMAX, 0.0, 1.0) * 255.0 + 0.5) as u8;

        extra_px[i * 4]     = (clamp(veg[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 1] = (clamp(steam[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 2] = (clamp(cool_glow[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 3] = (clamp(wet[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
    }
    gfx::update_texture(terrain_tex, terrain_px[..]);
    gfx::update_texture(extra_tex, extra_px[..]);
}

fn draw_village_totem(time: f64) {
    let hx = 56.0;
    let hy = 37.5;
    let sx, sy, h = surface_screen(hx, hy);
    if h < SEA_LEVEL + 0.015 { return; }

    let pulse = 0.70 + 0.30 * sin(time * 3.8);
    // Five huts with thatched roofs round a carved stone that glows.
    for k in 6 {
        let angle = k * 1.05 + 0.4;
        let ux, uy, uh = surface_screen(hx + 4.6 * cos(angle), hy + 3.2 * sin(angle));
        if k == 3 {
            ell(sx + 1.4, sy + 0.5, 3.0, 1.1, "rgba(12,8,16,0.40)");
            quad(sx - 1.3, sy + 0.2, sx - 0.9, sy - 9.0, sx + 0.9, sy - 9.4, sx + 1.3, sy + 0.2, "#3b3440");
            quad(sx - 1.3, sy + 0.2, sx - 0.9, sy - 9.0, sx - 0.2, sy - 9.1, sx - 0.3, sy + 0.2, "#96705c");
            additive(true);
            for j in 3 { radial_glow(sx + 0.1, sy - 7.4 + j * 2.4, 1.5 + 0.8 * pulse, "rgba(90,215,255,0.8)", "rgba(40,120,255,0)"); }
            additive(false);
            for j in 3 { ell(sx + 0.1, sy - 7.4 + j * 2.4, 0.42, 0.62, "#c2f6ff"); }
            continue;
        }
        if uh < SEA_LEVEL + 0.01 { continue; }
        ell(ux + 1.6, uy + 0.5, 3.6, 1.2, "rgba(12,8,16,0.38)");
        rect(ux - 1.9, uy - 2.3, 3.8, 2.6, "#5a3420");
        rect(ux - 1.9, uy - 2.3, 1.5, 2.6, "#a8693c");
        rect(ux - 0.45, uy - 1.6, 0.95, 1.9, "#ffb54a");
        tri(ux - 3.0, uy - 1.9, ux + 3.0, uy - 1.9, ux + 0.1, uy - 5.9, "#7c4a22");
        tri(ux - 3.0, uy - 1.9, ux + 0.2, uy - 1.9, ux + 0.1, uy - 5.9, "#e0a052");
    }
}

fn draw_breath_orb(time: f64, brush: f64) {
    let gx, gy, gh = surface_screen(orb_x, orb_y);
    let hover_h = orb_height(time);
    let ox = gx;
    let oy = gy - hover_h;

    var core_col = "#e4fbff";
    var mid_col = "#36b8e8";
    var rim_col = "#aef2ff";
    if held_kind == KIND_SAND {
        core_col = "#fff0b0"; mid_col = "#d4922a"; rim_col = "#ffe082";
    } else if held_kind == KIND_WATER {
        core_col = "#d8ffff"; mid_col = "#1aa8dc"; rim_col = "#8ef6ff";
    } else if held_kind == KIND_LAVA {
        core_col = "#fff59e"; mid_col = "#f2480c"; rim_col = "#ff9d3b";
    }

    let rx = brush * 2.0;
    let ry = brush * 1.08;
    save();
    translate(gx, gy);
    scale(1.0, ry / max(rx, 0.1));
    ring_w(0.0, 0.0, rx, rim_col, 0.60, 2.2, 1.3);
    ring_w(0.0, 0.0, rx * 0.50, "rgba(255,255,255,0.42)", 0.40);
    restore();

    let beam_w = if action_mode != 0 { 1.15 } else { 0.45 };
    additive(true);
    line_w(gx, gy, ox, oy, mid_col, beam_w);
    line_w(gx, gy, ox, oy, "rgba(255,255,255,0.75)", beam_w * 0.32);

    if action_mode != 0 {
        let dir = if action_mode == 1 { -1.0 } else { 1.0 };
        for p in 11 {
            let phase = (time * 2.7 * dir + p * 0.091 + 100.0) % 1.0;
            let spread = 0.8 + phase * 1.9;
            let px_p = lerp(ox, gx, phase) + sin(phase * 13.0 + p * 1.9 + time * 6.5) * spread;
            let py_p = lerp(oy, gy, phase);
            let pr = 0.45 + 0.50 * sin(phase * PI);
            ell(px_p, py_p, pr, pr, core_col);
        }
    }

    additive(false);
}

fn draw_breath_hud(hover: bool) {
    let bx = 4.0;
    let by = 81.5;
    let bw = 44.0;
    let bh = 13.0;

    round_rect(bx, by, bw, bh, 2.2, "rgba(8,14,26,0.78)");
    ring_w(bx + 5.6, by + 6.5, 3.1, "rgba(255,255,255,0.22)", 0.45);

    var dot_col = "#56d0ff";
    if held_kind == KIND_SAND { dot_col = "#ebb03e"; }
    else if held_kind == KIND_WATER { dot_col = "#24c8f8"; }
    else if held_kind == KIND_LAVA { dot_col = "#ff5c1a"; }

    let r = 1.0 + held_amt * 2.0;
    ell(bx + 5.6, by + 6.5, r, r, dot_col);
    ell(bx + 4.9, by + 5.8, r * 0.35, r * 0.35, "#ffffff");

    if action_mode == 1 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("SCOOP SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("SCOOP LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("SCOOP WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else if action_mode == 2 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("POUR SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("POUR LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("POUR WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else if held_amt > 0.04 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("HOLD SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("HOLD LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("HOLD WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else {
        label(if hover { "HOLD: SCOOP" } else { "BREATH ORB" }, bx + 11.0, by + 2.2, "#c8dcff", 3.2);
    }

    round_rect(bx + 11.0, by + 7.8, 29.5, 2.7, 1.1, "rgba(255,255,255,0.14)");
    if held_amt > 0.01 {
        round_rect(bx + 11.0, by + 7.8, 29.5 * clamp(held_amt, 0.0, 1.0), 2.7, 1.1, dot_col);
    }
}

export "terrain-breath" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let cool_on = toggle("cool");
    let slump_on = toggle("slump");
    let brush = number_control("brush", 4.0);

    if !ready {
        effect = screen_shader(ISLAND_FS);
        terrain_tex = gfx::texture2d(80, 50);
        extra_tex = gfx::texture2d(80, 50);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        rebuild(cool_on, slump_on);
        last_cool = cool_on;
        last_slump = slump_on;
        ready = true;
    }

    let target = time % LOOP;
    let rules_changed = (cool_on != last_cool) || (slump_on != last_slump);
    if target < tick * STEP - 0.08 || (rules_changed && dt == 0.0) {
        rebuild(cool_on, slump_on);
    }
    last_cool = cool_on;
    last_slump = slump_on;

    let down = pointer_down();
    let scoop_key = pad_jump();
    let pour_key = pad_action();
    if hover && down && !was_down {
        user_mode = if held_amt > 0.10 { 1 } else { 0 };
    }
    if !hover {
        was_down = false;
    } else {
        was_down = down;
    }

    // Track cursor cleanly whenever hovering — autopilot NEVER fights the mouse!
    if hover {
        let cx, cy, ok = pick(px, py);
        if ok {
            let follow = if dt > 0.0 { clamp(dt * 15.0, 0.20, 0.85) } else { 1.0 };
            orb_x += (cx - orb_x) * follow;
            orb_y += (cy - orb_y) * follow;
        }
    }

    // Fixed 30Hz simulation ticks for BOTH autopilot AND player scooping/pouring (frame-rate independent!)
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 950 } else { 4 };
    for n in min(max(behind, 0), cap) {
        if hover {
            action_mode = 0;
            if scoop_key || (down && user_mode == 0) {
                action_mode = 1;
                scoop_at(orb_x, orb_y, brush);
                if held_amt >= 0.96 { user_mode = 1; }
            } else if pour_key || (down && user_mode == 1) {
                action_mode = 2;
                pour_at(orb_x, orb_y, brush);
                if held_amt <= 0.01 { user_mode = 0; }
            }
        } else {
            autopilot_step(tick * STEP, brush);
        }
        world_step(cool_on, slump_on);
    }

    upload();

    let gx, gy, gh = surface_screen(orb_x, orb_y);
    fill_island(BreathUniforms {
        float4 { time as f32, held_kind as f32, 0.0, 0.0 },
        float4 { (orb_x / 80.0) as f32, (orb_y / 50.0) as f32, held_amt as f32, action_mode as f32 },
        float4 { gx as f32, (gy - orb_height(time)) as f32, (3.4 + held_amt * 3.4) as f32, 0.0 },
    });

    draw_village_totem(time);
    draw_breath_orb(time, brush);
    draw_breath_hud(hover);
}
