namespace polarity_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Two bullet colours and a ship that is one of them. A bullet the ship's own colour is
// harmless: it is absorbed and fills the charge meter. The other colour kills. One button
// flips the ship's colour, so every bullet becomes a choice between soaking it up and dodging it.

let LOOP = 30.0;
let SPEED = 52.0;          // ship speed, units per second
let BODY = 3.6;            // a bullet this close to the ship, in its own colour, is absorbed
let CORE = 2.0;            // a bullet this close, in the other colour, kills
let SLOTS = 240;
let FILL = 0.1;            // charge gained per absorbed bullet
let COLOUR = ["#3d8bff", "#ff8a2b"];
let LIGHT = ["#cfe4ff", "#ffe2c2"];
let EMIT_X = [34.0, 126.0];

struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }
struct Shot { x: f64 = 0, y: f64 = 0, a: f64 = 0, target: i64 = 0, alive: bool = false }

struct World {
    x: f64 = 80, y: f64 = 84,
    pol: i64 = 0,                  // which colour the ship is
    switched: f64 = -9,            // when the button was last pressed
    charge: f64 = 0,
    invul: f64 = 0, died: f64 = -9, deaths: i64 = 0,
    bx: f64[240] = [0.0; 240], by: f64[240] = [0.0; 240],
    bvx: f64[240] = [0.0; 240], bvy: f64[240] = [0.0; 240],
    bc: i64[240] = [0; 240], ba: bool[240] = [false; 240],
    next: f64[2] = [0.6, 1.2],     // when each emitter fires next
    bursts: i64[2] = [0, 0],
    sparks: Spark[24] = [Spark {}; 24], spark_head: i64 = 0,
    shots: Shot[10] = [Shot {}; 10],
    flash: f64[2] = [-9.0; 2],     // when each emitter was last hit
}
var w = World {};

fn spawn(x: f64, y: f64, angle: f64, speed: f64, col: i64) {
    for i in SLOTS {
        if !w.ba[i] {
            w.bx[i] = x;
            w.by[i] = y;
            w.bvx[i] = cos(angle) * speed;
            w.bvy[i] = sin(angle) * speed;
            w.bc[i] = col;
            w.ba[i] = true;
            return;
        }
    }
}

fn emitter_x(e: i64) -> f64 { return EMIT_X[e] + 14.0 * sin(sim_time() * 0.45 + e * 2.0); }
fn emitter_y() -> f64 { return 10.0; }

// Each emitter fires a fan aimed at the ship, with the two colours alternating across it.
// Every fourth burst is a slow ring instead.
fn fire(e: i64, rate: f64) {
    let ex = emitter_x(e);
    let ey = emitter_y();
    let n = w.bursts[e];
    if n % 4 == 3 {
        for k in 16 {
            spawn(ex, ey, k * 6.2831853 / 16 + 0.2, 26.0, (k + n) % 2);
        }
    } else {
        let base = atan2(w.y - ey, w.x - ex);
        for k in 7 {
            spawn(ex, ey, base + (k - 3) * 0.13, 38.0, (k + n) % 2);
        }
    }
    w.bursts[e] = n + 1;
    w.next[e] = sim_time() + 1.7 / rate;
}

// With nobody playing: weave across the bottom, and flip the colour to match the bullet
// that will reach the ship first.
fn autopilot_pol() {
    var soonest = 0.45;
    var want = w.pol;
    for i in SLOTS {
        if !w.ba[i] { continue; }
        let rx = w.bx[i] - w.x;
        let ry = w.by[i] - w.y;
        let v2 = w.bvx[i] * w.bvx[i] + w.bvy[i] * w.bvy[i];
        let tca = -(rx * w.bvx[i] + ry * w.bvy[i]) / v2;
        if tca < 0 || tca > soonest { continue; }
        let cx = rx + w.bvx[i] * tca;
        let cy = ry + w.bvy[i] * tca;
        if hypot(cx, cy) < BODY {
            soonest = tca;
            want = w.bc[i];
        }
    }
    if want != w.pol && sim_time() - w.switched > 0.12 {
        w.pol = want;
        w.switched = sim_time();
    }
}

fn kill() {
    w.died = sim_time();
    w.deaths += 1;
    w.invul = 1.0;
    w.charge = 0;
    // Clear the bullets right around the ship so it does not die again at once.
    for i in SLOTS {
        if w.ba[i] && hypot(w.bx[i] - w.x, w.by[i] - w.y) < 16.0 { w.ba[i] = false; }
    }
}

fn step(ctrl: Pad, polar: bool, rate: f64) {
    let t = sim_time();
    if playing() {
        w.x += ctrl.x * SPEED * STEP;
        w.y += ctrl.y * SPEED * STEP;
        if ctrl.action_pressed || ctrl.jump_pressed {
            w.pol = 1 - w.pol;
            w.switched = t;
        }
    } else {
        let tx = 80 + 46 * sin(t * 0.55);
        let ty = 78 + 6 * sin(t * 0.9);
        w.x += clamp(tx - w.x, -SPEED * STEP * 0.7, SPEED * STEP * 0.7);
        w.y += clamp(ty - w.y, -SPEED * STEP * 0.7, SPEED * STEP * 0.7);
        autopilot_pol();
    }
    w.x = clamp(w.x, 4, 156);
    w.y = clamp(w.y, 24, 88);
    w.invul = max(0.0, w.invul - STEP);

    for e in 2 {
        if t >= w.next[e] { fire(e, rate); }
    }

    for i in SLOTS {
        if !w.ba[i] { continue; }
        w.bx[i] = w.bx[i] + w.bvx[i] * STEP;
        w.by[i] = w.by[i] + w.bvy[i] * STEP;
        if w.bx[i] < -4 || w.bx[i] > 164 || w.by[i] < -4 || w.by[i] > 104 {
            w.ba[i] = false;
            continue;
        }
        let d = hypot(w.bx[i] - w.x, w.by[i] - w.y);
        if polar && w.bc[i] == w.pol && d < BODY {
            // Same colour: soak it up.
            w.ba[i] = false;
            w.charge = min(1.0, w.charge + FILL);
            w.sparks[w.spark_head] = Spark { w.bx[i], w.by[i], t };
            w.spark_head = (w.spark_head + 1) % 24;
        } else if d < CORE && w.invul <= 0 {
            w.ba[i] = false;
            kill();
        }
    }

    // A full meter fires homing shots at the two emitters.
    if polar && w.charge >= 1.0 {
        w.charge = 0;
        for k in 10 {
            w.shots[k] = Shot { w.x, w.y, -1.5708 + (k - 4.5) * 0.35, k % 2, true };
        }
    }
    for k in 10 {
        if !w.shots[k].alive { continue; }
        let tx = emitter_x(w.shots[k].target);
        let ty = emitter_y();
        let want = atan2(ty - w.shots[k].y, tx - w.shots[k].x);
        w.shots[k].a = w.shots[k].a + clamp(angle_delta(w.shots[k].a, want), -9.0 * STEP, 9.0 * STEP);
        w.shots[k].x = w.shots[k].x + cos(w.shots[k].a) * 95.0 * STEP;
        w.shots[k].y = w.shots[k].y + sin(w.shots[k].a) * 95.0 * STEP;
        if hypot(tx - w.shots[k].x, ty - w.shots[k].y) < 4.0 {
            w.shots[k].alive = false;
            w.flash[w.shots[k].target] = t;
        }
    }
}

// ---- drawing ----

let SKY_FORT = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D u_glow;   // light from the bullets: red is orange, blue is blue
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;      // seconds, ship visible, ship's colour (0 blue, 1 orange), roll of the ship
        vec4 u_ship;      // x, z, lean, charge
        vec4 u_foe[2];    // x, z, just hit, about to fire
    };
    const vec3 EYE = vec3(0.0, 15.0, -4.0);
    const vec3 SUN = vec3(-0.64, 0.58, 0.50);
    const vec3 BLUE = vec3(0.03, 0.42, 3.2), ORANGE = vec3(3.4, 0.62, 0.03);
    """, sculpt::TOOLS, """
    // The fortress below: blocks on a grid, with a canal down the middle. It slides past.
    float fort(vec3 p, out float top) {
        p.y += 8.0;
        p.z += u_time.x * 1.7;
        vec2 id = floor(p.xz / 2.4), q = p.xz - (id + 0.5) * 2.4;
        float r = hash21(id + 3.0), canal = step(abs(id.x + 0.5), 1.0);
        float h = canal > 0.5 ? 0.15 : 0.7 + 2.9 * r * r + 0.8 * step(3.0, abs(id.x + 0.5));
        float wide = 1.12 - 0.28 * hash21(id + 9.0) * (1.0 - canal);
        float d = box(vec3(q.x, p.y, q.y), vec3(wide, h, wide), 0.06);
        // A smaller storey on top, and pipes and vents on the roof.
        d = min(d, box(vec3(q.x, p.y - h, q.y), vec3(wide * 0.62, 0.42 * hash21(id + 5.0), wide * 0.45) * (1.0 - canal) + 0.001, 0.04));
        vec2 s = floor(p.xz / 0.4), v = p.xz - (s + 0.5) * 0.4;
        if (canal < 0.5 && hash21(s) > 0.62) d = min(d, box(vec3(v.x, p.y - h, v.y), vec3(0.13, 0.16 * hash21(s + 2.0), 0.15), 0.02));
        top = p.y - h;
        float edge = 1.2 - max(abs(q.x), abs(q.y));
        return min(d, max(edge + 0.10, p.y - 4.6));
    }
    // 1 fort, 10 pale plate, 11 dark metal, 12 glowing, 13 glass, 20 enemy shell, 21 enemy metal, 22 enemy eye.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        float top;
        near(hit, p.y < -2.5 ? fort(p, top) * 0.85 : p.y + 2.8, 1.0);
        vec3 q = p - vec3(u_ship.x, 0.0, u_ship.y);
        float d = length(q) - 1.5;
        if (u_time.y > 0.5) {
            if (d > 0.4) near(hit, d, 10.0);
            else {
                q.xy = turn(u_ship.z + u_time.w) * q.xy;
                vec3 m = vec3(abs(q.x), q.y, q.z);
                near(hit, max(limb(m * vec3(1.0, 1.2, 1.0), vec3(0.0, 0.0, -0.55), vec3(0.0, 0.0, 1.02), 0.20, 0.03), -box(m - vec3(0.0, 0.2, 0.55), vec3(0.03, 0.12, 0.4), 0.01)), 10.0);
                near(hit, egg(q - vec3(0.0, 0.16, 0.18), vec3(0.10, 0.11, 0.26)), 13.0);
                // Swept wings with a lighter plate over a dark spar.
                vec3 w = m - vec3(0.50, -0.02, -0.25 );
                w.z += 0.62 * w.x;
                near(hit, box(w, vec3(0.42, 0.045 - 0.03 * w.x, 0.30 - 0.20 * w.x), 0.02), 10.0);
                near(hit, box(w + vec3(0.0, 0.02, 0.30), vec3(0.40, 0.03, 0.05), 0.01), 11.0);
                near(hit, limb(m, vec3(0.88, 0.0, -0.85), vec3(0.88, 0.0, 0.22), 0.05, 0.02), 11.0);
                near(hit, limb(m, vec3(0.24, 0.0, -0.72), vec3(0.24, 0.02, -0.1), 0.12, 0.09), 11.0);
                near(hit, min(length(m - vec3(0.24, 0.0, -0.80)) - 0.09, box(w - vec3(0.02, 0.05, 0.02), vec3(0.30, 0.012, 0.035), 0.008)), 12.0);
            }
        }
        for (int i = 0; i < 2; i++) {
            q = p - vec3(u_foe[i].x, 0.0, u_foe[i].y);
            d = length(q) - 1.7;
            if (d > 0.4) { near(hit, d, 20.0); continue; }
            float t = u_time.x * (i == 0 ? 0.7 : -0.7);
            q.xz = turn(t) * q.xz;
            near(hit, max(length(q * vec3(1.0, 1.5, 1.0)) - 0.62, 0.42 - length(q - vec3(0.0, 0.55, 0.0))) * 0.8, 21.0);
            near(hit, length(q - vec3(0.0, 0.12, 0.0)) - 0.27 - 0.05 * u_foe[i].w, 22.0);
            float a = atan(q.z, q.x), w = 1.5707963, r = length(q.xz);
            a = mod(a, w) - 0.5 * w;
            // Four curved blades, like petals.
            vec3 b = vec3(r * cos(a), q.y, r * sin(a) + 0.32 * (r - 0.6));
            near(hit, box(b - vec3(0.92, 0.05, 0.0), vec3(0.48, 0.07, 0.24 * smoothstep(1.55, 0.5, r)), 0.03) * 0.8, 20.0);
            near(hit, limb(b, vec3(0.5, 0.12, 0.0), vec3(1.30, 0.10, 0.0), 0.05, 0.02) * 0.8, 21.0);
            near(hit, hoop(q, 0.70, 0.055), 21.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        float t = u_time.x;
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 12.0, 34.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.008), sun = normalize(SUN);
        vec3 mine = u_time.z < 0.5 ? BLUE : ORANGE;
        vec3 paint = vec3(0.3), glow = vec3(0.0);
        float kind = hit.y, rough = 0.5;
        if (kind < 1.5) {
            vec3 w = p + vec3(0.0, 8.0, t * 1.7);
            vec2 id = floor(w.xz / 2.4);
            float canal = step(abs(id.x + 0.5), 1.0), r = hash21(id + 21.0);
            paint = mix(vec3(0.46, 0.36, 0.33), vec3(0.72, 0.60, 0.50), r);
            if (r > 0.82) paint = vec3(0.42, 0.12, 0.10);
            paint *= 0.72 + 0.4 * vnoise(w.xz * 3.0) * vnoise(w.xz * 9.0 + 4.0) + 0.2 * hash21(floor(w.xz / 0.8));
            // Seams between plates.
            vec2 g = abs(fract(w.xz / 0.8) - 0.5);
            if (n.y > 0.7) paint *= 1.0 - 0.45 * smoothstep(0.46, 0.49, max(g.x, g.y));
            else {
                vec2 c = vec2(w.x + w.z, w.y) * vec2(4.0, 5.0);
                vec2 f = abs(fract(c) - 0.5);
                if (max(f.x, f.y) < 0.32 && hash21(floor(c)) > 0.60) glow = vec3(2.0, 1.0, 0.32) * 0.8;
            }
            if (canal > 0.5) {
                float flow = vnoise(vec2(w.x * 2.4, w.z * 0.6 + t * 1.2)) * 0.6 + vnoise(vec2(w.x * 6.0, w.z * 1.4 + t * 2.0)) * 0.4;
                paint = vec3(0.03, 0.14, 0.20);
                glow = vec3(0.05, 0.34, 0.44) * smoothstep(0.45, 0.85, flow);
            }
        }
        else if (kind < 10.5) { paint = u_time.z < 0.5 ? vec3(0.66, 0.76, 0.90) : vec3(0.92, 0.66, 0.44); rough = 0.3; }
        else if (kind < 11.5) { paint = vec3(0.10, 0.11, 0.15); rough = 0.3; }
        else if (kind < 12.5) glow = mine * 1.5;
        else if (kind < 13.5) { paint = vec3(0.02, 0.03, 0.05); glow = mine * 0.10; rough = 0.12; }
        else {
            int i = p.x < 0.5 * (u_foe[0].x + u_foe[1].x) ? 0 : 1;
            if (kind < 20.5) { paint = vec3(0.44, 0.16, 0.42); rough = 0.35; }
            else if (kind < 21.5) { paint = vec3(0.70, 0.62, 0.50); rough = 0.3; }
            else glow = mix(vec3(2.4, 0.10, 0.5), vec3(4.0, 2.2, 2.6), u_foe[i].w);
            glow += vec3(3.0, 2.6, 2.2) * u_foe[i].z;
        }
        float ao = corners(p, n, 0.10), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.02, sun, 6.0, 12.0) : 0.0);
        vec3 lit = vec3(1.55, 1.02, 0.68) * max(dot(n, sun), 0.0) * open * 1.25 + mix(vec3(0.16, 0.14, 0.26), vec3(0.22, 0.32, 0.50), n.y * 0.5 + 0.5) * ao;
        vec2 rays = textureLod(u_glow, vec2(p.x / 16.0 + 0.5, 0.5 - p.z / 10.0), 0.0).rb;
        vec3 shot_light = ORANGE * rays.x + BLUE * rays.y;
        lit += shot_light * (kind < 1.5 ? 0.16 : 0.45);
        vec3 col = paint * lit + glow + vec3(1.5, 1.05, 0.7) * shine(n, -d, sun, rough) * open * 0.35;
        if (kind < 1.5) {
            // Air between here and the ground, then clouds that slide by faster because they are nearer.
            col = mix(col, vec3(0.32, 0.28, 0.44), 0.34);
            for (int i = 0; i < 2; i++) {
                float h = -5.0 + 1.6 * float(i);
                vec3 c = o + d * ((h - o.y) / d.y);
                vec2 q = vec2(c.x, c.z + t * (2.0 + 0.7 * float(i))) * 0.26 + 7.0 * float(i);
                float here = fbm(q + 0.5 * fbm(q * 1.7)), there = fbm(q + vec2(-0.14, 0.12) + 0.5 * fbm(q * 1.7 + 0.1));
                float thick = smoothstep(0.50, 0.74, here) * 0.85;
                vec3 puff = mix(vec3(0.24, 0.20, 0.38), vec3(1.05, 0.74, 0.62), clamp(0.45 + (here - there) * 5.0, 0.0, 1.0));
                puff += shot_light * 0.14;
                col = mix(col, puff, thick);
            }
            // A dark band under the fight keeps bullets readable.
            col *= 0.36;
        }
        // Engine flames.
        if (u_time.y > 0.5) for (int i = 0; i < 2; i++) {
            vec2 e = vec2(s.x - 80.0, 50.0 - s.y) * 0.1 - (u_ship.xy + vec2((i == 0 ? 0.24 : -0.24) * cos(u_time.w), -0.9));
            float len = 0.75 + 0.12 * sin(t * 50.0 + float(i));
            col += mine * exp(-e.x * e.x * 160.0) * smoothstep(-len, 0.0, e.y) * smoothstep(0.12, 0.0, e.y) * 0.9;
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.12)) * (1.0 - 0.6 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_ship: float4, u_foe: float4[2] }
var effect = gfx::Pipeline { 0 };
var glow_picture = gfx::Texture { 0 };
var soft = gfx::Sampler { 0 };
let GW = 40;
let GH = 25;
var glow: f64[2000] = [0.0; 2000];
var glow_px: u8[4000] = [0; 4000];

// Every bullet lights what is around it. Add them up on a coarse grid, one sheet per colour.
fn shed_light() {
    for i in GW * GH * 2 { glow[i] = 0.0; }
    for i in SLOTS {
        if !w.ba[i] { continue; }
        let cx = floor(w.bx[i] / 4) as i64;
        let cy = floor(w.by[i] / 4) as i64;
        for y in max(cy - 2, 0)..min(cy + 3, GH) {
            for x in max(cx - 2, 0)..min(cx + 3, GW) {
                let far = hypot(x * 4 + 2 - w.bx[i], y * 4 + 2 - w.by[i]);
                let at = (y * GW + x) * 2 + w.bc[i];
                glow[at] = glow[at] + max(0.0, 1 - far / 10) * 0.55;
            }
        }
    }
    for i in GW * GH {
        glow_px[i*4] = (min(glow[i*2 + 1], 1.0) * 255) as u8;
        glow_px[i*4 + 2] = (min(glow[i*2], 1.0) * 255) as u8;
        glow_px[i*4 + 3] = 255;
    }
    gfx::update_texture(glow_picture, glow_px[..]);
}

fn draw_bullet(x: f64, y: f64, col: i64) {
    radial_glow(x, y, 4.6, COLOUR[col], if col == 0 { "rgba(40,110,255,0)" } else { "rgba(255,110,20,0)" });
}
fn draw_core(x: f64, y: f64, col: i64) {
    ell(x, y, 1.9, 1.9, COLOUR[col]);
    ell(x, y, 1.15, 1.15, WHITE);
}

export "polarity" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let polar = toggle("polar");
    let rate = number_control("rate", 1.5);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), polar, rate);
    }
    let t = sim_time();

    if !gpu_ready() { return; }
    if effect.id == 0 {
        effect = screen_shader(SKY_FORT);
        glow_picture = gfx::texture2d(GW, GH);
        soft = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
    }
    shed_light();
    var foes = [float4 { 0.0, 0.0, 0.0, 0.0 }; 2];
    for e in 2 {
        foes[e] = float4 {
            ((emitter_x(e) - 80) * 0.1) as f32, ((50 - emitter_y()) * 0.1) as f32,
            clamp(1 - (t - w.flash[e]) / 0.2, 0, 1) as f32, clamp(1 - (w.next[e] - t) / 0.35, 0, 1) as f32,
        };
    }
    let blink = w.invul > 0 && ((t * 12) as i64) % 2 == 0;
    // Changing colour rolls the ship right round.
    let turned = clamp((t - w.switched) / 0.28, 0, 1);
    let lean = if playing() { 0.0 } else { clamp((80 + 46 * sin(t * 0.55 + 0.2) - w.x) * 0.03, -0.5, 0.5) };
    let numbers = Numbers {
        float4 { t as f32, if blink { 0.0 } else { 1.0 }, w.pol as f32, (ease_in_out(turned) * 2 * PI) as f32 },
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, lean as f32, w.charge as f32 },
        foes,
    };
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, glow_picture, soft);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();

    for k in 10 {
        let s = w.shots[k];
        if s.alive {
            line_w(s.x, s.y, s.x - cos(s.a) * 9, s.y - sin(s.a) * 9, COLOUR[w.pol], 1.6);
            line_w(s.x, s.y, s.x - cos(s.a) * 6, s.y - sin(s.a) * 6, WHITE, 0.7);
            ell(s.x, s.y, 1.2, 1.2, LIGHT[w.pol]);
        }
    }

    additive(true);
    for i in SLOTS {
        if w.ba[i] { draw_bullet(w.bx[i], w.by[i], w.bc[i]); }
    }
    if !blink { radial_glow(w.x, w.y, 8, if w.pol == 0 { "rgba(50,120,255,0.55)" } else { "rgba(255,120,30,0.5)" }, "#0000"); }
    additive(false);
    for i in SLOTS {
        if w.ba[i] { draw_core(w.bx[i], w.by[i], w.bc[i]); }
    }

    // Absorbed bullets fly into the ship.
    for k in 24 {
        let age = t - w.sparks[k].born;
        if age >= 0 && age < 0.2 {
            let f = age / 0.2;
            let sx = w.sparks[k].x + (w.x - w.sparks[k].x) * f;
            let sy = w.sparks[k].y + (w.y - w.sparks[k].y) * f;
            opacity(1 - f);
            ell(sx, sy, 1.4 * (1 - f) + 0.4, 1.4 * (1 - f) + 0.4, WHITE);
            opacity(1);
        }
    }

    // What a bullet of the same colour must touch, and the small core that the other colour kills.
    if !blink {
        ring_w(w.x, w.y, BODY + 0.6, LIGHT[w.pol], 0.45);
        // The charge fills the ring.
        for k in 10 {
            if w.charge < (k + 1) * FILL - 0.001 { continue; }
            let a = k * PI / 5 - PI / 2;
            ell(w.x + cos(a) * 7.4, w.y + sin(a) * 7.4, 0.75, 0.75, LIGHT[w.pol]);
        }
        ell(w.x, w.y, 0.8, 0.8, WHITE);
    }
    let since = t - w.died;
    if since < 0.5 {
        opacity(1 - since / 0.5);
        additive(true);
        radial_glow(w.x, w.y, 6 + since * 40, "#fff2d0", "#ff7a2000");
        additive(false);
        ring_w(w.x, w.y, since * 40, WHITE, 0.9);
        opacity(1);
    }

    round_rect(3, 91, 38, 7, 2, "rgba(8,9,24,0.78)");
    label("CHARGE", 5.5, 93, "#aab4e0", 3.2);
    for k in 10 {
        round_rect(20 + k * 2, 92.8, 1.5, 3.4, 0.4, if w.charge >= (k + 1) * FILL - 0.001 { LIGHT[w.pol] } else { "#283064" });
    }
    round_rect(135, 91, 22, 7, 2, "rgba(8,9,24,0.78)");
    label("HITS", 137.5, 93, "#aab4e0", 3.2);
    label_number(w.deaths, 0, 154.5, 92.7, WHITE, 3.8, 2);
    if !polar {
        round_rect(57, 91, 46, 7, 2, "rgba(8,9,24,0.78)");
        label("EVERY BULLET KILLS", 80, 93, SUN, 3.2, 1);
    }
}
