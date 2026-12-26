namespace offscreen_mercy_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Six spitters circle the player and take turns to shoot. The bright rectangle is the camera.
// With mercy on, a spitter outside it charges its next shot slowly, so the player is rarely
// shot by something they cannot see.

let LOOP = 13.96;       // two laps of the autopilot's circle
let HALF_W = 40.0;      // half the camera rectangle
let HALF_H = 24.0;
let SPEED = 34.0;
let RELOAD = 1.7;       // seconds of charge before a spitter fires
let SHOT_SPEED = 42.0;

// Each spitter has a seat on a slow circle around the player: starting angle, spin, distance.
let PHASE = [0.0, 1.05, 2.1, 3.15, 4.2, 5.25];
let SPIN = [0.5, -0.4, 0.35, -0.55, 0.45, -0.3];
let DIST = [34.0, 52.0, 38.0, 56.0, 32.0, 46.0];

struct Foe { x: f64 = 80, y: f64 = 50, charge: f64 = 0, flash: f64 = 0 }
// `unseen` remembers whether the shot was fired from outside the camera.
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, unseen: bool = false }
struct World {
    x: f64 = 80, y: f64 = 50,
    stride: f64 = 0, face: f64 = 0,
    foes: Foe[6] = [Foe {}; 6],
    shots: Shot[24] = [Shot {}; 24],
    next: i64 = 0,
    seen_hits: i64 = 0, unseen_hits: i64 = 0, hurt: f64 = 0,
}
var w = World {};

fn fresh() -> World {
    var f = World { x: 96, y: 50, .. };
    for &e, i in f.foes {
        e.charge = i * 0.3;
        e.x = 80 + DIST[i] * cos(PHASE[i]);
        e.y = 50 + 0.7 * DIST[i] * sin(PHASE[i]);
    }
    return f;
}

// The camera follows the player but cannot leave the level.
fn camera() -> f64, f64 {
    return clamp(w.x, HALF_W, 160.0 - HALF_W), clamp(w.y, HALF_H, 100.0 - HALF_H);
}

fn on_screen(x: f64, y: f64) -> bool {
    let cx, cy = camera();
    return abs(x - cx) < HALF_W && abs(y - cy) < HALF_H;
}

// Two laps round a circle, then start over.
fn replay() -> Input {
    let a = 0.9 * sim_time();
    return Input { x: -0.42 * sin(a), y: 0.42 * cos(a) };
}

fn step(ctrl: Pad, mercy: bool, rate: f64) {
    if hypot(ctrl.x,ctrl.y) > 0 { w.face = atan2(ctrl.y,ctrl.x); w.stride += hypot(ctrl.x,ctrl.y)*SPEED*STEP*0.52; }
    w.x = clamp(w.x + ctrl.x * SPEED * STEP, 8.0, 152.0);
    w.y = clamp(w.y + ctrl.y * SPEED * STEP, 8.0, 92.0);
    w.hurt = max(0.0, w.hurt - STEP);
    let t = sim_time();
    for &e, i in w.foes {
        // Glide toward the seat, so the ring around the player keeps turning.
        let a = PHASE[i] + SPIN[i] * t;
        let sx = clamp(w.x + DIST[i] * cos(a), 6.0, 154.0);
        let sy = clamp(w.y + 0.7 * DIST[i] * sin(a), 6.0, 94.0);
        let d = hypot(sx - e.x, sy - e.y);
        if d > 0.01 {
            let m = min(d, 42 * STEP);
            e.x += (sx - e.x) / d * m;
            e.y += (sy - e.y) / d * m;
        }
        e.flash = max(0.0, e.flash - STEP);
        // The trick: a spitter out of sight charges at a fraction of the normal rate.
        let hidden = !on_screen(e.x, e.y);
        e.charge += STEP * (if hidden && mercy { rate } else { 1.0 });
        if e.charge >= RELOAD {
            e.charge = 0;
            e.flash = 0.3;
            let dx = w.x - e.x;
            let dy = w.y - e.y;
            let len = max(0.001,hypot(dx, dy));
            w.shots[w.next] = Shot {
                x: e.x, y: e.y, vx: dx / len * SHOT_SPEED, vy: dy / len * SHOT_SPEED,
                life: 2.4, unseen: hidden,
            };
            w.next = (w.next + 1) % 24;
        }
    }
    for &s in w.shots {
        if s.life <= 0 { continue; }
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.life -= STEP;
        if hypot(s.x - w.x, s.y - w.y) < 5.5 {
            s.life = 0;
            w.hurt = 0.35;
            if s.unseen { w.unseen_hits += 1; } else { w.seen_hits += 1; }
        }
    }
}

// An overgrown temple court, seen from above. The floor is the picture, so the camera rectangle lies on it.
let COURT = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_me;       // x, z, heading, stride
        vec4 u_state;    // time, running, hurt, slow charging on
        vec4 u_camera;   // middle x and z, half width, half depth
        vec4 u_foe[6];   // x, z, heading, charge (2 more while it spits)
    };
    const vec3 EYE = vec3(0.0, 13.0, -6.6);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 floor, 2 stone, 3 fire, 4 leaves, 5 hide, 6 horn, 7 eye, 8 spit; 10 up the hero.
    vec2 scene(vec3 p) {
        float bump = 0.05 * vnoise(p.xz * 1.1);
        vec2 q2 = p.xz * 0.8;
        q2.x += 0.5 * mod(floor(q2.y), 2.0);
        vec2 f = abs(fract(q2) - 0.5);
        vec2 hit = vec2(p.y + 0.035 * smoothstep(0.44, 0.49, max(f.x, f.y)) - 0.05 * hash21(floor(q2)) * smoothstep(0.49, 0.42, max(f.x, f.y)), 1.0);
        vec3 q = vec3(abs(p.x), p.y, p.z);
        // Low broken walls round the court with braziers on them.
        vec3 c = vec3(q.x - 8.1, p.y - 0.35, mod(p.z + 0.62, 1.24) - 0.62);
        float h = 0.45 + 0.35 * hash11(floor((p.z + 0.62) / 1.24) + 7.0);
        near(hit, box(c, vec3(0.45, h, 0.59), 0.08), 2.0);
        c = vec3(mod(p.x + 0.7, 1.4) - 0.7, p.y - 0.3, p.z - 5.15);
        h = 0.55 + 0.5 * hash11(floor((p.x + 0.7) / 1.4) + 31.0);
        near(hit, box(c, vec3(0.67, h, 0.4), 0.08), 2.0);
        c = vec3(q.x - 7.35, p.y, abs(p.z - 0.2) - 3.1);
        near(hit, can(c - vec3(0.0, 0.42, 0.0), 0.30, 0.42, 0.05), 2.0);
        near(hit, can(c - vec3(0.0, 0.92, 0.0), 0.42, 0.13, 0.05), 2.0);
        float t = u_state.x * 8.0 + p.x * 3.0 + p.z;
        vec3 fire = c - vec3(0.05 * sin(t + c.y * 7.0), 1.05, 0.05 * cos(t * 0.9 + c.y * 8.0));
        near(hit, blend(egg(fire, vec3(0.30, 0.13, 0.30)), egg(fire - vec3(0.0, 0.22, 0.0), vec3(0.17, 0.32 + 0.04 * sin(t), 0.17)), 0.15) * 0.8, 3.0);
        // Ivy creeps in over the corners.
        c = vec3(q.x - 7.9, p.y - 0.4, abs(p.z) - 5.0);
        float d = length(c * vec3(0.55, 1.0, 0.75)) - 0.95;
        if (d < 0.4) d += 0.16 * sin(p.x * 8.0) * sin(p.y * 9.0 + 1.0) * sin(p.z * 8.5) + 0.05 * sin(p.x * 21.0) * sin(p.z * 23.0);
        near(hit, d * 0.6, 4.0);
        for (int i = 0; i < 6; i++) {
            q = p - vec3(u_foe[i].x, 0.0, u_foe[i].y);
            d = length(q - vec3(0.0, 0.55, 0.0)) - 1.0;
            if (d > 0.25) { near(hit, d, 5.0); continue; }
            q.xz = turn(u_foe[i].z) * q.xz;
            float beat = u_state.x * 6.0 + float(i) * 1.9, charge = min(u_foe[i].w, 1.0);
            float lift = 0.62 + 0.04 * sin(beat);
            vec3 b = q - vec3(-0.04, lift, 0.0);
            d = egg(b, vec3(0.43, 0.38, 0.42));
            // Six legs, walking in two sets of three.
            float a = atan(q.z, q.x), id = floor(a / 1.0471976 + 0.5);
            float al = a - id * 1.0471976;
            vec3 l = vec3(length(q.xz) * cos(al), q.y, length(q.xz) * sin(al));
            float up = 0.10 * max(sin(beat * 1.5 + id * 3.1415927), 0.0);
            d = blend(d, min(limb(l, vec3(0.28, lift - 0.05, 0.0), vec3(0.62, 0.52 + up, 0.0), 0.10, 0.065), limb(l, vec3(0.62, 0.52 + up, 0.0), vec3(0.76, 0.02 + up, 0.0), 0.065, 0.02)), 0.07);
            // The snout blows up as it charges.
            d = blend(d, egg(b - vec3(0.36, -0.10, 0.0), vec3(0.16 + 0.04 * charge, 0.13 + 0.06 * charge, 0.15 + 0.06 * charge)), 0.08);
            near(hit, d * 0.85, 5.0);
            vec3 m = vec3(b.x, b.y, abs(b.z));
            near(hit, limb(m, vec3(0.02, 0.28, 0.24), vec3(-0.16, 0.58, 0.40), 0.085, 0.012), 6.0);
            near(hit, limb(m, vec3(-0.28, 0.24, 0.0), vec3(-0.50, 0.42, 0.0), 0.07, 0.01), 6.0);
            near(hit, length(b - vec3(0.20, 0.22, 0.0)) - 0.205, 7.0);
            near(hit, length(b - vec3(0.50, -0.09, 0.0)) - 0.03 - 0.12 * charge, 8.0);
        }
        q = p - vec3(u_me.x, 0.0, u_me.y);
        q.xz = turn(u_me.z) * q.xz;
        person(hit, q, u_me.w, u_state.y, true, 10.0);
        near(hit, limb(q, vec3(-0.24, 1.42, -0.16), vec3(-0.34, 0.72, 0.20), 0.03, 0.03), 16.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, out float glow) {
        glow = 0.0;
        if (kind < 2.5) {
            vec2 q = p.xz * 0.8;
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            vec3 slab = mix(vec3(0.20, 0.23, 0.24), vec3(0.38, 0.38, 0.34), kind < 1.5 ? hash21(floor(q) + 5.0) : 0.6) * (0.6 + 0.65 * fbm(p.xz * 2.4 + p.y));
            // Moss lives in the joints and spreads from there.
            float moss = smoothstep(0.42, 0.66, fbm(p.xz * 1.3 + 3.0) + 0.42 * smoothstep(0.36, 0.5, max(f.x, f.y)) * step(kind, 1.5) + 0.12 * step(1.5, kind));
            slab = mix(slab, mix(vec3(0.05, 0.10, 0.05), vec3(0.16, 0.23, 0.09), vnoise(p.xz * 13.0)), moss);
            // A ring of old gold in the middle of the court.
            float r = length(p.xz - vec2(0.0, 0.1)), a = atan(p.z - 0.1, p.x);
            if (kind < 1.5 && (abs(r - 3.6) < 0.055 || abs(r - 3.95) < 0.03 || abs(r - 3.77) < 0.07 && fract(a * 7.0) < 0.5)) slab = mix(slab, vec3(0.62, 0.42, 0.14), 0.8 - 0.6 * moss);
            return slab;
        }
        if (kind < 4.5) return mix(vec3(0.04, 0.14, 0.04), vec3(0.20, 0.40, 0.08), vnoise(p.xz * 7.0 + p.y * 5.0));
        if (kind < 8.5) {
            // Work out which beast this is, to know where its eye points and how full it is.
            int who = 0;
            float best = 1e5;
            for (int i = 0; i < 6; i++) { float r = length(p.xz - u_foe[i].xy); if (r < best) { best = r; who = i; } }
            vec3 q = p - vec3(u_foe[who].x, 0.0, u_foe[who].y);
            q.xz = turn(u_foe[who].z) * q.xz;
            float beat = u_state.x * 6.0 + float(who) * 1.9, charge = min(u_foe[who].w, 1.0);
            q -= vec3(-0.04, 0.62 + 0.04 * sin(beat), 0.0);
            if (kind < 5.5) return mix(vec3(0.26, 0.05, 0.42), vec3(0.62, 0.16, 0.58), smoothstep(0.1, 0.5, q.x + 0.4 * vnoise(q.xz * 9.0 + q.y * 7.0))) * (sin(length(q.xz) * 26.0) > 0.72 && q.y > 0.1 ? 1.7 : 1.0);
            if (kind < 6.5) return vec3(0.84, 0.74, 0.55);
            if (kind < 7.5) {
                vec3 e = normalize(q - vec3(0.20, 0.22, 0.0));
                float away = acos(clamp(dot(e, normalize(vec3(0.80, 0.56, 0.0))), -1.0, 1.0));
                if (away < 0.24) return vec3(0.01);
                if (away < 0.52) return vec3(1.0, 0.62, 0.05);
                return vec3(0.95, 0.92, 0.84);
            }
            glow = 0.4 + 2.6 * charge * charge;
            return vec3(1.0, 0.42, 0.08);
        }
        float k = kind - 10.0;
        if (k > 5.5) return vec3(0.60, 0.62, 0.68);
        if (k < 0.5) return vec3(0.74, 0.70, 0.58);
        if (k < 1.5) return vec3(0.86, 0.58, 0.42);
        if (k < 2.5) return vec3(0.28, 0.15, 0.07);
        if (k < 3.5) return vec3(0.18, 0.17, 0.22);
        return vec3(0.03, 0.30, 0.68);
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 ground = vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1);
        vec3 o = EYE, d = normalize(ground - EYE);
        vec2 hit = march(o, d, 9.0, 26.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), col;
        if (hit.y > 2.5 && hit.y < 3.5) col = mix(vec3(6.0, 1.5, 0.2), vec3(9.0, 6.0, 2.2), max(dot(n, -d), 0.0));
        else {
            float glow;
            vec3 paint = paint_of(hit.y, p, glow);
            float ao = corners(p, n, 0.10);
            vec3 moon = normalize(vec3(-0.48, 0.80, 0.30));
            vec3 lit = vec3(0.62, 0.86, 1.05) * 0.95 * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.02, moon, 4.0, 8.0) : 0.0);
            lit += vec3(0.12, 0.18, 0.24) * ao * (0.75 + 0.25 * n.y);
            for (int i = 0; i < 4; i++) {
                vec3 way = vec3(i < 2 ? -7.35 : 7.35, 1.45, i == 0 || i == 2 ? -2.9 : 3.3) - p;
                float far = dot(way, way);
                lit += vec3(1.0, 0.45, 0.13) * 5.5 * ao * (0.25 + 0.75 * max(dot(n, normalize(way)), 0.0)) / (0.8 + far) * (1.0 + 0.1 * sin(u_state.x * 11.0 + float(i) * 2.0));
            }
            for (int i = 0; i < 6; i++) {
                vec3 way = vec3(u_foe[i].x, 0.6, u_foe[i].y) - p;
                lit += vec3(1.0, 0.40, 0.08) * min(u_foe[i].w, 1.0) * 0.45 * ao / (0.35 + dot(way, way));
            }
            col = paint * lit + paint * glow;
            col += vec3(0.6, 0.8, 1.0) * shine(n, -d, moon, 0.4) * (hit.y > 4.5 ? 0.25 : 0.06);
            if (hit.y > 9.0) {
                col += vec3(0.10, 0.30, 0.55) * pow(1.0 - max(dot(n, -d), 0.0), 2.5);
                col = mix(col, vec3(1.6, 0.10, 0.05), 0.65 * u_state.z);
            }
        }
        // Whatever lies outside the camera is what the player cannot see: cold, dark and grey.
        vec2 off = abs(ground.xz - u_camera.xy) - u_camera.zw;
        float outside = smoothstep(-0.02, 0.04, max(off.x, off.y)) * (hit.y > 2.5 && hit.y < 3.5 ? 0.3 : 1.0);
        float grey = dot(col, vec3(0.3, 0.59, 0.11));
        col = mix(col, mix(vec3(grey), col, 0.45) * vec3(0.30, 0.36, 0.50), outside);
        col = film(vivid(col * 1.2, 1.1));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_me: float4, u_state: float4, u_camera: float4, u_foe: float4[6] }
var effect = gfx::Pipeline { 0 };
var was_x = 80.0;
var was_y = 50.0;
var running = 0.0;

fn up(x: f64, y: f64, h: f64) -> sculpt::Spot { sculpt::lifted(13.0, -6.6, x, y, h) }

fn corner(x: f64, y: f64, dx: f64, dy: f64) {
    line_w(x, y, x + dx, y, "#ffffff", 1.1);
    line_w(x, y, x, y + dy, "#ffffff", 1.1);
}

export "offscreen-mercy" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(COURT); }
    let mercy = toggle("mercy");
    let rate = number_control("rate", 0.05);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = fresh(); }
    for i in steps {
        step(tick(replay()), mercy, rate);
    }

    if steps > 0 && !reset { running = min(0.95, hypot(w.x - was_x, w.y - was_y) / (steps * STEP) / 15.0); }
    was_x = w.x;
    was_y = w.y;
    let cx, cy = camera();
    var foes = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    for e, i in w.foes {
        foes[i] = float4 { ((e.x - 80) * 0.1) as f32, ((50 - e.y) * 0.1) as f32, (0 - atan2(w.y - e.y, w.x - e.x)) as f32, clamp(e.charge / RELOAD, 0, 1) as f32 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, (0 - w.face) as f32, (w.stride * 0.8) as f32 },
        float4 { sim_time() as f32, running as f32, (w.hurt / 0.35) as f32, 0.0 },
        float4 { ((cx - 80) * 0.1) as f32, ((50 - cy) * 0.1) as f32, (HALF_W * 0.1) as f32, (HALF_H * 0.1) as f32 },
        foes,
    });

    // Shots fly at chest height. Gold ones were fired in sight, red ones from outside it.
    additive(true);
    for s in w.shots {
        if s.life <= 0 { continue; }
        let a = up(s.x, s.y, 0.75);
        for k in 7 {
            let b = up(s.x - s.vx * 0.022 * k, s.y - s.vy * 0.022 * k, 0.75);
            opacity(0.5 * (1 - k / 7.0));
            radial_glow(b.x, b.y, 3.2 - 0.3 * k, if s.unseen { "rgba(255,60,50,0.9)" } else { "rgba(255,176,50,0.9)" }, "rgba(0,0,0,0)");
        }
        opacity(1);
        radial_glow(a.x, a.y, 4.6, if s.unseen { "rgba(255,70,60,0.95)" } else { "rgba(255,190,70,0.95)" }, "rgba(0,0,0,0)");
        ell(a.x, a.y, 1.15, 1.15, "#fff6dc");
    }
    additive(false);
    // How far along each beast is with its next shot.
    for e in w.foes {
        let slow = mercy && !on_screen(e.x, e.y);
        let a = up(e.x, e.y, 1.35);
        let ax = clamp(a.x, 7.0, 153.0);
        round_rect(ax - 5.5, a.y - 1.4, 11, 2.2, 1.1, "rgba(8,10,22,0.8)");
        let k = min(e.charge / RELOAD, 1.0);
        if k > 0.05 { round_rect(ax - 5, a.y - 0.9, 10 * k, 1.2, 0.6, if slow { MINT } else { GOLD }); }
        if slow { label("Z", ax + 7.5, a.y - 3.2, MINT, 3.4, 1); }
    }
    if w.hurt > 0 { ring_w(w.x, w.y, 6 + 14 * (0.35 - w.hurt), RED, 1.0); }

    // The camera, drawn like a viewfinder.
    let l = cx - HALF_W;
    let r = cx + HALF_W;
    let t = cy - HALF_H;
    let b = cy + HALF_H;
    opacity(0.35);
    box(l, t, 2 * HALF_W, 2 * HALF_H, WHITE);
    opacity(1);
    corner(l, t, 7, 7);
    corner(r, t, -7, 7);
    corner(l, b, 7, -7);
    corner(r, b, -7, -7);
    label("WHAT YOU SEE", l + 2.5, t + 2.5, WHITE, 3.2);

    // Hits taken, split by whether the shooter was on screen when it fired.
    round_rect(4, 88, 62, 8.5, 2, "rgba(8,10,22,0.82)");
    ell(9, 92.2, 1.7, 1.7, GOLD);
    label("HITS SEEN COMING", 13, 90.6, "#e6e2cf", 3.4);
    label_number(w.seen_hits, 0, 62, 89.7, GOLD, 5, 2);
    round_rect(88, 88, 68, 8.5, 2, "rgba(8,10,22,0.82)");
    ell(93, 92.2, 1.7, 1.7, RED);
    label("HITS FROM OFF SCREEN", 97, 90.6, "#e6e2cf", 3.4);
    label_number(w.unseen_hits, 0, 152, 89.7, RED, 5, 2);
}
