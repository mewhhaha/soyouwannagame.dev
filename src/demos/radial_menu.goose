namespace radial_menu_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

let LOOP = 12.0;
let CX = 80.0;
let CY = 50.0;
let HOLE = 14.0;     // radius of the empty middle of the wheel
let RIM = 36.0;      // outer radius of the wheel
let NAMES = ["BLADE", "BOW", "BOMB", "SLING", "WAND", "SHIELD", "TORCH", "NET"];

struct World {
    open: bool = false, sel: i64 = 0, equipped: i64 = 0,
    wt: f64 = 0, scale: f64 = 1, sx: f64 = 0, sy: f64 = 0, repeat: f64 = 0,
}
var w = World {};

// A stick that sweeps round while the wheel is open, so every sector gets visited.
// While nobody plays, the replay is a pure function of the clock.
fn replay() -> Input {
    let t = sim_time();
    if t >= 1.0 && t < 4.4 {
        var a = 0.0;
        if t > 1.6 { a = min(t - 1.6, 1.8) / 1.8 * 4.2; }
        let m = if t < 1.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    if t >= 7.0 && t < 10.2 {
        var a = 5.4;
        if t > 7.6 { a = 5.4 - min(t - 7.6, 1.6) / 1.6 * 2.6; }
        let m = if t < 7.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    return Input {};
}

// The trick: the angle of the stick picks the sector. Zero degrees is straight up,
// and the sectors run clockwise. Inside the dead zone nothing is picked.
fn sector(x: f64, y: f64, n: i64) -> i64 {
    let a = atan2(x, -y);
    let k = floor(a / (6.2831853 / n) + 0.5) as i64;
    return ((k % n) + n) % n;
}

fn step(ctrl: Pad, wheel: bool, dead: f64, slow: bool) {
    w.sx = ctrl.x;
    w.sy = ctrl.y;
    let m = hypot(ctrl.x, ctrl.y);
    if ctrl.action && !w.open {
        w.open = true;
        w.sel = w.equipped;
        w.repeat = 0;
    }
    if w.open && !ctrl.action {
        w.open = false;
        w.equipped = w.sel;
    }
    if w.open {
        if wheel {
            if m > dead { w.sel = sector(ctrl.x, ctrl.y, 8); }
        } else {
            // A list moves one row at a time, and repeats while the stick is held.
            w.repeat = max(0.0, w.repeat - STEP);
            if abs(ctrl.y) > 0.5 && w.repeat <= 0 {
                w.sel = clamp(w.sel + (if ctrl.y > 0 { 1 } else { -1 }), 0, 7);
                w.repeat = 0.28;
            }
        }
    }
    // While the wheel is open the world slows down.
    let goal = if w.open && slow { 0.12 } else { 1.0 };
    w.scale = approach(w.scale, goal, 6.0 * STEP);
    w.wt += STEP * w.scale;
}

fn icon(i: i64, x: f64, y: f64) {
    draw_frame("sprites/armory.svg",i,0,8,1,x-6.7,y-6.7,13.4,13.4);
}

let RUINS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;       // the slowed clock, how much the wheel is open, how fast the world runs
        vec4 u_who[6];     // the hero, then five cultists: x, z, heading, stride
        vec4 u_fire[5];    // their fireballs: x, z, and the way each one flies
    };
    const vec3 EYE = vec3(0.0, 12.0, -7.0);
    const vec3 SUN = vec3(-0.70, 0.42, 0.40);
    const vec3 FLAME = vec3(3.4, 0.62, 0.03);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    vec3 brazier(int i) { return vec3(i % 2 == 0 ? -5.6 : 5.6, 0.0, i < 2 ? 3.0 : -2.9); }
    // 1 floor, 2 stone, 3 metal, 4 coals, 5 grass. 20 the hero, 30 a cultist.
    vec2 scene(vec3 p) {
        // Flagstones, a few of them sunken or tilted.
        vec2 g = p.xz / 1.1, id = floor(g), f = fract(g) - 0.5;
        float h = hash21(id), top = 0.05 * h + 0.06 * (f.x * (h - 0.5) + f.y * (hash21(id + 4.0) - 0.5));
        float r = length(p.xz);
        top = mix(top, 0.10, smoothstep(3.95, 3.9, r));
        float gap = smoothstep(0.44, 0.50, max(abs(f.x), abs(f.y))) * step(3.95, r);
        vec2 hit = vec2((p.y - top + 0.10 * gap) * 0.7, 1.0);
        near(hit, hoop(p - vec3(0.0, 0.10, 0.0), 3.95, 0.06), 2.0);
        // Two rows of broken columns.
        for (int i = 0; i < 8; i++) {
            vec3 c = vec3(i % 2 == 0 ? -7.1 : 7.1, 0.0, -3.9 + 2.6 * float(i / 2));
            vec3 q = p - c;
            float s = hash11(float(i) + 3.0), tall = 0.7 + 2.3 * s;
            float d = length(q - vec3(0.0, clamp(q.y, 0.0, 3.0), 0.0)) - 0.85;
            if (d > 0.4) { near(hit, d, 2.0); continue; }
            near(hit, box(q - vec3(0.0, 0.16, 0.0), vec3(0.62, 0.17, 0.62), 0.04), 2.0);
            float a = atan(q.z, q.x), flute = 0.028 * abs(sin(a * 8.0));
            float broken = tall + 0.35 * dot(q.xz, vec2(cos(s * 20.0), sin(s * 20.0))) + 0.10 * vnoise(q.xz * 6.0);
            float seam = 0.02 * smoothstep(0.44, 0.5, abs(fract(q.y * 1.25) - 0.5));
            near(hit, max(length(q.xz) - 0.44 + flute + seam, q.y - broken) * 0.8, 2.0);
            if (s > 0.62) near(hit, max(box(q - vec3(0.0, tall, 0.0), vec3(0.60, 0.13, 0.60), 0.03), -q.y), 2.0);
        }
        for (int i = 0; i < 4; i++) {
            vec3 q = p - brazier(i);
            float d = length(q - vec3(0.0, 0.5, 0.0)) - 0.85;
            if (d > 0.4) { near(hit, d, 3.0); continue; }
            near(hit, min(can(q - vec3(0.0, 0.35, 0.0), 0.07, 0.36, 0.02), can(q, 0.24, 0.07, 0.03)), 3.0);
            near(hit, max(abs(length(q - vec3(0.0, 1.0, 0.0)) - 0.36) - 0.03, q.y - 0.88), 3.0);
            near(hit, length(q - vec3(0.0, 0.62, 0.0)) - 0.27, 4.0);
        }
        for (int i = 0; i < 6; i++) {
            vec3 q = p - vec3(u_who[i].x, 0.08, u_who[i].y);
            float d = length(q - vec3(0.0, 1.0, 0.0)) - 1.35;
            if (d > 0.3) { near(hit, d, 20.0); continue; }
            q.xz = turn(u_who[i].z) * q.xz;
            float kind = i == 0 ? 20.0 : 30.0;
            spare = i == 0 ? 0 : 1;
            person(hit, q, u_who[i].w, 1.0, i > 0, kind);
            if (i > 0) {
                // One arm reaches out with fire in the hand. Horns on the hood.
                near(hit, min(limb(q, vec3(0.0, 1.38, -0.19), vec3(0.26, 1.30, -0.26), 0.085, 0.07), limb(q, vec3(0.26, 1.30, -0.26), vec3(0.52, 1.46, -0.20), 0.07, 0.05)), kind);
                near(hit, limb(vec3(q.x, q.y, abs(q.z)), vec3(0.02, 1.78, 0.09), vec3(0.10, 2.02, 0.19), 0.04, 0.008), kind + 7.0);
            } else {
                near(hit, limb(q, vec3(-0.14, 1.55, -0.16), vec3(-0.17, 0.86, 0.14), 0.035, 0.03), 26.0);
                float w = clamp((1.42 - q.y) / 0.9, 0.0, 1.0);
                near(hit, max(box(q - vec3(-0.17 - 0.30 * w, 1.02, 0.0), vec3(0.02, 0.42, 0.16 + 0.10 * w), 0.02), 0.0 - 1.0) * 0.7, 24.0);
            }
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        float t = u_time.x;
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 7.0, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.006), paint = vec3(0.3), glow = vec3(0.0), sun = normalize(SUN);
        float kind = hit.y, rough = 0.6;
        if (kind < 1.5) {
            vec2 g = p.xz / 1.1, f = abs(fract(g) - 0.5);
            float h = hash21(floor(g)), dirt = fbm(p.xz * 1.6), r = length(p.xz), a = atan(p.z, p.x);
            paint = mix(vec3(0.40, 0.29, 0.21), vec3(0.62, 0.47, 0.34), h) * (0.65 + 0.6 * dirt);
            paint = mix(paint, vec3(0.13, 0.17, 0.05), smoothstep(0.42, 0.49, max(f.x, f.y)) * smoothstep(0.35, 0.6, dirt) * step(4.0, r));
            if (r < 3.9) {
                // A sun in mosaic.
                vec2 m = floor(vec2(a * 5.0 * max(floor(r * 4.0), 1.0), r * 4.0));
                float ray = abs(fract(a / 6.2831853 * 12.0) - 0.5) * 2.0, edge = 1.7 + 1.5 * ray;
                paint = r < 1.1 ? vec3(0.78, 0.50, 0.14) : r < edge ? vec3(0.62, 0.22, 0.10) : vec3(0.12, 0.24, 0.30);
                if (r > 3.35) paint = fract(a / 6.2831853 * 36.0) > 0.5 ? vec3(0.70, 0.52, 0.26) : vec3(0.16, 0.20, 0.24);
                paint *= (0.65 + 0.55 * hash21(m)) * (0.75 + 0.5 * dirt);
                vec2 c = abs(fract(vec2(a * 5.0 * max(floor(r * 4.0), 1.0), r * 4.0)) - 0.5);
                paint *= 1.0 - 0.5 * smoothstep(0.42, 0.5, max(c.x, c.y));
                rough = 0.35;
            }
        }
        else if (kind < 2.5) { float m = fbm(p.xy * 3.0 + p.z * 2.0); paint = mix(vec3(0.44, 0.33, 0.25), vec3(0.70, 0.56, 0.42), m); paint = mix(paint, vec3(0.16, 0.20, 0.07), smoothstep(0.5, 0.62, vnoise(p.xz * 3.0 + p.y)) * smoothstep(0.2, 0.8, n.y) * 0.8); }
        else if (kind < 3.5) { paint = vec3(0.14, 0.11, 0.10); rough = 0.3; }
        else if (kind < 4.5) glow = FLAME * (0.5 + 0.8 * vnoise(p.xz * 14.0 + t));
        else {
            bool hero = kind < 29.5;
            float part = kind - (hero ? 20.0 : 30.0);
            if (part < 0.5) paint = hero ? vec3(0.06, 0.30, 0.58) : vec3(0.26, 0.05, 0.06);
            else if (part < 1.5) paint = hero ? vec3(0.76, 0.50, 0.36) : vec3(0.22, 0.12, 0.12);
            else if (part < 2.5) paint = vec3(0.17, 0.09, 0.05);
            else if (part < 3.5) paint = hero ? vec3(0.22, 0.20, 0.22) : vec3(0.10, 0.05, 0.06);
            else if (part < 4.5) paint = hero ? vec3(0.10, 0.52, 0.86) : vec3(0.48, 0.05, 0.05);
            else if (part < 5.5) paint = vec3(0.86, 0.72, 0.42);
            else paint = vec3(0.80, 0.70, 0.52);
            if (!hero && part > 0.5 && part < 1.5) glow = vec3(1.6, 0.35, 0.02) * 0.25;
        }
        float ao = corners(p, n, 0.09), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.02, sun, 6.0, 9.0) : 0.0);
        vec3 lit = vec3(1.30, 0.72, 0.42) * max(dot(n, sun), 0.0) * open + mix(vec3(0.20, 0.11, 0.12), vec3(0.17, 0.20, 0.40), n.y * 0.5 + 0.5) * ao;
        float flick = 0.9 + 0.1 * sin(t * 17.0);
        for (int i = 0; i < 4; i++) {
            vec3 to = brazier(i) + vec3(0.0, 1.1, 0.0) - p;
            lit += vec3(1.9, 0.62, 0.14) * flick * (0.25 + 0.75 * max(dot(n, normalize(to)), 0.0)) / (0.5 + dot(to, to));
        }
        for (int i = 0; i < 5; i++) {
            vec3 to = vec3(u_fire[i].x, 1.0, u_fire[i].y) - p;
            lit += vec3(2.1, 0.55, 0.08) * (0.3 + 0.7 * max(dot(n, normalize(to)), 0.0)) / (0.4 + dot(to, to) * 1.6);
        }
        vec3 col = paint * lit + glow + vec3(1.2, 0.8, 0.5) * shine(n, -d, sun, rough) * open * 0.3;
        col += vec3(1.2, 0.55, 0.22) * pow(1.0 - max(dot(n, -d), 0.0), 3.0) * step(19.0, kind) * 0.35;
        // Flames on the braziers.
        for (int i = 0; i < 4; i++) {
            vec3 at = brazier(i) + vec3(0.0, 0.82, 0.0);
            float k = dot(at + vec3(0.0, 0.4, 0.0) - o, d);
            if (k > hit.x + 0.4) continue;
            vec3 q = o + d * k - at;
            float h = q.y / (0.95 * (1.0 - d.y * d.y));
            if (h < -0.12 || h > 1.0) continue;
            float w = 0.02 + 0.30 * (1.0 - h) * smoothstep(-0.15, 0.15, h);
            float x = dot(q, normalize(cross(vec3(0.0, 1.0, 0.0), d))) + (vnoise(vec2(q.x * 4.0 + float(i) * 7.0, q.y * 3.0 - t * 4.5)) - 0.5) * 0.45 * h;
            float fl = smoothstep(w, w * 0.2, abs(x));
            col += mix(vec3(3.0, 0.42, 0.02), vec3(4.2, 2.2, 0.5), smoothstep(0.7, 0.0, h) * fl) * fl;
        }
        // Fireballs, with a tail as long as the world is fast.
        for (int i = 0; i < 5; i++) {
            vec3 at = vec3(u_fire[i].x, 1.0, u_fire[i].y), way = vec3(u_fire[i].z, 0.0, u_fire[i].w);
            for (int j = 0; j < 7; j++) {
                vec3 q = at - way * float(j) * 0.20 * u_time.z;
                float k = dot(q - o, d);
                if (k > hit.x + 0.3) break;
                vec3 off = o + d * k - q;
                float r = length(off), size = 0.19 - 0.020 * float(j);
                col += FLAME * exp(-r * r / (size * size) * 1.5) * (1.0 - float(j) / 7.0) * (j == 0 ? 1.6 : 0.8 * u_time.z);
                if (j == 0) col += vec3(4.0, 3.0, 1.4) * smoothstep(size * 0.7, size * 0.3, r) + FLAME * 0.10 * exp(-r * 2.4);
            }
        }
        // While you choose, the world goes quiet: darker and with less colour.
        float grey = dot(col, vec3(0.30, 0.59, 0.11));
        col = mix(col, mix(vec3(grey) * vec3(0.72, 0.80, 1.05), col, 0.42) * 0.55, u_time.y);
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.8 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_who: float4[6], u_fire: float4[5] }
var effect = gfx::Pipeline { 0 };
var veil = 0.0;

// The encounter and its effects share the slowed world clock. The selection
// pointer stays on the input clock so it responds at full speed.
fn encounter(t: f64) -> bool {
    if !gpu_ready() { return false; }
    if effect.id == 0 { effect = screen_shader(RUINS); }
    var who = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    var fire = [float4 { 0.0, 0.0, 0.0, 0.0 }; 5];
    let a = t * 1.1;
    who[0] = float4 { cos(a) as f32, (-sin(a)) as f32, (-(a + PI / 2)) as f32, (t * 7) as f32 };
    for i in 5 {
        let b = t * (0.35 + i * 0.05) + i * 1.3;
        let r = 4.9 + 0.5 * sin(t * 1.4 + i);
        who[i + 1] = float4 { (cos(b) * r) as f32, (-sin(b) * r * 0.82) as f32, (-(b + PI / 2 + 0.7)) as f32, (t * 6 + i) as f32 };
        // Each ball starts at a hand and flies through the middle to the far side.
        let life = (t * 0.55 + i * 0.2) % 1;
        let from = (t - life / 0.55) * (0.35 + i * 0.05) + i * 1.3;
        let f = r * (1 - life * 1.7);
        fire[i] = float4 { (cos(from) * f) as f32, (-sin(from) * f * 0.82) as f32, (-cos(from)) as f32, (sin(from) * 0.82) as f32 };
    }
    veil = if w.open { 1.0 } else { 0.0 };
    fill_screen_smooth(effect, Numbers {
        float4 { t as f32, veil as f32, w.scale as f32, 0.0 }, who, fire,
    });
    if !w.open {
        // What the hero holds floats above their head.
        let at = lifted_icon(cos(a), -sin(a));
        icon(w.equipped, at.x, at.y);
    }
    round_rect(2,2,40,21,2.4,"rgba(12,12,26,0.82)");
    round_rect(118,2,40,9.4,2.4,"rgba(12,12,26,0.82)");
    return true;
}

fn lifted_icon(x: f64, z: f64) -> sculpt::Spot { return sculpt::lifted(12, -7, 80 + x * 10, 50 - z * 10, 2.9); }

fn at(deg: f64, r: f64, cx: f64, cy: f64) -> f64, f64 {
    let a = deg * 3.14159265 / 180.0;
    return cx + r * sin(a), cy - r * cos(a);
}

// One wedge of the ring, cut into a few slices so the edges follow the circle.
fn wedge(i: i64, c: const u8[:]) {
    let from = i * 45.0 - 22.5 + 1.0;
    for s in 4 {
        let a0 = from + s * 10.25;
        let a1 = a0 + 10.25;
        let x0, y0 = at(a0, HOLE + 2, CX, CY);
        let x1, y1 = at(a1, HOLE + 2, CX, CY);
        let x2, y2 = at(a1, RIM, CX, CY);
        let x3, y3 = at(a0, RIM, CX, CY);
        quad(x0, y0, x1, y1, x2, y2, x3, y3, c);
    }
}

export "radial-menu" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wheel = toggle("wheel");
    let slow = toggle("slow");
    let dead = number_control("dead", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { replay() }), wheel, dead, slow);
    }

    if !encounter(w.wt) { return; }
    label("EQUIPPED", 4, 4, "#9aa0c8", 4.0);
    icon(w.equipped, 8, 17);
    label(NAMES[w.equipped], 16, 14, WHITE, 5.0);
    label(if w.open && slow { "TIME SLOWED" } else { "TIME NORMAL" }, 156, 4, if w.open && slow { GOLD } else { "#9aa0c8" }, 4.0, 2.0);

    if !w.open {
        round_rect(63,88,34,9,2.4,"rgba(12,12,26,0.88)");
        label("HOLD X", 80, 90, WHITE, 4.5, 1.0);
        return;
    }

    if wheel {
        ring_w(CX,CY,RIM+0.8,"rgba(255,224,160,0.85)",0.5);
        round_rect(131,80,27,17,2.4,"rgba(12,12,26,0.82)");
        for i in 8 {
            let c = if i == w.sel { "rgba(255,190,70,0.92)" } else { "rgba(12,14,30,0.62)" };
            wedge(i, c);
            let ix, iy = at(i * 45.0, (HOLE + RIM) / 2 + 1, CX, CY);
            icon(i,ix,iy);
        }
        // The stick: its dot inside the hole, and the dead zone it must leave first.
        ell(CX, CY, HOLE - 1, HOLE - 1, "rgba(12,14,30,0.66)");
        ring(CX, CY, (HOLE - 1) * dead, "#6d7299", 2, 2);
        let m = hypot(w.sx, w.sy);
        let out = m > dead;
        if m > 0.01 { line(CX, CY, CX + w.sx / max(m, 1.0) * (HOLE - 3), CY + w.sy / max(m, 1.0) * (HOLE - 3), if out { GOLD } else { "#6d7299" }); }
        ell(CX + w.sx / max(m, 1.0) * m * (HOLE - 3), CY + w.sy / max(m, 1.0) * m * (HOLE - 3), 1.8, 1.8, if out { GOLD } else { "#6d7299" });
        round_rect(63,88,34,9,2.4,"rgba(12,12,26,0.88)");
        label(NAMES[w.sel], CX, CY + RIM + 4, WHITE, 5.0, 1.0);
        var deg = atan2(w.sx, -w.sy) * 180.0 / 3.14159265;
        if deg < 0 { deg += 360.0; }
        label("ANGLE", 155, 82, "#9aa0c8", 4.0, 2.0);
        label_number(if out { deg } else { 0.0 }, 0, 155, 88, if out { GOLD } else { "#6d7299" }, 7.0, 2.0);
    } else {
        // The plain list for comparison.
        box(48, 11, 64, 80, "#2a2f48");
        rect(49, 12, 62, 78, "rgba(14,16,34,0.9)");
        for i in 8 {
            let y = 14.0 + i * 9.5;
            if i == w.sel { rect(50, y, 60, 9, "#4f7fe0"); }
            save();
            translate(58, y + 4.5);
            scale(0.6, 0.6);
            icon(i,0,0);
            restore();
            label(NAMES[i], 68, y + 2, if i == w.sel { WHITE } else { "#9aa0c8" }, 4.5);
        }
    }
}
