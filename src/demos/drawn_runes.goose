namespace drawn_runes_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Draw a shape in the air to cast a spell. The game does not compare pictures. It boils the wobbly
// line down to a few directions, like "right, down-left, right", and looks that up in a book.

let LOOP = 16.0;
let MOST = 160;
let SPELLS = 3;

struct V { x: f64 = 0, y: f64 = 0 }
// Directions count clockwise from 0, right. 1 is down-right, 2 down, and so on up to 7, up-right.
let BOOK = [[0, 3, 0], [2, 0, 6], [7, 1, -1]];
let BOOK_LONG = [3, 3, 2];
let NAMES = ["FIRE", "FROST", "LIGHT"];

struct Pen { at: V[160] = [V {}; 160], count: i64 = 0, down: bool = false, live: f64 = -1 }
var pen = Pen {};
struct Reading { dirs: i64[8] = [0; 8], count: i64 = 0, spell: i64 = -1 }
struct Cast { spell: i64 = -1, since: f64 = 9 }
var cast = Cast {};
var last = -1.0;
var replayed = -1;

fn add(x: f64, y: f64) {
    if pen.count > 0 && hypot(x - pen.at[pen.count - 1].x, y - pen.at[pen.count - 1].y) < 0.8 { return; }
    if pen.count < MOST {
        pen.at[pen.count] = V { x, y };
        pen.count += 1;
    }
}

// Boil the line down. Walk along it in strides of `stride`, name the direction of every stride,
// and drop repeats and strides that are only the hand turning a corner.
fn read(stride: f64) -> Reading {
    var r = Reading {};
    if pen.count < 2 { return r; }
    var from = pen.at[0];
    var last_dir = -1;
    var run = 0;
    for i in 1..pen.count {
        let p = pen.at[i];
        let dx = p.x - from.x;
        let dy = p.y - from.y;
        if hypot(dx, dy) < stride { continue; }
        // Eight slices of the circle, 45 degrees each.
        let d = (floor(atan2(dy, dx) / (PI / 4) + 0.5) as i64 + 8) % 8;
        from = p;
        if d == last_dir { run += 1; } else { last_dir = d; run = 1; }
        // Two strides the same way make it count.
        if run == 2 && (r.count == 0 || r.dirs[r.count - 1] != d) && r.count < 8 {
            r.dirs[r.count] = d;
            r.count += 1;
        }
    }
    for s in SPELLS {
        if r.count != BOOK_LONG[s] { continue; }
        var same = true;
        for k in BOOK_LONG[s] { if r.dirs[k] != BOOK[s][k] { same = false; } }
        if same { r.spell = s; }
    }
    return r;
}

// The replay's hand: the corners of each rune, and a wobble.
let CORNERS = [
    [V { 58, 26 }, V { 98, 26 }, V { 62, 62 }, V { 102, 62 }],
    [V { 60, 24 }, V { 60, 62 }, V { 98, 62 }, V { 98, 24 }],
    [V { 52, 60 }, V { 80, 32 }, V { 108, 60 }, V { 108, 60 }],
];
fn hand(rune: i64, u: f64, shake: f64) -> V {
    let legs = BOOK_LONG[rune];
    let f = clamp(u, 0, 0.9999) * legs;
    let k = floor(f) as i64;
    let a = CORNERS[rune][k];
    let b = CORNERS[rune][k + 1];
    let s = ease_in_out(f - k);
    return V { mix_value(a.x, b.x, s) + shake * (sin(u * 31 + rune * 2) + 0.6 * sin(u * 67 + 1)), mix_value(a.y, b.y, s) + shake * (sin(u * 37 + 2 + rune) + 0.6 * sin(u * 59)) };
}

let CRYPT = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_state;    // time, spell, seconds since it was cast, glow at the fingertip
        vec4 u_tip;      // fingertip on the stage x, y, 1 while drawing
        vec4 u_burn;     // how much of each candle bowl burns, how frozen the pool is
    };
    """, sculpt::TOOLS, """
    // 1 floor, 2 wall, 3 pillar, 4 bowl, 5 water, 6 ice, 7 statue, 8 chain, 9 rubble.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 0.02 * vnoise(p.xz * 3.0), 1.0);
        // A vaulted hall that runs away from us.
        float side = abs(p.x);
        vec2 arch = vec2(side, max(p.y - 2.3, 0.0));
        near(hit, 3.1 - length(arch), 2.0);
        float z = mod(p.z, 3.0) - 1.5;
        near(hit, max(abs(length(arch) - 3.0) - 0.22, abs(z) - 0.24) * 0.9, 3.0);
        vec3 c = vec3(side - 2.62, p.y, z);
        float a = atan(c.z, c.x);
        near(hit, max(length(c.xz) - 0.30 - 0.02 * cos(a * 8.0), p.y - 2.3), 3.0);
        near(hit, min(box(c - vec3(0.0, 0.14, 0.0), vec3(0.42, 0.16, 0.42), 0.04), box(c - vec3(0.0, 2.3, 0.0), vec3(0.42, 0.13, 0.42), 0.04)), 3.0);
        near(hit, 10.6 - p.z, 2.0);
        // Two fire bowls on stands.
        c = vec3(side - 1.55, p.y, p.z - 5.6);
        near(hit, max(egg(c - vec3(0.0, 1.05, 0.0), vec3(0.42, 0.30, 0.42)), max(c.y - 1.10, -(egg(c - vec3(0.0, 1.12, 0.0), vec3(0.36, 0.22, 0.36))))) * 0.8, 4.0);
        near(hit, limb(c, vec3(0.0, 0.0, 0.0), vec3(0.0, 0.8, 0.0), 0.16, 0.06), 4.0);
        // A pool across the middle of the floor.
        c = p - vec3(0.0, 0.0, 5.6);
        near(hit, max(abs(length(c.xz * vec2(1.0, 0.72)) - 1.0) - 0.10, abs(p.y - 0.10) - 0.12) - 0.02, 3.0);
        near(hit, max(length(c.xz * vec2(1.0, 0.72)) - 0.95, abs(p.y - 0.07) - 0.05), 5.0);
        if (u_burn.w > 0.01) {
            // Frost grows out of it in spikes.
            for (int i = 0; i < 7; i++) {
                float f = float(i), h = hash11(f + 3.0), b = f * 0.8976;
                vec3 root = vec3(0.62 * cos(b), 0.05, 5.6 + 0.75 * sin(b)), top = root + vec3(0.30 * cos(b), 0.6 + 1.0 * h, 0.25 * sin(b)) * u_burn.w;
                near(hit, limb(p, root, top, 0.17, 0.005) * 0.85, 6.0);
            }
            near(hit, limb(p, vec3(0.0, 0.05, 5.6), vec3(0.05, 0.05 + 1.9 * u_burn.w, 5.6), 0.24, 0.005) * 0.85, 6.0);
        }
        // A hooded stone figure at the far end.
        c = p - vec3(0.0, 0.0, 9.3);
        if (length(c - vec3(0.0, 1.4, 0.0)) < 2.6) {
            float d = blend(limb(c, vec3(0.0, 0.5, 0.0), vec3(0.0, 2.0, 0.0), 0.62, 0.36) - 0.03 * sin(atan(c.z, c.x) * 14.0), limb(vec3(abs(c.x), c.yz), vec3(0.0, 2.05, 0.0), vec3(0.42, 1.95, 0.0), 0.22, 0.2), 0.2);
            d = blend(d, max(egg(c - vec3(0.0, 2.52, 0.0), vec3(0.27, 0.36, 0.30)), -egg(c - vec3(0.0, 2.46, -0.26), vec3(0.17, 0.25, 0.22))), 0.10);
            vec3 q = vec3(abs(c.x), c.yz);
            d = blend(d, min(limb(q, vec3(0.45, 1.9, -0.05), vec3(0.42, 1.35, -0.40), 0.14, 0.11), limb(q, vec3(0.42, 1.35, -0.40), vec3(0.04, 1.45, -0.55), 0.11, 0.07)), 0.06);
            near(hit, d * 0.85, 7.0);
            near(hit, box(c - vec3(0.0, 0.25, 0.0), vec3(0.85, 0.27, 0.75), 0.04), 3.0);
        }
        // Rubble and skulls near the walls.
        c = vec3(side - 2.05, p.y - 0.05, mod(p.z + 0.4, 1.3) - 0.65);
        near(hit, egg(c + vec3(0.0, 0.02, 0.0), vec3(0.17, 0.12, 0.14)) + 0.03 * vnoise(p.xz * 9.0), 9.0);
        return hit;
    }
    """, sculpt::RAYS, """
    float flame(vec2 q, float t, float seed) {
        q.x += 0.10 * q.y * sin(t * 7.0 + q.y * 5.0 + seed) + 0.09 * (vnoise(vec2(q.x * 4.0 + seed, q.y * 3.0 - t * 4.5)) - 0.5) * (0.3 + q.y);
        float wide = 0.30 * (1.0 - q.y / 1.05) * smoothstep(-0.12, 0.16, q.y);
        return smoothstep(0.0, 0.16, wide - abs(q.x));
    }
    void main() {
        vec3 o = vec3(0.0, 1.55, -0.4), d = looking(uv, 0.03, 1.02);
        float t = u_state.x, since = u_state.z;
        int spell = int(u_state.y + 0.5);
        vec2 hit = march(o, d, 0.6, 16.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.003), paint = vec3(0.4), glow = vec3(0.0);
        float k = hit.y, gloss = 0.15, rough = 0.45;
        // Blocks of old stone, wet in the joints.
        vec2 at = k < 1.5 ? p.xz * 1.1 : abs(n.x) > 0.6 ? vec2(p.z, p.y) * vec2(1.0, 1.9) : vec2(p.x, p.y) * vec2(1.0, 1.9);
        at.x += 0.5 * mod(floor(at.y), 2.0);
        vec2 f = abs(fract(at) - 0.5);
        float seam = smoothstep(0.44, 0.49, max(f.x, f.y)), h = hash21(floor(at) + 50.0);
        if (k < 3.5) {
            paint = mix(vec3(0.13, 0.14, 0.16), vec3(0.25, 0.24, 0.25), h) * (0.65 + 0.7 * fbm(at * 3.0 + 40.0)) * (k < 2.5 ? 1.0 - 0.65 * seam : 1.0);
            paint = mix(paint, vec3(0.04, 0.10, 0.06), smoothstep(0.55, 0.75, fbm(at * 0.9 + 70.0)) * 0.6);
            if (k < 1.5) gloss = 0.7;
            n = normalize(n + 0.20 * (vec3(vnoise(at * 9.0 + 30.0), vnoise(at * 9.0 + 60.0), vnoise(at * 9.0 + 90.0)) - 0.5));
        }
        else if (k < 4.5) { paint = vec3(0.10, 0.075, 0.055); gloss = 0.8; }
        else if (k < 5.5) {
            paint = vec3(0.01, 0.04, 0.05); gloss = 1.5; rough = 0.2;
            n = normalize(n + 0.10 * vec3(vnoise(p.xz * 6.0 + t + 30.0) - 0.5, 0.0, vnoise(p.xz * 6.0 - t + 60.0) - 0.5) * (1.0 - u_burn.w));
            paint = mix(paint, vec3(0.35, 0.62, 0.80), u_burn.w);
        }
        else if (k < 6.5) { paint = vec3(0.22, 0.52, 0.75); glow = vec3(0.05, 0.28, 0.50) * (0.5 + pow(1.0 - max(dot(n, -d), 0.0), 2.0)); gloss = 2.0; rough = 0.15; }
        else if (k < 7.5) paint = vec3(0.24, 0.24, 0.27);
        else paint = mix(vec3(0.20, 0.19, 0.18), vec3(0.46, 0.42, 0.34), h);
        float ao = corners(p, n, 0.12);
        vec3 lit = vec3(0.045, 0.060, 0.095) * ao;
        // Moonlight falls through a hole in the vault onto the statue.
        vec3 moon = normalize(vec3(0.28, 0.90, -0.35));
        lit += vec3(0.35, 0.50, 0.85) * max(dot(n, moon), 0.0) * smoothstep(1.3, 0.5, length(p.xz - vec2(0.0, 9.2) + moon.xz * (3.0 - p.y) * 0.4)) * 0.9;
        for (int i = 0; i < 2; i++) {
            vec3 way = vec3(i == 0 ? -1.55 : 1.55, 1.55, 5.6) - p;
            float far = length(way), wave = 0.88 + 0.12 * sin(t * 11.0 + float(i) * 2.0) * sin(t * 7.3);
            way /= far;
            float open = u_burn.x > 0.05 && k < 3.5 ? shadow(p + n * 0.03, way, far - 0.6, 5.0) : 1.0;
            vec3 warm = vec3(1.0, 0.46, 0.13) * (0.10 + 5.2 * u_burn.x) * wave * open / (0.8 + far * far);
            lit += warm * (0.25 + 0.75 * max(dot(n, way), 0.0)) * ao;
            glow += warm * gloss * shine(n, -d, way, rough) * 0.8;
        }
        // The rune lights the hall from the fingertip, and so does the spell in flight.
        vec3 tint = spell == 0 ? vec3(1.0, 0.36, 0.06) : spell == 1 ? vec3(0.15, 0.60, 1.0) : vec3(1.0, 0.86, 0.50);
        vec3 aim = normalize(vec3((u_tip.x - 80.0) * 0.01, (50.0 - u_tip.y) * 0.01, 1.02));
        vec3 lamp = o + aim * 1.6, way = lamp - p;
        lit += vec3(0.55, 0.40, 1.0) * u_state.w * 1.1 * ao / (0.4 + dot(way, way));
        float flight = clamp(since / 0.55, 0.0, 1.0);
        vec3 bolt = mix(vec3(0.0, 1.5, 1.2), spell == 2 ? vec3(0.0, 2.6, 5.4) : vec3(0.0, 0.9, 5.6), flight);
        float power = spell < 0 ? 0.0 : spell == 2 ? smoothstep(0.0, 0.8, since) * smoothstep(3.4, 2.2, since) : exp(-max(since - 0.55, 0.0) * 2.4) * step(since, 3.0);
        way = bolt - p;
        lit += tint * (spell == 2 ? 7.0 : 5.0) * power * (0.3 + 0.7 * max(dot(n, normalize(way)), 0.0)) * ao / (0.6 + dot(way, way) * (spell == 2 ? 0.45 : 1.0));
        vec3 col = paint * lit + glow;
        // Air thick with dust.
        col += vec3(0.05, 0.08, 0.15) * smoothstep(3.0, 14.0, hit.x) * 0.7;
        // Flames in the bowls: flat shapes that always face us.
        float plane = (5.6 - o.z) / d.z;
        if (plane < hit.x + 0.6) {
            vec3 q = o + d * plane;
            float fire = flame(vec2(abs(q.x) - 1.55, q.y - 1.06) / (0.25 + 0.95 * u_burn.x), t, sign(q.x) * 3.0) * smoothstep(0.02, 0.1, u_burn.x);
            col += mix(vec3(1.4, 0.25, 0.02), vec3(3.0, 1.7, 0.5), fire * smoothstep(1.0, 0.0, q.y - 1.1)) * fire;
            vec2 halo = vec2(abs(q.x) - 1.55, q.y - 1.35);
            col += vec3(1.0, 0.40, 0.10) * 0.10 * u_burn.x / (0.15 + dot(halo, halo));
        }
        if (power > 0.01 && (spell == 2 || since < 0.62)) {
            float r = length(cross(bolt - o, d)), boil = 0.75 + 0.5 * vnoise(vec2(atan(d.y - 0.02, d.x) * 4.0, r * 9.0 - t * 9.0) + 40.0);
            col += tint * power * (0.05 * boil / (0.012 + r * r) + 0.10 / (0.15 + r));
            col += vec3(1.0) * power * smoothstep(0.20, 0.05, r);
        }
        // Dust that glints.
        for (int i = 0; i < 26; i++) {
            float g = float(i);
            vec3 s = vec3(mix(-2.2, 2.2, hash11(g)) + 0.2 * sin(t * 0.3 + g), mix(0.3, 2.8, fract(hash11(g + 7.0) - t * 0.02)), mix(1.5, 7.0, hash11(g + 13.0)));
            float r = length(cross(s - o, d));
            col += (vec3(0.8, 0.5, 0.3) * u_burn.x + tint * power + 0.12) * 0.00035 / (0.0003 + r * r) * 0.16;
        }
        col = film(vivid(col * 1.35, 1.1));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.75 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_state: float4, u_tip: float4, u_burn: float4 }
var effect = gfx::Pipeline { 0 };

// An arrow for one of the eight directions.
fn arrow(x: f64, y: f64, dir: i64, r: f64, c: const u8[:]) {
    let a = dir * PI / 4;
    let ex = x + r * cos(a);
    let ey = y + r * sin(a);
    line_w(x - r * cos(a), y - r * sin(a), ex - 0.8 * cos(a), ey - 0.8 * sin(a), c, r * 0.36);
    tri(ex, ey, ex - r * 1.05 * cos(a - 0.6), ey - r * 1.05 * sin(a - 0.6), ex - r * 1.05 * cos(a + 0.6), ey - r * 1.05 * sin(a + 0.6), c);
}

export "drawn-runes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stride = number_control("stride", 5);
    let shake = number_control("shake", 0.8);
    let shown = toggle("shown");
    // Somebody draws: the pointer is the finger, until it has been still for a while.
    if press_x() >= 0 {
        pen = Pen { live: 0, down: true, .. };
        cast = Cast {};
        add(press_x(), press_y());
    }
    if pen.live >= 0 {
        pen.live += dt;
        if pen.down {
            if pointer_down() { add(px, py); pen.live = 0; }
            else {
                pen.down = false;
                let r = read(stride);
                cast = Cast { r.spell, 0 };
            }
        } else { cast.since += dt; }
        if pen.live > 7 { pen = Pen {}; cast = Cast {}; }
    }
    if pen.live < 0 {
        // The replay: draw for two seconds, let go, watch.
        let t = time % (LOOP * 0.9375);
        let turn = min(floor(t / 5), 2.0) as i64;
        let u = t - turn * 5;
        pen.count = 0;
        let drawn = clamp((u - 0.4) / 1.9, 0, 1);
        for i in 120 {
            if i / 119.0 > drawn || u < 0.4 { break; }
            let p = hand(turn, i / 119.0, shake);
            add(p.x, p.y);
        }
        pen.down = u >= 0.4 && u < 2.4;
        cast = if u >= 2.4 { Cast { read(stride).spell, u - 2.4 } } else { Cast {} };
    }
    let r = read(stride);
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(CRYPT); }
    let tip = if pen.count > 0 { pen.at[pen.count - 1] } else { V { 80, 50 } };
    let s = cast.since;
    let burn = if cast.spell == 0 { clamp((s - 0.5) * 3, 0, 1) } else { 0.14 };
    let ice = if cast.spell == 1 { let u = clamp((s - 0.5) * 2.4, 0, 1); u * (2 - u) } else { 0.0 };
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, cast.spell as f32, s as f32, if pen.down { 1.0 } else { 0.0 } },
        float4 { tip.x as f32, tip.y as f32, 0.0, 0.0 },
        float4 { burn as f32, 0.0, 0.0, ice as f32 },
    });

    // The line in the air. It fades once the spell is away, and crumbles if there is no such rune.
    let lost = !pen.down && cast.spell < 0 && pen.count > 1;
    let fade = if pen.down { 1.0 } else { clamp(1 - (s - 0.1) * 1.6, 0, 1) };
    if fade > 0 && pen.count > 1 {
        let c = if pen.down { "#a98bff" } else if cast.spell == 0 { "#ff8a3a" } else if cast.spell == 1 { "#5cc4ff" } else if cast.spell == 2 { "#ffe08a" } else { "#8a8398" };
        additive(true);
        for i in pen.count - 1 {
            let a = pen.at[i];
            let b = pen.at[i + 1];
            let sag = if lost { s * s * 26 * (0.6 + 0.8 * scenic_seed(i)) } else { 0.0 };
            opacity(0.22 * fade);
            line_w(a.x, a.y + sag, b.x, b.y + sag, c, 5.5);
            opacity(0.6 * fade);
            line_w(a.x, a.y + sag, b.x, b.y + sag, c, 2.2);
            opacity(fade);
            line_w(a.x, a.y + sag, b.x, b.y + sag, WHITE, 0.8);
        }
        opacity(1);
        if pen.down {
            radial_glow(tip.x, tip.y, 11, "rgba(190,150,255,0.9)", "rgba(120,80,255,0)");
            for i in 9 {
                let a = i * 2.4 + time * 3;
                let far = 2 + 6 * ((time * 1.7 + scenic_seed(i)) % 1);
                ell(tip.x + far * cos(a), tip.y + far * sin(a) + far * 0.4, 0.45, 0.45, "#e6d9ff");
            }
        }
        additive(false);
    }
    // Where each stride landed.
    if shown && pen.down && pen.count > 1 {
        var from = pen.at[0];
        for i in 1..pen.count {
            if hypot(pen.at[i].x - from.x, pen.at[i].y - from.y) < stride { continue; }
            from = pen.at[i];
            ell(from.x, from.y, 0.9, 0.9, "#1b1238");
            ell(from.x, from.y, 0.55, 0.55, "#ffd447");
        }
    }

    // What the game has understood so far.
    round_rect(5, 80, 66, 15, 3.5, "rgba(16,11,34,0.82)");
    if r.count == 0 { label("DRAW A RUNE", 38, 85.4, "#9c8fc4", 4.6, 1); }
    for i in min(r.count, 5) {
        round_rect(8.5 + i * 12, 82.5, 10, 10, 2.4, "rgba(169,139,255,0.25)");
        arrow(13.5 + i * 12, 87.5, r.dirs[i], 3.2, "#e6d9ff");
    }
    // The book.
    for k in SPELLS {
        let y = 8 + k * 14.0;
        let hot = r.spell == k && pen.count > 1;
        round_rect(118, y, 37, 12, 3, if hot { "rgba(255,212,71,0.95)" } else { "rgba(16,11,34,0.78)" });
        for i in BOOK_LONG[k] { arrow(123 + i * 5.4, y + 6, BOOK[k][i], 1.9, if hot { "#2a1a05" } else { "#c9b8ff" }); }
        label(NAMES[k], 152.5, y + 4, if hot { "#2a1a05" } else { WHITE }, 4, 2);
    }
    if lost && s < 1.6 {
        round_rect(50, 44, 60, 11, 4, "rgba(16,11,34,0.82)");
        label("NO SUCH RUNE", 80, 47, "#ff9aa6", 5, 1);
    }
}
