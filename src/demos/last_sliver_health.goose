namespace last_sliver_health_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

let ROUND = 3.0;     // seconds per fight
let ROUNDS = 30;
let LOOP = ROUND*ROUNDS;
let FIRST = 0.24;     // time of the first hit
let GAP = 0.24;
let SLIVER = 15.0;   // the last 15% of the bar
let BAR_X = 31.0;
let BAR_W = 122.0;

// A tiny random number generator: the same seed always gives the same fight.
var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hit_count(r: i64) -> i64 {
    seed = r * 7919 + 29;
    rnd();
    return 5 + (rnd() * 5) as i64;
}
// Damage of hit `i` in fight `r`, in percent of a full bar.
fn hit_damage(r: i64, i: i64) -> f64 {
    seed = r * 7919 + 29 + (i + 1) * 104729;
    rnd();
    rnd();
    return 5.0 + rnd() * 13.0;
}

// The trick. Above the sliver a hit costs what it says. Inside the sliver the bar
// still shows the same amount of drop per point, but the player really has `worth`
// times as many hit points there, so each hit drains the bar `worth` times slower.
fn take_hit(bar: f64, damage: f64, worth: f64) -> f64 {
    var b = bar;
    var d = damage;
    if b > SLIVER {
        if d <= b - SLIVER { return b - d; }
        d -= b - SLIVER;
        b = SLIVER;
    }
    return b - d / worth;
}

// What the shown bar reads in fight `r` after `shots` hits. Zero or less means dead.
fn bar_after(r: i64, shots: i64, worth: f64) -> f64 {
    var b = 100.0;
    for i in shots {
        b = take_hit(b, hit_damage(r, i), worth);
        if b <= 0 { return b; }
    }
    return b;
}

// 0 = clean win, 1 = close escape (alive with the shown bar in the sliver), 2 = dead.
fn outcome(r: i64, worth: f64) -> i64 {
    let b = bar_after(r, hit_count(r), worth);
    if b <= 0 { return 2; }
    if b <= SLIVER { return 1; }
    return 0;
}

// The real hit points left, counted in "ordinary" percent.
fn real_points(bar: f64, worth: f64) -> f64 {
    if bar > SLIVER { return bar + SLIVER * (worth - 1); }
    return max(bar, 0.0) * worth;
}

fn health_bar(y: f64, tag: const u8[:], bar: f64, worth: f64, real: bool, time: f64) {
    // Dark translucent label pill on the left
    round_rect(3.0, y - 0.8, 25.0, 9.6, 1.8, "rgba(9,12,24,0.84)");
    line_w(4.5, y - 0.5, 26.5, y - 0.5, if real { "rgba(255,212,71,0.5)" } else { "rgba(165,230,255,0.5)" }, 0.5);
    label(tag, 15.5, y + 2.0, if real { GOLD } else { "#d4f2ff" }, 3.8, 1);

    let total = if real { 100.0 + SLIVER * (worth - 1.0) } else { 100.0 };
    let sliver_w = (if real { SLIVER * worth } else { SLIVER }) / total * BAR_W;
    let amount = (if real { real_points(bar, worth) } else { max(bar, 0.0) }) / total * BAR_W;

    // Sleek angled housing
    quad(BAR_X - 2.0, y - 1.0, BAR_X + BAR_W + 2.5, y - 1.0,
         BAR_X + BAR_W + 0.5, y + 9.0, BAR_X - 4.0, y + 9.0, "rgba(8,10,20,0.88)");
    line_w(BAR_X - 2.0, y - 0.9, BAR_X + BAR_W + 2.5, y - 0.9, "rgba(180,226,255,0.4)", 0.55);
    line_w(BAR_X - 4.0, y + 8.9, BAR_X + BAR_W + 0.5, y + 8.9, "rgba(180,226,255,0.22)", 0.5);

    // Highlighted stretched sliver bay on the REAL bar
    if real && worth > 1.0 {
        grad_rect(BAR_X, y + 0.3, sliver_w, 7.4, "rgba(255,212,71,0.26)", "rgba(255,168,54,0.12)");
    }

    // The shown and actual bars use the same segment count.
    let low = bar <= SLIVER;
    let pulse = if low { 0.8 + 0.2 * sin(time * 12.0) } else { 1.0 };
    let segs = 14;
    let pitch = BAR_W / (segs as f64);
    let sw = pitch - 1.3;
    for s in segs {
        let sx = BAR_X + s * pitch;
        let seg_fill = clamp((amount - s * pitch) / sw, 0.0, 1.0);
        // Empty diamond cell
        quad(sx + 1.4, y + 0.6, sx + sw + 1.4, y + 0.6,
             sx + sw, y + 7.4, sx, y + 7.4, "rgba(44,54,84,0.62)");
        if seg_fill > 0.01 {
            let fw = sw * seg_fill;
            let fill_col = if low {
                if real { "#ff6b52" } else { "#ff4d5e" }
            } else {
                if real { "#88e6ff" } else { "#f0f8ff" }
            };
            let hi_col = if low { "#ffb8b8" } else { "#ffffff" };
            opacity(pulse);
            quad(sx + 1.4, y + 0.6, sx + fw + 1.4, y + 0.6,
                 sx + fw, y + 7.4, sx, y + 7.4, fill_col);
            // Crisp top specular gleam on each diamond
            quad(sx + 1.4, y + 0.6, sx + fw + 1.4, y + 0.6,
                 sx + fw + 0.9, y + 2.7, sx + 0.9, y + 2.7, hi_col);
            opacity(1.0);
        }
    }

    // Golden diamond marker showing where the last 15% sliver begins
    let mx = BAR_X + sliver_w;
    line_w(mx, y - 2.2, mx, y + 10.2, GOLD, 1.0);
    quad(mx, y - 3.3, mx + 1.8, y - 1.5, mx, y + 0.3, mx - 1.8, y - 1.5, GOLD);
}

let DUEL = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_hero;    // time, how far into a lunge, how far knocked back, how far fallen
        vec4 u_foe;     // how far into a lunge, time since the last hit, 0, 0
    };
    const vec3 SUN = vec3(0.03, 0.17, 0.95);
    """, sculpt::TOOLS, sculpt::POSED, """
    // kind +0 coat, +1 skin, +2 leather, +3 trousers, +4 hat, +5 steel, +6 gold, +7 cape.
    void fencer(inout vec2 hit, vec3 p, float lunge, float hurt, float fall, float kind) {
        float t = u_hero.x + kind;
        // Falls backwards, turning about the heels.
        p.x += 0.30 * fall;
        p.xy = turn(-1.50 * fall) * (p.xy - vec2(0.0, 0.10 * fall));
        float d = length(p - vec3(0.1, 0.95, 0.0)) - 1.7;
        if (d > 0.3) { near(hit, d, kind); return; }
        float sway = 0.018 * sin(t * 5.0);
        vec3 hip = vec3(0.02 + 0.26 * lunge - 0.14 * hurt, 0.84 - 0.16 * lunge + sway, 0.0);
        vec3 chest = hip + vec3(0.05 + 0.13 * lunge - 0.24 * hurt, 0.45 - 0.03 * lunge, 0.0);
        vec3 head = chest + vec3(0.05 - 0.09 * hurt, 0.29, 0.0);
        vec3 grip = chest + vec3(0.34 + 0.20 * lunge - 0.10 * hurt, -0.08 + 0.09 * lunge + 0.16 * hurt + sway, -0.12);
        posed(hit, p, hip, chest, head, grip, chest + vec3(-0.34 - 0.12 * lunge, 0.12 + 0.10 * hurt - 0.12 * lunge, 0.34),
              vec3(0.30 + 0.38 * lunge, 0.08, -0.10), vec3(-0.34 - 0.10 * lunge, 0.08, 0.14), kind);
        // Rapier: the blade, a cup and a cross guard.
        vec3 way = normalize(vec3(1.0, 0.42 - 0.38 * lunge + 0.7 * hurt, 0.04));
        near(hit, limb(p, grip, grip + way * 0.98, 0.013, 0.004), kind + 5.0);
        near(hit, min(max(length(p - grip - way * 0.055) - 0.075, -dot(p - grip, way) + 0.045), limb(p, grip - way * 0.12, grip, 0.022, 0.016)), kind + 6.0);
        // A wide hat with a feather.
        vec3 h = p - head - vec3(-0.01, 0.085, 0.0);
        h.xy = turn(0.16) * h.xy;
        near(hit, max(abs(h.y - 0.35 * h.z * h.z) - 0.012, length(h.xz) - 0.25) * 0.8, kind + 4.0);
        near(hit, can(h - vec3(-0.01, 0.055, 0.0), 0.125 - 0.2 * h.y, 0.07, 0.03) * 0.8, kind + 4.0);
        near(hit, hoop(h - vec3(-0.01, 0.018, 0.0), 0.122, 0.014), kind + 6.0);
        vec3 k = h - vec3(-0.10, 0.06, -0.10);
        near(hit, limb(k, vec3(0.0), vec3(-0.17, 0.12, 0.0), 0.018, 0.035), kind + 7.0);
        near(hit, limb(k, vec3(-0.17, 0.12, 0.0), vec3(-0.33, 0.06, 0.02), 0.035, 0.012), kind + 7.0);
        near(hit, egg(p - head - vec3(-0.06, -0.06, 0.0), vec3(0.10, 0.14, 0.115)), kind + 2.0);
        // Belt, collar and the skirt of the coat.
        near(hit, hoop((p - hip - vec3(0.01, 0.10, 0.0)) * vec3(1.0, 1.0, 0.84), 0.142, 0.030), kind + 6.0);
        near(hit, hoop(p - chest - vec3(0.02, 0.125, 0.0), 0.080, 0.030), kind + 7.0);
        near(hit, max(limb(p * vec3(1.0, 1.0, 0.84), hip * vec3(1.0, 1.0, 0.84) + vec3(-0.01, 0.06, 0.0), hip + vec3(-0.07, -0.30, 0.0), 0.15, 0.235), hip.y - 0.28 - p.y), kind);
        // A short cape that streams behind.
        vec3 c = p - chest - vec3(-0.13, 0.12, 0.0);
        float along = clamp(length(c.xy) / 0.95, 0.0, 1.0);
        float a = -2.25 - 0.25 * lunge + 0.12 * sin(t * 4.0 - along * 5.0);
        vec2 r = turn(a) * c.xy;
        r.y += 0.06 * sin(along * 7.0 - t * 6.0) * along;
        near(hit, box(vec3(r.x - 0.44, r.y + 0.03 * sin(c.z * 22.0) * along, c.z), vec3(0.44, 0.012, 0.17 + 0.16 * along), 0.012) * 0.62, kind + 7.0);
    }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        fencer(hit, p - vec3(-0.95, 0.0, 0.0), u_hero.y, u_hero.z, u_hero.w, 20.0);
        vec3 q = p - vec3(1.02, 0.0, 0.0);
        fencer(hit, vec3(-q.x, q.y, q.z), u_foe.x, 0.0, 0.0, 30.0);
        near(hit, p.y, 1.0);
        // The balustrade of the terrace.
        vec3 b = p - vec3(0.0, 0.0, 1.7);
        near(hit, min(box(b - vec3(0.0, 0.74, 0.0), vec3(12.0, 0.055, 0.13), 0.02), box(b - vec3(0.0, 0.05, 0.0), vec3(12.0, 0.06, 0.12), 0.02)), 2.0);
        vec3 m = b;
        m.x = mod(m.x + 0.14, 0.28) - 0.14;
        near(hit, limb(m, vec3(0.0, 0.10, 0.0), vec3(0.0, 0.70, 0.0), 0.060 + 0.028 * sin(p.y * 11.0), 0.045) * 0.8, 2.0);
        m.x = mod(b.x + 1.1, 2.2) - 1.1;
        near(hit, box(m - vec3(0.0, 0.42, 0.0), vec3(0.15, 0.42, 0.17), 0.03), 2.0);
        near(hit, blend(can(m - vec3(0.0, 0.92, 0.0), 0.14, 0.05, 0.03), length(m - vec3(0.0, 1.06, 0.0)) - 0.13, 0.05), 2.0);
        // Vines over the rail.
        float leaf = length((b - vec3(0.0, 0.78 - 0.16 * vnoise(vec2(b.x * 2.0, 3.0)), -0.10)).yz) - 0.16 * smoothstep(0.42, 0.75, vnoise(vec2(b.x * 0.9 + 4.0, 1.0)));
        if (leaf < 0.3) near(hit, (leaf + 0.10 * vnoise(p.xy * 22.0) - 0.03) * 0.6, 3.0);
        return hit;
    }
    """, sculpt::RAYS, """
    // Sunset over a harbour town, from far to near.
    vec3 view(vec2 s) {
        float t = u_hero.x, y = s.y;
        vec3 c = mix(vec3(1.7, 0.62, 0.20), vec3(0.62, 0.20, 0.30), smoothstep(0.0, 0.18, y));
        c = mix(c, vec3(0.12, 0.10, 0.30), smoothstep(0.10, 0.46, y));
        float r = length(s - vec2(0.03, 0.085));
        c += vec3(1.8, 0.75, 0.22) * exp(-r * 9.0);
        vec2 q = vec2(s.x * 3.0 + t * 0.008, y * 11.0);
        float low = fbm(q + 0.4 * fbm(q * 2.0)), there = fbm(q + vec2(-0.05, -0.25) + 0.4 * fbm(q * 2.0 + vec2(-0.1, -0.5)));
        c = mix(c, mix(vec3(0.26, 0.11, 0.26), vec3(2.1, 0.78, 0.32), clamp(0.45 + (low - there) * 4.0, 0.0, 1.0)), smoothstep(0.46, 0.66, low) * 0.85 * smoothstep(0.02, 0.10, y));
        if (r < 0.050) c = vec3(5.0, 3.2, 1.3);
        float hill = 0.035 + 0.055 * fbm(vec2(s.x * 3.0 + 1.0, 2.0)) + 0.05 * smoothstep(0.1, 0.7, s.x);
        if (y < hill) c = mix(vec3(0.60, 0.22, 0.24), vec3(0.95, 0.38, 0.24), smoothstep(hill - 0.08, hill, y) * 0.5);
        // The sea, with the road of light under the sun.
        if (y < 0.004) {
            c = mix(vec3(0.70, 0.27, 0.22), vec3(0.16, 0.10, 0.22), smoothstep(0.0, -0.12, y));
            float glitter = vnoise(vec2(s.x * 40.0, y * 420.0 + t)) * vnoise(vec2(s.x * 90.0 + t, y * 700.0));
            c += vec3(3.0, 1.4, 0.45) * smoothstep(0.28, 0.6, glitter) * exp(-pow((s.x - 0.03) * 6.0, 2.0));
        }
        // Rows of houses with lit windows, and bell towers.
        for (int i = 0; i < 2; i++) {
            float k = float(i), size = 0.052 + 0.03 * k, id = floor(s.x / size + k * 0.4), u = fract(s.x / size + k * 0.4) - 0.5;
            float h = hash11(id + 17.0 * k + 5.0), side = smoothstep(0.04, 0.42, abs(s.x + 0.05));
            float base = -0.10 - 0.05 * k + (0.11 + 0.03 * k) * side, top = base + size * (0.5 + 0.7 * h);
            if (h > 0.80 && side > 0.5) { top += size * 1.9; u *= 1.9; if (abs(u) > 0.5) continue; }
            float roof = top + size * 0.42 * (0.55 - abs(u));
            if (y < roof) {
                vec3 wall = mix(vec3(0.24, 0.10, 0.17), vec3(0.42, 0.18, 0.18), h) * (u < -0.32 ? 1.9 : 1.0);
                if (y > top) wall = vec3(0.50, 0.14, 0.11) * (u < 0.0 ? 1.5 : 0.7);
                vec2 g = vec2(u * 5.0, (y - base) / size * 5.0), f = abs(fract(g) - 0.5);
                if (y < top - size * 0.1 && f.x < 0.2 && f.y < 0.28 && hash21(floor(g) + id) > 0.55) wall = vec3(2.6, 1.25, 0.36);
                c = mix(wall, vec3(0.75, 0.28, 0.22), 0.30 - 0.22 * k);
            }
        }
        return c * vec3(0.52, 0.46, 0.52);
    }
    void main() {
        vec3 o = vec3(0.0, 0.96, -6.0), d = looking(uv, 0.0, 1.40);
        vec2 hit = march(o, d, 4.0, 11.0, 100);
        vec3 p = o + d * hit.x, sun = normalize(SUN), col;
        if (hit.y == 0.0) col = view(d.xy / d.z * 1.4);
        else {
            vec3 n = facing(p, 0.005), paint = vec3(0.4);
            float kind = hit.y, rough = 0.6, metal = 0.0;
            if (kind < 1.5) {
                vec2 g = p.xz * vec2(1.5, 1.5), f = abs(fract(g) - 0.5);
                float dark = mod(floor(g.x) + floor(g.y), 2.0);
                paint = mix(vec3(0.55, 0.36, 0.28), vec3(0.24, 0.13, 0.16), dark) * (0.8 + 0.4 * vnoise(p.xz * 5.0)) * (1.0 - 0.5 * smoothstep(0.47, 0.49, max(f.x, f.y)));
                rough = 0.25;
            }
            else if (kind < 2.5) paint = vec3(0.60, 0.46, 0.42) * (0.75 + 0.4 * fbm(p.xy * 7.0));
            else if (kind < 3.5) paint = mix(vec3(0.10, 0.18, 0.06), vec3(0.62, 0.12, 0.28), step(0.80, vnoise(p.xy * 26.0)));
            else {
                bool hero = kind < 29.5;
                float part = kind - (hero ? 20.0 : 30.0);
                if (part < 0.5) paint = hero ? vec3(0.05, 0.30, 0.46) : vec3(0.52, 0.05, 0.10);
                else if (part < 1.5) paint = vec3(0.74, 0.46, 0.32);
                else if (part < 2.5) paint = vec3(0.14, 0.075, 0.05);
                else if (part < 3.5) paint = hero ? vec3(0.42, 0.36, 0.30) : vec3(0.12, 0.10, 0.13);
                else if (part < 4.5) paint = hero ? vec3(0.06, 0.12, 0.20) : vec3(0.10, 0.05, 0.07);
                else if (part < 5.5) { paint = vec3(0.85, 0.90, 1.0); metal = 1.0; rough = 0.2; }
                else if (part < 6.5) { paint = vec3(0.95, 0.64, 0.22); rough = 0.25; metal = 0.5; }
                else paint = hero ? vec3(0.80, 0.86, 0.90) : vec3(0.86, 0.16, 0.10);
            }
            float ao = corners(p, n, 0.07), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.012, sun, 5.0, 12.0) : 0.0);
            // The sun is behind them. A big warm bounce from the front keeps faces readable.
            vec3 key = normalize(vec3(-0.45, 0.65, -0.70));
            vec3 lit = vec3(1.0, 0.70, 0.62) * max(dot(n, key), 0.0) * 0.85 + mix(vec3(0.40, 0.16, 0.14), vec3(0.24, 0.20, 0.44), n.y * 0.5 + 0.5) * 0.55 * ao;
            lit += vec3(2.8, 1.05, 0.34) * max(dot(n, sun), 0.0) * open;
            float since = u_foe.y, flash = exp(-since * 14.0) * step(0.0, since);
            vec3 to = vec3(-0.35, 1.15, -0.35) - p;
            lit += vec3(3.0, 1.9, 0.9) * flash * (0.4 + max(dot(n, normalize(to)), 0.0)) / (0.3 + dot(to, to) * 1.5);
            col = paint * lit + vec3(1.0, 0.80, 0.62) * shine(n, -d, key, rough) * 0.35 + metal * vec3(0.55, 0.42, 0.45);
            col += vec3(2.4, 0.95, 0.34) * pow(1.0 - max(dot(n, -d), 0.0), 4.0) * step(9.5, kind) * 0.42 * (0.4 + 0.6 * open);
            if (kind < 1.5) {
                // Polished tiles mirror the sky.
                vec3 back = reflect(d, normalize(n + vec3(0.0, 0.0, 0.0)));
                col += view(back.xy / max(back.z, 0.1) * 1.4) * 0.16 * (0.4 + 0.6 * open);
            }
        }
        // Sparks where the blade lands.
        float since = u_foe.y;
        if (since >= 0.0 && since < 0.34) {
            vec2 s = (uv - vec2(0.462, 0.455)) * vec2(1.6, 1.0);
            float r = length(s), a = atan(s.y, s.x), k = since / 0.34;
            float ray = pow(0.5 + 0.5 * sin(a * 9.0 + floor(u_hero.x * 4.0) * 2.0), 12.0) + 0.6 * pow(0.5 + 0.5 * sin(a * 14.0 + 1.0), 20.0);
            col += vec3(4.0, 2.1, 0.7) * (ray * smoothstep(0.03 + 0.20 * k, 0.0, abs(r - 0.10 * k) + 0.02) * (1.0 - k) + exp(-r * 45.0) * 3.0 * (1.0 - k));
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col * 0.95, 1.1)) * (1.0 - 0.6 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_hero: float4, u_foe: float4 }
var effect = gfx::Pipeline { 0 };

export "last-sliver-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let worth = if toggle("sliver") { max(1.0, number_control("worth", 2)) } else { 1.0 };
    let t = time % LOOP;
    let r = min((t / ROUND) as i64, ROUNDS - 1);
    let local = t - r * ROUND;

    // Replay the current fight up to now.
    let total_hits = hit_count(r);
    var shots = 0;
    for i in total_hits {
        if local >= FIRST + i * GAP { shots = i + 1; }
    }
    let bar = bar_after(r, shots, worth);
    let dead = bar <= 0;
    let last_hit = FIRST + (shots - 1) * GAP;
    let since = local - last_hit;

    // Count the fights that are over.
    var escapes = 0;
    var deaths = 0;
    for k in r {
        let o = outcome(k, worth);
        if o == 1 { escapes += 1; }
        if o == 2 { deaths += 1; }
    }

    // Wind up before each scheduled hit and recover after it.
    let next = FIRST+shots*GAP-local;
    var drive = 0.0;
    if shots < total_hits { drive = clamp(1-next/0.14,0,1); }
    if shots > 0 { drive = max(drive,clamp(1-since/0.16,0,1)); }
    let recoil = if shots > 0 { clamp(1-since/0.18,0,1) } else { 0.0 };
    let fall = if dead { ease_in_out(clamp(since/0.42,0,1)) } else { 0.0 };
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(DUEL); }
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, (0.38 * drive) as f32, recoil as f32, fall as f32 },
        float4 { ease_in_out(drive) as f32, (if shots > 0 { since } else { -1.0 }) as f32, 0.0, 0.0 },
    });

    health_bar(4.5, "SHOWN", bar, worth, false, time);
    health_bar(17.5, "REAL", bar, worth, true, time);

    // Subtle gold connector linking the shown 15% sliver to the real stretched sliver!
    let shown_mx = BAR_X + SLIVER / 100.0 * BAR_W;
    let real_total = 100.0 + SLIVER * (worth - 1.0);
    let real_mx = BAR_X + (SLIVER * worth) / real_total * BAR_W;
    if worth > 1.0 {
        line_w(shown_mx, 14.5, real_mx, 15.8, "rgba(255,212,71,0.55)", 0.7, 1.0, 1.0);
    }

    // Survived on a sliver: glowing golden synchronization halo + badge!
    if local > FIRST + total_hits * GAP && !dead && bar <= SLIVER {
        let pulse = sin(time * 9.0);
        additive(true);
        radial_glow(59.0, 56.0, 17.0 + pulse * 2.0, "rgba(255,212,71,0.32)", "rgba(255,212,71,0.0)");
        additive(false);
        ring_w(59.0, 56.0, 13.5 + pulse, GOLD, 1.1);
        round_rect(65.0, 31.0, 30.0, 8.2, 2.0, "rgba(10,12,24,0.88)");
        line_w(66.5, 31.3, 93.5, 31.3, GOLD, 0.7);
        label("PHEW!", 80.0, 33.0, GOLD, 4.5, 1);
    }
    if local > FIRST + total_hits * GAP && dead {
        round_rect(66.0, 31.0, 28.0, 8.2, 2.0, "rgba(18,8,14,0.88)");
        line_w(67.5, 31.3, 92.5, 31.3, RED, 0.7);
        label("DEAD", 80.0, 33.0, RED, 4.5, 1);
    }

    // ---- Bottom 30-fight history & counters panel ----
    grad_rect(0, 73, 160, 27, "#0b0d1c", "#101428");
    line_w(0, 73.2, 160, 73.2, "rgba(170,218,255,0.32)", 0.75);

    // One crisp beveled pip per fight: green clean win, gold close escape, red dead.
    for k in ROUNDS {
        let x = 5.5 + k * 5.0;
        var colour = "#232842";
        if k < r {
            let o = outcome(k, worth);
            colour = if o == 2 { RED } else if o == 1 { GOLD } else { MOSS };
        }
        round_rect(x, 76.5, 4.0, 6.2, 0.9, colour);
        if k == r {
            box(x - 0.5, 76.0, 5.0, 7.2, "#d8f2ff");
        }
    }

    // Crisp dark-pill counter readouts
    round_rect(5.0, 86.2, 71.0, 10.4, 2.2, "rgba(18,22,42,0.88)");
    line_w(7.0, 86.5, 74.0, 86.5, "rgba(255,212,71,0.5)", 0.55);
    label("CLOSE ESCAPES", 9.0, 89.2, GOLD, 4.1);
    label_number(escapes, 0, 72.5, 88.6, WHITE, 5.0, 2);

    round_rect(84.0, 86.2, 71.0, 10.4, 2.2, "rgba(18,22,42,0.88)");
    line_w(86.0, 86.5, 153.0, 86.5, "rgba(255,93,108,0.5)", 0.55);
    label("DEATHS", 88.5, 89.2, RED, 4.1);
    label_number(deaths, 0, 151.5, 88.6, WHITE, 5.0, 2);
}
