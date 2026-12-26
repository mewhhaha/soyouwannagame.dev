namespace lock_on_targeting_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Lock-on, seen from above. While locked, the stick no longer means north, east, south and west.
// It means "around the target" (left and right) and "closer or further" (up and down). The
// knight always faces the target, and the camera keeps both of them in the picture.

let LOOP = 24.0;
let SPEED = 46.0;
let SWING = 0.26;      // seconds a sword swing lasts
let REACH = 17.0;      // how far the sword reaches from the knight's middle
let ARC = 1.0;         // half the width of the swing, in radians

struct Hero {
    x: f64 = -40, y: f64 = 24, face: f64 = -0.5,
    cam_x: f64 = 0, cam_y: f64 = 0, zoom: f64 = 0.8,
    stride: f64 = 0,
    bars: f64 = 0,         // black bars slide in while locked, 0 to 1
    swing: f64 = -1,       // seconds into a swing, or -1
    checked: bool = false, // this swing has already been tested for a hit
    hits: i64 = 0, flash: f64 = 0, push_x: f64 = 0, push_y: f64 = 0,
}
var hero = Hero {};
var locked = true;
var framing = true;

// The enemy drifts in a slow figure of eight. It is a function of time, so scrubbing is free.
fn enemy_x(t: f64) -> f64 { return 44 * sin(0.45 * t) + hero.push_x; }
fn enemy_y(t: f64) -> f64 { return 22 * sin(0.9 * t) + hero.push_y; }

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// The knight's sword hits if the enemy is in front of it, inside the swing's arc.
fn swing_hits(ex: f64, ey: f64) -> bool {
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    return hypot(dx, dy) < REACH + 8 && abs(angle_gap(hero.face, atan2(dy, dx))) < ARC;
}

fn step(ctrl: Pad) {
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let before_x = hero.x;
    let before_y = hero.y;
    if locked {
        // Up and down change the distance. Left and right slide round the target, staying the
        // same distance away, so the knight circles it while still facing it.
        let ahead = -ctrl.y;
        let dir_x = dx / dist;
        let dir_y = dy / dist;
        // Right-hand side of someone facing the target, on a screen where y points down.
        let side_x = -dir_y;
        let side_y = dir_x;
        let nx = hero.x + (side_x * ctrl.x + dir_x * ahead) * SPEED * STEP;
        let ny = hero.y + (side_y * ctrl.x + dir_y * ahead) * SPEED * STEP;
        let round = clamp(dist - ahead * SPEED * STEP, 13.0, 120.0);
        let ox = nx - ex;
        let oy = ny - ey;
        let on = max(hypot(ox, oy), 0.001);
        hero.x = ex + ox / on * round;
        hero.y = ey + oy / on * round;
        hero.face = atan2(ey - hero.y, ex - hero.x);
    } else {
        // Free movement: the stick is a direction on the map, and the knight faces the way it walks.
        let len = hypot(ctrl.x, ctrl.y);
        if len > 0.05 {
            let k = if len > 1 { 1 / len } else { 1.0 };
            hero.x += ctrl.x * k * SPEED * STEP;
            hero.y += ctrl.y * k * SPEED * STEP;
            let want = atan2(ctrl.y, ctrl.x);
            hero.face += clamp(angle_gap(hero.face, want), -16 * STEP, 16 * STEP);
        }
    }
    hero.x = clamp(hero.x, -104.0, 104.0);
    hero.y = clamp(hero.y, -64.0, 64.0);

    hero.stride += hypot(hero.x-before_x,hero.y-before_y)*0.47;
    if ctrl.action_pressed && hero.swing < 0 { hero.swing = 0; hero.checked = false; }
    if hero.swing >= 0 {
        hero.swing += STEP;
        if !hero.checked && hero.swing > 0.08 {
            hero.checked = true;
            if swing_hits(ex, ey) {
                hero.hits += 1;
                hero.flash = 0.22;
            }
        }
        if hero.swing > SWING { hero.swing = -1; }
    }
    hero.flash = max(0.0, hero.flash - STEP);

    // The camera: on the knight, or, while locked, in the middle of both and zoomed to fit them.
    var tx = hero.x;
    var ty = hero.y;
    var tz = 0.8;
    if locked && framing {
        tx = (hero.x + ex) / 2;
        ty = (hero.y + ey) / 2;
        tz = clamp(min(96 / max(abs(hero.x - ex), 1.0), 54 / max(abs(hero.y - ey), 1.0)), 0.5, 1.05);
    }
    let ease = 1 - exp(-5 * STEP);
    hero.cam_x += (tx - hero.cam_x) * ease;
    hero.cam_y += (ty - hero.cam_y) * ease;
    hero.zoom += (tz - hero.zoom) * ease;
    hero.bars += ((if locked { 1.0 } else { 0.0 }) - hero.bars) * (1 - exp(-8 * STEP));
}

// With nobody at the keys, play the same plan whether or not the lock is on: circle the enemy,
// step in, swing while circling, back off, circle the other way. The plan is turned into the
// stick for the current mode, so the lock changes what the same plan looks like.
fn autopilot() -> Input {
    let t = sim_time();
    let p = t % 8.0;
    var strafe = 1.0;
    var radius = 36.0;
    var swing = false;
    if p >= 3.5 && p < 5.9 { strafe = 0.55; radius = 17.0; }
    if p >= 5.9 && p < 6.6 { strafe = 0.0; radius = 36.0; }
    if p >= 6.6 { strafe = -1.0; }
    if (p > 4.5 && p < 4.54) || (p > 5.0 && p < 5.04) || (p > 5.5 && p < 5.54) { swing = true; }
    let dx = enemy_x(t) - hero.x;
    let dy = enemy_y(t) - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let ahead = clamp((dist - radius) * 0.2, -1.0, 1.0);
    if locked { return Input { x: strafe, y: -ahead, action: swing }; }
    // The same plan as a direction on the map.
    let vx = dx / dist * ahead + -dy / dist * strafe;
    let vy = dy / dist * ahead + dx / dist * strafe;
    return Input { x: vx, y: vy, action: swing };
}

// The arena is seen from above at a slant. The floor is the picture: ten units to a metre.
let ARENA = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_hero;     // x, z, heading, stride
        vec4 u_foe;      // x, z, heading, white flash
        vec4 u_camera;   // middle x and z, zoom, time
        vec4 u_state;    // sword swing 0 to 1 or -1, how fast the hero walks, locked, distance to the target
    };
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 floor, 2 stone, 3 fire, 4 iron bowl, 5 rubble and moss; 10 up the hero, 20 blade, 21 gold, 22 blue shield, 23 arm;
    // 30 up the enemy, 40 its plates, 41 horns, 42 eyes, 43 its axe.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 0.004, 1.0);
        // A wall of old pillars, some of them broken, and bowls of fire between them.
        float r = length(p.xz * vec2(0.62, 1.0)), a = atan(p.z, p.x * 0.62);
        if (r > 5.6) {
            float w = 6.2831853 / 18.0, id = floor(a / w + 0.5), b = (id) * w;
            vec2 at = vec2(cos(b) / 0.62, sin(b)) * 7.6;
            vec3 q = p - vec3(at.x, 0.0, at.y);
            float h = hash11(id + 40.0);
            if (mod(id, 3.0) == 0.0) {
                near(hit, can(q - vec3(0.0, 0.5, 0.0), 0.26 + 0.12 * abs(q.y - 0.5), 0.5, 0.04), 2.0);
                near(hit, max(length(q - vec3(0.0, 1.45, 0.0)) - 0.62, q.y - 1.35), 4.0);
                vec3 fire = q - vec3(0.06 * sin(u_camera.w * 8.0 + id + q.y * 6.0), 1.45, 0.05 * cos(u_camera.w * 7.0 + q.y * 7.0));
                near(hit, blend(egg(fire, vec3(0.42, 0.20, 0.42)), egg(fire - vec3(0.0, 0.34, 0.0), vec3(0.24, 0.52 + 0.07 * sin(u_camera.w * 9.0 + id), 0.24)), 0.2) * 0.75, 3.0);
            } else {
                float tall = h > 0.45 ? 2.9 : 0.9 + h;
                near(hit, box(q - vec3(0.0, 0.18, 0.0), vec3(0.62, 0.20, 0.62), 0.05), 2.0);
                near(hit, max(can(q - vec3(0.0, tall * 0.5, 0.0), 0.42, tall * 0.5, 0.05) + 0.03 * abs(sin(atan(q.z, q.x) * 6.0)), q.y - tall + 0.35 * vnoise(q.xz * 4.0) * step(h, 0.45)) * 0.85, 2.0);
                if (h > 0.45) near(hit, box(q - vec3(0.0, 2.95, 0.0), vec3(0.62, 0.16, 0.62), 0.05), 2.0);
            }
            near(hit, max(8.7 - r, 0.0) * 0.6 + max(p.y - 1.1 - 0.5 * vnoise(p.xz * 1.5), 0.0) * 0.6, 5.0);
        }
        // The hero: hood, shield on the left arm, sword in the right.
        spare = 1;
        vec3 q = p - vec3(u_hero.x, 0.0, u_hero.y);
        q.xz = turn(u_hero.z) * q.xz;
        float d = length(q - vec3(0.4, 0.95, 0.0)) - 1.6;
        if (d < 0.4) {
            person(hit, q, u_hero.w, u_state.y, true, 10.0);
            vec3 b = q - vec3(0.34, 1.10, 0.27);
            b.xz = turn(-0.35) * b.xz;
            near(hit, max(egg(b * vec3(1.0, 1.0, 1.0), vec3(0.09, 0.40, 0.29)), -b.x - 0.02), 22.0);
            near(hit, max(abs(length(b.yz * vec2(0.72, 1.0)) - 0.275) - 0.02, abs(b.x - 0.01) - 0.035), 21.0);
            float cut = max(u_state.x, 0.0), going = step(0.0, u_state.x), sweep = mix(0.55, 1.25 - 2.6 * smoothstep(0.0, 0.8, cut), going);
            vec3 hand = vec3(0.06 + 0.42 * cos(sweep), 1.02 + 0.12 * going, -0.10 - 0.42 * sin(sweep));
            vec3 along = normalize(vec3(cos(sweep), mix(0.75, 0.12, going), -sin(sweep)));
            near(hit, min(limb(q, vec3(0.0, 1.38, -0.19), mix(vec3(0.0, 1.38, -0.19), hand, 0.5) - vec3(0.08, 0.08, 0.05), 0.075, 0.06), limb(q, mix(vec3(0.0, 1.38, -0.19), hand, 0.5) - vec3(0.08, 0.08, 0.05), hand, 0.06, 0.05)), 23.0);
            near(hit, limb(q, hand - along * 0.13, hand + along * 0.10, 0.028, 0.028), 12.0);
            vec3 side = normalize(cross(along, vec3(0.0, 1.0, 0.0)));
            near(hit, limb(q, hand + along * 0.12 - side * 0.15, hand + along * 0.12 + side * 0.15, 0.03, 0.03), 21.0);
            vec3 l = q - hand - along * 0.12;
            float s = clamp(dot(l, along), 0.0, 0.95);
            vec3 off = l - along * s;
            near(hit, max(abs(dot(off, side)) - 0.055 * (1.0 - 0.75 * smoothstep(0.7, 0.95, s)), length(off - side * dot(off, side)) - 0.014) * 0.9 + 0.0, 20.0);
        } else near(hit, d, 10.0);
        // The enemy: a head taller, in black plate, with horns and an axe.
        spare = 2;
        q = p - vec3(u_foe.x, 0.06 * sin(u_camera.w * 2.4), u_foe.y);
        q.xz = turn(u_foe.z) * q.xz;
        d = length(q - vec3(0.0, 1.35, 0.0)) - 2.0;
        if (d < 0.4) {
            float before = hit.x;
            person(hit, q / 1.32, u_camera.w * 2.2, 0.35, false, 30.0);
            if (hit.x < before) hit.x *= 1.0;
            vec3 m = vec3(q.x, q.y, abs(q.z));
            near(hit, blend(egg(q - vec3(0.06, 1.62, 0.0), vec3(0.32, 0.36, 0.38)), egg(q - vec3(0.02, 1.15, 0.0), vec3(0.24, 0.26, 0.28)), 0.06), 40.0);
            near(hit, max(egg(m - vec3(0.0, 1.88, 0.42), vec3(0.28, 0.24, 0.26)), 1.80 - q.y), 40.0);
            near(hit, limb(m, vec3(0.0, 2.02, 0.48), vec3(-0.04, 2.34, 0.62), 0.05, 0.005), 41.0);
            near(hit, blend(egg(q - vec3(0.07, 2.18, 0.0), vec3(0.20, 0.22, 0.18)), limb(q, vec3(0.20, 2.12, 0.0), vec3(0.24, 1.98, 0.0), 0.08, 0.05), 0.04), 40.0);
            near(hit, min(limb(m, vec3(0.04, 2.27, 0.14), vec3(0.02, 2.40, 0.40), 0.075, 0.055), limb(m, vec3(0.02, 2.40, 0.40), vec3(0.16, 2.72, 0.46), 0.055, 0.008)), 41.0);
            near(hit, length(m - vec3(0.245, 2.19, 0.075)) - 0.036, 42.0);
            near(hit, min(limb(m, vec3(0.0, 1.80, 0.40), vec3(0.10, 1.42, 0.56), 0.12, 0.10), limb(m, vec3(0.10, 1.42, 0.56), vec3(0.46, 1.32, 0.42), 0.13, 0.09)), 40.0);
            vec3 b = q - vec3(0.48, 1.32, -0.42);
            near(hit, limb(b, vec3(0.0, -1.0, -0.05), vec3(0.0, 1.15, 0.05), 0.035, 0.035), 32.0);
            b.y -= 0.92;
            near(hit, max(max(abs(b.z) - 0.055 + 0.09 * abs(b.x) * 0.5, length(b.xy - vec2(0.02, 0.0)) - 0.52), -min(length(b.xy - vec2(0.03, 0.52)) - 0.36, length(b.xy - vec2(0.03, -0.52)) - 0.36)), 43.0);
        } else near(hit, d, 30.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 slabs(vec2 p, out float shiny) {
        float r = length(p * vec2(0.62, 1.0)), a = atan(p.y, p.x * 0.62);
        // Rings of paving stones round a gold sun.
        float ring = floor(r / 0.95), count = max(floor(ring * 6.0 + 4.0), 4.0), k = a / 6.2831853 * count + 0.5 * mod(ring, 2.0);
        vec2 f = vec2(abs(fract(k) - 0.5) * 6.2831853 / count * r * 1.2, abs(fract(r / 0.95) - 0.5) * 0.95);
        vec2 e = vec2(0.5 * 6.2831853 / count * r * 1.2, 0.475) - f;
        float h = hash21(vec2(floor(k), ring)), seam = smoothstep(0.015, 0.05, min(e.x, e.y));
        vec3 c = mix(vec3(0.30, 0.25, 0.27), vec3(0.50, 0.42, 0.38), h) * (0.65 + 0.6 * fbm(p * 2.2));
        c = mix(vec3(0.07, 0.06, 0.08), c, seam);
        shiny = 0.12;
        float moss = smoothstep(0.52, 0.70, fbm(p * 0.9 + 4.0) + 0.16 * (1.0 - seam) + 0.10 * smoothstep(4.0, 7.0, r));
        c = mix(c, vec3(0.13, 0.20, 0.07), moss * 0.85);
        float s = abs(fract(a / 6.2831853 * 16.0) - 0.5) * 2.0, gold = smoothstep(0.04, 0.0, abs(r - mix(1.0, 1.75, s)));
        gold = max(gold, max(smoothstep(0.05, 0.02, abs(r - 0.8)), smoothstep(0.05, 0.02, abs(r - 1.95))));
        gold = max(gold, smoothstep(0.05, 0.02, abs(r - 5.35)) * step(0.2, fract(a * 9.0)));
        gold *= 0.55 + 0.45 * vnoise(p * 6.0);
        shiny = mix(shiny, 1.0, gold);
        return mix(c, vec3(0.86, 0.56, 0.20), gold * (1.0 - 0.7 * moss));
    }
    void main() {
        vec3 floor_at = vec3((uv.x - 0.5) * 16.0 / u_camera.z + u_camera.x, 0.0, (0.5 - uv.y) * 10.0 / u_camera.z + u_camera.y);
        vec3 o = vec3(u_camera.x, 0.0, u_camera.y) + vec3(0.0, 11.5, -8.5) / u_camera.z, d = normalize(floor_at - o);
        vec2 hit = march(o, d, 7.0 / u_camera.z, 34.0 / u_camera.z, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), col, paint = vec3(0.5), glow = vec3(0.0);
        float shiny = 0.1, kind = hit.y, rough = 0.45;
        if (kind < 0.5) { color = vec4(0.05, 0.03, 0.06, 1.0); return; }
        if (kind < 1.5) paint = slabs(p.xz, shiny);
        else if (kind < 2.5) paint = mix(vec3(0.42, 0.34, 0.32), vec3(0.62, 0.52, 0.44), fbm(p.xz * 2.0 + p.y * 3.0)) * mix(1.0, 0.7, smoothstep(0.6, 0.0, p.y));
        else if (kind < 3.5) glow = mix(vec3(2.4, 0.30, 0.02), vec3(4.2, 1.5, 0.16), pow(max(dot(n, -d), 0.0), 3.0));
        else if (kind < 4.5) { paint = vec3(0.12, 0.10, 0.11); shiny = 0.6; }
        else if (kind < 5.5) paint = mix(vec3(0.16, 0.13, 0.14), vec3(0.10, 0.15, 0.06), vnoise(p.xz * 3.0));
        else if (kind < 9.5) paint = vec3(0.3);
        else if (kind < 19.5) {
            float k = kind - 10.0;
            paint = k < 0.5 ? vec3(0.55, 0.58, 0.64) : k < 1.5 ? vec3(0.88, 0.60, 0.44) : k < 2.5 ? vec3(0.26, 0.13, 0.06) : k < 3.5 ? vec3(0.30, 0.31, 0.36) : vec3(0.72, 0.045, 0.05);
            shiny = k < 0.5 ? 0.8 : 0.08;
        }
        else if (kind < 20.5) { paint = vec3(0.82, 0.88, 0.96); shiny = 1.6; rough = 0.2; glow = vec3(0.20, 0.32, 0.45) * step(0.0, u_state.x); }
        else if (kind < 21.5) { paint = vec3(0.95, 0.66, 0.24); shiny = 1.2; rough = 0.3; }
        else if (kind < 22.5) {
            vec3 q = p - vec3(u_hero.x, 1.10, u_hero.y);
            q.xz = turn(u_hero.z) * q.xz;
            paint = abs(q.y) < 0.045 || abs(q.z - 0.27) < 0.045 ? vec3(0.95, 0.72, 0.30) : vec3(0.05, 0.16, 0.46);
            shiny = 0.6;
        }
        else if (kind < 23.5) { paint = vec3(0.55, 0.58, 0.64); shiny = 0.8; }
        else if (kind < 39.5) { float k = kind - 30.0; paint = k > 2.5 ? vec3(0.13, 0.10, 0.15) : vec3(0.16, 0.10, 0.10); shiny = 0.2; }
        else if (kind < 40.5) { paint = mix(vec3(0.10, 0.075, 0.13), vec3(0.34, 0.12, 0.10), smoothstep(0.62, 0.72, vnoise(p.xz * 9.0 + p.y * 8.0))); shiny = 1.0; rough = 0.33; }
        else if (kind < 41.5) paint = vec3(0.86, 0.74, 0.55) * clamp(0.35 + (p.y - 1.8), 0.4, 1.0);
        else if (kind < 42.5) glow = vec3(6.0, 1.1, 0.05);
        else { paint = vec3(0.45, 0.46, 0.52); shiny = 1.2; rough = 0.28; }

        float ao = corners(p, n, 0.10);
        vec3 sun = normalize(vec3(-0.62, 0.52, 0.42));
        float open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.012, sun, 7.0, 12.0) : 0.0);
        vec3 lit = vec3(1.0, 0.56, 0.30) * 1.35 * max(dot(n, sun), 0.0) * open + vec3(0.10, 0.10, 0.22) * ao * (0.7 + 0.3 * n.y);
        lit += vec3(0.20, 0.20, 0.34) * 0.7 * max(dot(n, normalize(vec3(0.3, 0.35, -0.85))), 0.0) * ao;
        for (int i = 0; i < 6; i++) {
            float b = float(i) * 1.0471976;
            vec3 way = vec3(cos(b) * 12.26, 1.9, sin(b) * 7.6) - p;
            float far = dot(way, way);
            lit += vec3(1.0, 0.34, 0.07) * 4.5 * ao * (0.25 + 0.75 * max(dot(n, normalize(way)), 0.0)) / (1.0 + far) * (1.0 + 0.12 * sin(u_camera.w * 11.0 + b * 5.0));
        }
        col = paint * lit + glow + shiny * mix(vec3(0.4), paint, 0.7) * (vec3(1.0, 0.62, 0.36) * shine(n, -d, sun, rough) * open * 2.2 + vec3(0.30, 0.26, 0.40) * smoothstep(0.0, 1.0, reflect(d, n).y) * ao * 0.6);
        if (kind > 29.5) {
            col += vec3(0.55, 0.22, 0.60) * 0.55 * pow(1.0 - max(dot(n, -d), 0.0), 2.5);
            col = mix(col, vec3(3.0, 2.6, 1.9), u_foe.w);
        }
        // While locked, "sideways" follows the gold dashes and "forward" follows the straight line.
        if (kind < 1.5 && u_state.z > 0.5) {
            vec2 off = p.xz - u_foe.xy, way = u_hero.xy - u_foe.xy;
            float r = length(off), a = atan(off.y, off.x);
            float dash = smoothstep(0.045, 0.02, abs(r - u_state.w)) * step(0.35, fract(a * 40.0 / 6.2831853));
            float s = clamp(dot(off, way) / dot(way, way), 0.0, 1.0);
            dash = max(dash, 0.7 * smoothstep(0.035, 0.012, length(off - way * s)) * step(0.3, fract(s * u_state.w * 3.0)));
            col += vec3(1.3, 0.72, 0.12) * dash;
        }
        col = film(vivid(col, 1.10));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.75 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_hero: float4, u_foe: float4, u_camera: float4, u_state: float4 }
var effect = gfx::Pipeline { 0 };
let LIFT = 9.0;        // look a little past the feet, so that heads stay in the picture
var was_x = 0.0;
var was_y = 0.0;
var pace = 0.0;

// Where a point `h` metres above the map shows up on the stage.
fn on_stage(x: f64, y: f64, h: f64) -> sculpt::Spot {
    let z = hero.zoom * 1.0;
    return sculpt::lifted(11.5, -8.5, 80 + (x - hero.cam_x) * z, 50 + (y - hero.cam_y + LIFT) * z, h * z);
}

fn reticle(x: f64, y: f64, t: f64) {
    let s = on_stage(x, y, 1.6);
    let k = hero.zoom * 1.0;
    save();
    translate(s.x, s.y);
    rotate(t*0.65);
    for i in 4 {
        rotate(PI/2);
        let r = 12*k + 1.5*sin(t*5);
        tri(r-1,0,r+6,-4,r+6,4,"#251531");
        tri(r+0.2,0,r+5,-2.8,r+5,2.8,"#ffde48");
    }
    restore();
    if hero.flash>0 {
        let p=1-hero.flash/0.22;
        additive(true);
        radial_glow(s.x, s.y, 9*(1-p), "rgba(255,220,140,0.9)", "rgba(255,120,30,0)");
        additive(false);
        for i in 12 {
            let a=i*2.4;
            let d=5+p*(10+i);
            line_w(s.x+cos(a)*d,s.y+sin(a)*d,s.x+cos(a)*(d+7-7*p),s.y+sin(a)*(d+7-7*p),"#ffeb89",1.0);
        }
    }
}

// The arc that the sword leaves in the air.
fn slash() {
    if hero.swing < 0 { return; }
    let k = clamp(hero.swing / SWING, 0, 1);
    let head = 1.25 - 2.6*min(k/0.8, 1.0);
    additive(true);
    for i in 12 {
        let a = hero.face + min(1.25, head + i*0.09);
        let b = hero.face + min(1.25, head + (i + 1)*0.09);
        let p0 = on_stage(hero.x + cos(a)*15, hero.y + sin(a)*15, 1.15);
        let p1 = on_stage(hero.x + cos(b)*15, hero.y + sin(b)*15, 1.15);
        let q0 = on_stage(hero.x + cos(a)*(8 + i*0.4), hero.y + sin(a)*(8 + i*0.4), 1.15);
        let q1 = on_stage(hero.x + cos(b)*(8.4 + i*0.4), hero.y + sin(b)*(8.4 + i*0.4), 1.15);
        opacity((1 - i/12.0)*0.8*(1 - k*k));
        quad(p0.x, p0.y, p1.x, p1.y, q1.x, q1.y, q0.x, q0.y, "#bfe6ff");
    }
    opacity(1);
    additive(false);
}

export "lock-on-targeting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(ARENA); }
    locked = toggle("lock");
    framing = toggle("frame");
    let steps, reset = advance(time, dt, LOOP);
    if reset { hero = Hero {}; hero.cam_x = hero.x; hero.cam_y = hero.y; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);

    if steps > 0 && !reset { pace += (clamp(hypot(hero.x - was_x, hero.y - was_y) / (steps*STEP) / SPEED, 0, 1) - pace)*0.3; }
    was_x = hero.x;
    was_y = hero.y;
    fill_screen_smooth(effect, Numbers {
        float4 { (hero.x*0.1) as f32, (0 - hero.y*0.1) as f32, (0 - hero.face) as f32, (hero.stride*0.5) as f32 },
        float4 { (ex*0.1) as f32, (0 - ey*0.1) as f32, (0 - atan2(hero.y - ey, hero.x - ex)) as f32, clamp((hero.flash - 0.10)*8, 0, 1) as f32 },
        float4 { (hero.cam_x*0.1) as f32, (0 - (hero.cam_y - LIFT)*0.1) as f32, (hero.zoom*1.0) as f32, t as f32 },
        float4 { if hero.swing < 0 { -1.0 } else { (hero.swing/SWING) as f32 }, (pace*0.9) as f32, if locked { 1.0 } else { 0.0 }, (hypot(hero.x - ex, hero.y - ey)*0.1) as f32 },
    });
    slash();
    if locked { reticle(ex,ey,t); }

    let bar_h = 5.0 * hero.bars;
    if bar_h > 0.2 {
        rect(0, 0, 160, bar_h, "#040406");
        rect(0, 100 - bar_h, 160, bar_h, "#040406");
        opacity(0.55 * hero.bars);
        rect(0, bar_h - 0.5, 160, 0.5, "#d8af46");
        rect(0, 100 - bar_h, 160, 0.5, "#d8af46");
        opacity(1);
    }

    // Crisp HD HUD pills positioned cleanly just below the letterbox bar.
    let hud_y = 3.0 + bar_h * 0.9;
    let mode_w = if locked { 42.0 } else { 36.0 };
    round_rect(3.5, hud_y, mode_w, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(3.7, hud_y + 0.2, mode_w - 0.4, 8.2, if locked { "rgba(255,212,71,0.65)" } else { "rgba(180,192,220,0.35)" });
    if locked {
        // Mini golden Z-target triangle emblem.
        tri(8.8, hud_y + 2.4, 11.4, hud_y + 6.2, 6.2, hud_y + 6.2, "#ffd43b");
        label("LOCKED", 14.0, hud_y + 2.3, "#ffe066", 4.1, 0);
    } else {
        label("FREE CAM", 21.5, hud_y + 2.3, "#cfd6ec", 3.9, 1);
    }

    round_rect(118.5, hud_y, 38.0, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(118.7, hud_y + 0.2, 37.6, 8.2, if hero.flash > 0 { "#ffe066" } else { "rgba(180,192,220,0.35)" });
    label("HITS", 122.5, hud_y + 2.4, "#b8c2dc", 3.9, 0);
    label_number(hero.hits, 0, 152.5, hud_y + 2.0, if hero.flash > 0 { "#ffe066" } else { "#ffffff" }, 4.6, 2);
}
