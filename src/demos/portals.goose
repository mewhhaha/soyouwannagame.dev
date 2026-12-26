namespace portals_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Two linked openings in a lab. The ball moves on the front plane.
let FLOOR = 84.0;       // top of the floor; orange portal B lies in it, facing up
let WALL = 12.0;        // right face of the left wall; blue portal A lies in it, facing right
let HW = 15.0;          // half the portal opening
let DEP = 15.0;         // how deep the oval window reaches into the wall behind a portal
let R = 4.5;            // energy sphere radius
let GRAVITY = 300.0;
let LOOP = 4.2;
let RIGHT = 148.0;

// Rotation that carries the way into A (-x) onto the way out of B (-y).
let TURN = atan2(-1.0, 0.0) - atan2(0.0, -1.0);
let C = cos(TURN);
let S = sin(TURN);

let PORTALS_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_portals;   // ay, bx, time, ball_alpha
        vec4 u_ball;      // ball_x, ball_y, ball_vx, ball_vy
        vec4 u_opts;      // window_on, straddle_on
    };
    const vec3 EYE = vec3(10.2, 6.9, -9.6);
    const vec2 OVAL = vec2(1.5, 0.98);     // half the size of an opening, in metres
    const vec3 BLUE = vec3(0.10, 0.52, 1.0), AMBER = vec3(1.0, 0.42, 0.06);
    """, sculpt::TOOLS, """
    vec3 at_a, at_b;       // the middle of each portal: a on the left wall, b in the floor

    // What carries one portal onto the other also carries positions, directions and speeds: a quarter turn.
    vec3 into_b(vec3 v) { return vec3(-v.y, v.x, v.z); }   // go into b, come out of a
    vec3 into_a(vec3 v) { return vec3(v.y, -v.x, v.z); }   // go into a, come out of b

    // 1 panels, 2 dark panels, 3 floor, 4 lamp, 5 frosted window, 6 black trim, 7 cube body, 8 cube corners,
    // 9 cube light, 10 blue rim, 11 amber rim, 12 the ball, 13 red button, 14 leaves, 15 metal.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        // The room: floor, left wall, back wall, ceiling, right wall. Panels stand out a little between their grooves.
        vec2 tile;
        tile = abs(fract(vec2(p.x - 1.2, p.z) / 1.75) - 0.5);
        near(hit, p.y + 0.03 * smoothstep(0.482, 0.492, max(tile.x, tile.y)), 3.0);
        tile = abs(fract(vec2(p.y, p.z) / 1.95) - 0.5);
        near(hit, p.x - 1.2 + 0.04 * smoothstep(0.482, 0.492, max(tile.x, tile.y)), 1.0);
        vec2 wall = vec2(p.x - 1.2, p.y) / 1.95, id = floor(wall);
        tile = abs(fract(wall) - 0.5);
        float h = hash21(id + 3.0);
        float back = 3.5 - p.z + 0.05 * smoothstep(0.482, 0.492, max(tile.x, tile.y));
        // One panel hangs open on its arm, as if the wall could move.
        vec3 q = p - vec3(11.92, 4.87, 3.5);
        float hole = box(q, vec3(0.95, 0.95, 0.5), 0.02);
        back = max(back, -hole);
        near(hit, back, h > 0.72 ? 2.0 : 1.0);
        near(hit, box(q - vec3(0.0, 0.0, 1.2), vec3(1.1, 1.1, 0.1), 0.0), 6.0);
        q -= vec3(0.0, 0.85, -0.05);
        q.yz = turn(-0.62) * q.yz;
        near(hit, box(q + vec3(0.0, 0.93, 0.0), vec3(0.92, 0.92, 0.05), 0.02), 1.0);
        near(hit, limb(q, vec3(0.0, -0.9, 0.1), vec3(0.0, -0.4, 1.3), 0.09, 0.09), 15.0);
        // An observation window with light behind it.
        q = p - vec3(7.05, 4.87, 3.5);
        near(hit, max(box(q, vec3(1.75, 0.86, 0.14), 0.04), -box(q, vec3(1.6, 0.7, 0.4), 0.02)), 6.0);
        near(hit, box(q - vec3(0.0, 0.0, -0.02), vec3(1.6, 0.7, 0.04), 0.0), 5.0);
        near(hit, min(box(vec3(abs(q.x) - 0.55, q.yz), vec3(0.035, 0.7, 0.1), 0.01), 1e5), 6.0);
        near(hit, 7.8 - p.y, 1.0);
        near(hit, 15.9 - p.x, 1.0);
        q = vec3(mod(p.x - 1.2, 3.9) - 1.95, p.y - 7.76, p.z - 0.6);
        near(hit, box(q, vec3(1.35, 0.05, 0.5), 0.02), 4.0);
        // Skirting, and a cube on the floor.
        near(hit, box(p - vec3(8.5, 0.12, 3.45), vec3(7.4, 0.12, 0.08), 0.02), 6.0);
        q = p - vec3(4.6, 0.62, 2.25);
        q.xz = turn(0.42) * q.xz;
        vec3 a = abs(q);
        near(hit, box(q, vec3(0.50), 0.05), 7.0);
        near(hit, box(a - vec3(0.46), vec3(0.17), 0.06), 8.0);
        vec3 m = a.x > a.y && a.x > a.z ? a.yzx : a.y > a.z ? a.xzy : a;
        near(hit, max(abs(length(m.xy) - 0.24) - 0.045, m.z - 0.53), 9.0);
        // A big red button.
        q = p - vec3(13.9, 0.0, 2.0);
        near(hit, can(q - vec3(0.0, 0.07, 0.0), 0.95, 0.09, 0.05), 15.0);
        near(hit, can(q - vec3(0.0, 0.2, 0.0), 0.66, 0.10, 0.08), 13.0);
        // Nature is getting in.
        q = p - vec3(15.3, 7.0, 3.0);
        float d = blend(egg(q, vec3(0.9, 1.0, 0.7)), egg(q + vec3(-0.1, 1.5, -0.2), vec3(0.4, 1.3, 0.35)), 0.4);
        if (d < 0.4) d += 0.13 * sin(p.x * 9.0) * sin(p.y * 8.0 + 1.0) * sin(p.z * 10.0) + 0.06 * sin(p.x * 21.0) * sin(p.y * 23.0) * sin(p.z * 19.0);
        near(hit, d * 0.6, 14.0);
        // The glowing rims.
        float t = u_portals.z;
        q = (p - at_a).yzx;
        float r = length(q.xy / OVAL), lick = 0.035 * sin(atan(q.y, q.x) * 5.0 + t * 3.0) + 0.02 * sin(atan(q.y, q.x) * 11.0 - t * 5.0);
        near(hit, (length(vec2((r - 1.03) * OVAL.y, q.z)) - 0.055 - lick * 0.6) * 0.7, 10.0);
        q = (p - at_b).xzy;
        r = length(q.xy / OVAL);
        lick = 0.035 * sin(atan(q.y, q.x) * 5.0 - t * 3.0) + 0.02 * sin(atan(q.y, q.x) * 11.0 + t * 5.0);
        near(hit, (length(vec2((r - 1.03) * OVAL.y, q.z)) - 0.055 - lick * 0.6) * 0.7, 11.0);
        // The ball. While it is halfway through, it is in both places at once.
        if (u_portals.w > 0.02) {
            vec3 ball = vec3(u_ball.x * 0.1, 8.4 - u_ball.y * 0.1, 0.0);
            float size = 0.45 * u_portals.w;
            near(hit, length(p - ball) - size, 12.0);
            if (u_opts.y > 0.5) {
                near(hit, length(p - at_a - into_b(ball - at_b)) - size, 12.0);
                near(hit, length(p - at_b - into_a(ball - at_a)) - size, 12.0);
            }
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p) {
        float grime = fbm(vec2(p.x + p.z * 1.4, p.y + p.z * 0.6) * 1.3);
        if (kind < 1.5) return vec3(0.68, 0.70, 0.71) * (0.72 + 0.45 * grime);
        if (kind < 2.5) return vec3(0.10, 0.12, 0.14) * (0.7 + 0.6 * grime);
        if (kind < 3.5) return vec3(0.42, 0.44, 0.46) * (0.62 + 0.6 * fbm(p.xz * 1.6));
        if (kind < 6.5) return vec3(0.045, 0.05, 0.06);
        if (kind < 7.5) return vec3(0.42, 0.45, 0.48);
        if (kind < 8.5) return vec3(0.74, 0.76, 0.78);
        if (kind < 12.5) return vec3(0.80, 0.80, 0.82);
        if (kind < 13.5) return vec3(0.85, 0.04, 0.03);
        if (kind < 14.5) return mix(vec3(0.05, 0.16, 0.03), vec3(0.26, 0.42, 0.08), vnoise(p.xy * 9.0 + p.z * 5.0));
        return vec3(0.16, 0.17, 0.19);
    }

    vec3 light_up(vec3 p, vec3 d, float kind, float far) {
        float t = u_portals.z;
        if (kind > 3.5 && kind < 4.5) return vec3(4.2, 4.4, 4.5);
        if (kind > 4.5 && kind < 5.5) return vec3(0.75, 1.05, 1.15) * (0.75 + 0.5 * smoothstep(3.9, 5.6, p.y)) * (0.9 + 0.2 * vnoise(p.xy * vec2(1.4, 0.5)));
        if (kind > 8.5 && kind < 9.5) return vec3(0.35, 1.5, 2.2);
        if (kind > 9.5 && kind < 10.5) return vec3(0.04, 0.75, 3.4);
        if (kind > 10.5 && kind < 11.5) return vec3(3.4, 0.62, 0.03);
        vec3 n = facing(p, 0.004);
        vec3 paint = paint_of(kind, p);
        float ao = corners(p, n, 0.12);
        vec3 lamp = vec3(8.2, 7.5, 0.4) - p;
        float away = length(lamp);
        lamp /= away;
        float open = shadow(p + n * 0.02, lamp, away - 0.4, 4.0);
        vec3 lit = vec3(1.0, 0.97, 0.90) * 30.0 * open * max(dot(n, lamp), 0.0) / (6.0 + away * away);
        lit += vec3(0.20, 0.235, 0.27) * ao * (0.75 + 0.25 * n.y);
        // Each portal lights whatever is near it in its own colour.
        vec3 way = at_a + vec3(0.35, 0.0, 0.0) - p;
        lit += BLUE * 4.2 * ao * (0.35 + 0.65 * max(dot(n, normalize(way)), 0.0)) / (0.35 + dot(way, way));
        way = at_b + vec3(0.0, 0.35, 0.0) - p;
        lit += AMBER * 4.2 * ao * (0.35 + 0.65 * max(dot(n, normalize(way)), 0.0)) / (0.35 + dot(way, way));
        vec3 col = paint * lit;
        if (kind > 11.5 && kind < 12.5) {
            // A polished ball with a glowing band: easy to follow, and it shows which way it turns.
            vec3 back = reflect(d, n);
            col = mix(vec3(0.10, 0.12, 0.14), vec3(1.5), smoothstep(0.35, 0.95, back.y)) * vec3(1.0, 0.75, 0.35) + BLUE * 1.4 * smoothstep(0.5, 1.0, -back.x) + AMBER * 1.6 * smoothstep(0.5, 1.0, -back.y) + 0.12;
            vec3 local = n;
            local.xy = turn(t * 2.0) * local.xy;
            col = mix(col, vec3(2.6, 1.7, 0.5), smoothstep(0.17, 0.12, abs(local.x + 0.25 * local.z)));
        } else {
            float fres = (kind < 3.5 && kind > 2.5 ? 0.35 : 0.14) * pow(1.0 - max(dot(n, -d), 0.0), 4.0);
            col += fres * vec3(0.8, 0.9, 1.0) + vec3(0.9) * shine(n, -d, lamp, 0.35) * 0.16 * open;
        }
        return mix(col, vec3(0.42, 0.50, 0.55), 1.0 - exp(-0.006 * far));
    }

    // Closed: the surface of a portal that leads nowhere yet.
    vec3 swirl(vec2 q, vec3 tint) {
        float r = length(q), a = atan(q.y, q.x) + 2.2 * r - u_portals.z * 1.1;
        float v = 0.5 + 0.5 * sin(a * 3.0 + 4.0 * vnoise(q * 3.0 + u_portals.z * 0.4));
        return tint * (0.25 + 0.9 * v * r + 1.8 * pow(r, 6.0));
    }

    void main() {
        at_a = vec3(1.2, 8.4 - u_portals.x * 0.1, 0.0);
        at_b = vec3(u_portals.y * 0.1, 0.0, 0.0);
        // The ball moves in the plane z = 0, and that plane is the picture: ten stage units to a metre.
        vec3 o = EYE, d = normalize(vec3(uv.x * 16.0, 8.4 - uv.y * 10.0, 0.0) - EYE);
        vec3 col = vec3(0.0), haze = vec3(0.0);
        float gone = 0.0, start = 5.0;
        for (int hop = 0; hop < 5; hop++) {
            // Does this ray go through one of the openings?
            float ta = d.x < 0.0 ? (at_a.x - o.x) / d.x : 1e5, tb = d.y < 0.0 ? (at_b.y - o.y) / d.y : 1e5;
            vec2 qa = (o + d * ta - at_a).yz / OVAL, qb = (o + d * tb - at_b).xz / OVAL;
            if (ta < 0.01 || dot(qa, qa) > 1.0) ta = 1e5;
            if (tb < 0.01 || dot(qb, qb) > 1.0) tb = 1e5;
            float door = min(ta, tb);
            vec2 hit = march(o, d, hop == 0 ? start : 0.02, min(door, 40.0), 90);
            if (hit.y > 0.5 && hit.x < door - 0.03 || door > 1e4) {
                gone += hit.x;
                col = light_up(o + d * hit.x, d, hit.y, gone);
                break;
            }
            gone += door;
            bool blue = ta < tb;
            vec2 q = blue ? qa : qb;
            vec3 tint = blue ? BLUE : AMBER;
            if (u_opts.x < 0.5 || hop == 4) { col = swirl(q, tint); break; }
            haze += tint * (0.03 + 0.75 * pow(length(q), 14.0));
            // Carry the ray through and go on looking from the other side.
            vec3 p = o + d * door;
            if (blue) { o = at_b + into_a(p - at_a); d = into_a(d); }
            else { o = at_a + into_b(p - at_b); d = into_b(d); }
        }
        col = film(vivid((col + haze) * 0.95, 1.15));
        vec2 v = uv - 0.5;
        col *= 1.0 - 0.55 * dot(v, v);
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers {
    u_portals: float4,
    u_ball: float4,
    u_opts: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

struct Ball { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0 }
struct World { ball: Ball = Ball {}, ay: f64 = 60, bx: f64 = 118 }
var w = World {};

fn spawn() { w.ball = Ball { w.bx, 3.0, 0.0, 0.0 }; }

fn a_to_b(x: f64, y: f64) -> f64, f64 {
    let dx = x - WALL;
    let dy = y - w.ay;
    return w.bx + dx * C - dy * S, FLOOR + dx * S + dy * C;
}

fn b_to_a(x: f64, y: f64) -> f64, f64 {
    let dx = x - w.bx;
    let dy = y - FLOOR;
    return WALL + dx * C + dy * S, w.ay - dx * S + dy * C;
}

fn step(keep: bool) {
    var b .= w.ball;
    b.vy += GRAVITY * STEP;
    b.x += b.vx * STEP;
    b.y += b.vy * STEP;

    // Into B (floor): teleport seamlessly out of A (left wall) with rotated momentum.
    if b.y > FLOOR && b.y < FLOOR + 8 && abs(b.x - w.bx) < HW && b.vy > 0 {
        let x, y = b_to_a(b.x, b.y);
        let vx = b.vx * C + b.vy * S;
        let vy = -b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    } else if b.x < WALL && b.x > WALL - 8 && abs(b.y - w.ay) < HW && b.vx < 0 {
        let x, y = a_to_b(b.x, b.y);
        let vx = b.vx * C - b.vy * S;
        let vy = b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    }

    // Chamber walls & floor (portals punch clean openings through them).
    if b.y > FLOOR - R && abs(b.x - w.bx) >= HW {
        b.y = FLOOR - R;
        if b.vy > 0 { b.vy = -b.vy * 0.55; }
        b.vx *= 0.8;
        if abs(b.vy) < 12 { b.vy = 0; }
    }
    if b.x < WALL + R && abs(b.y - w.ay) >= HW && b.x > WALL - 2 {
        b.x = WALL + R;
        if b.vx < 0 { b.vx = -b.vx * 0.6; }
    }
    if b.x > RIGHT {
        b.x = RIGHT;
        b.vx = -abs(b.vx) * 0.6;
    }
    if b.y < 6 + R && b.y > 3 && b.vy < 0 && abs(b.x - w.bx) >= 6 {
        b.y = 6 + R;
        b.vy = abs(b.vy) * 0.5;
    }
}

export "portals" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(PORTALS_FS);
        built = true;
    }

    let window_on = toggle("window");
    let straddle_on = toggle("straddle");
    let keep = toggle("keep");

    let steps, reset = advance(time, dt, LOOP);
    if reset { w.ball = Ball {}; spawn(); }

    let ty = if hover { clamp(py, 32.0, 66.0) } else { 60.0 };
    let tx = if hover { clamp(px, 50.0, 138.0) } else { 118.0 };
    for i in steps {
        tick(Input {});
        w.ay = approach(w.ay, ty, 120.0 * STEP);
        w.bx = approach(w.bx, tx, 120.0 * STEP);
        step(keep);
    }

    let t = sim_time();
    let alpha = min(1.0, t / 0.15) * clamp((LOOP - t) / 0.3, 0.0, 1.0);
    let b = w.ball;

    let pack = Numbers {
        float4 { w.ay as f32, w.bx as f32, time as f32, alpha as f32 },
        float4 { b.x as f32, b.y as f32, b.vx as f32, b.vy as f32 },
        float4 { if window_on { 1.0 } else { 0.0 }, if straddle_on { 1.0 } else { 0.0 }, 0.0, 0.0 },
    };

    fill_screen_smooth(effect, pack);

    // Crisp velocity vector arrow so incoming vs outgoing momentum is easy to compare.
    if alpha > 0.5 {
        let vx = b.vx * 0.08;
        let vy = b.vy * 0.08;
        let spd = hypot(vx, vy);
        if spd > 1.5 {
            let ex = b.x + vx;
            let ey = b.y + vy;
            line_w(b.x, b.y, ex, ey, "#101828", 1.5);
            line_w(b.x, b.y, ex, ey, WHITE, 0.8);
            let ux = vx / spd;
            let uy = vy / spd;
            let ax = ex - ux * 2.2;
            let ay2 = ey - uy * 2.2;
            line_w(ex, ey, ax - uy * 1.3, ay2 + ux * 1.3, WHITE, 0.8);
            line_w(ex, ey, ax + uy * 1.3, ay2 - ux * 1.3, WHITE, 0.8);
        }
    }
}
