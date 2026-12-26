namespace time_moves_when_you_move_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

let RUN = 55.0;        // player speed in pixels per real second
let SHOT = 60.0;       // bullet speed in pixels per second of game time
let SLOWEST = 0.08;    // the world never quite stops
let REACH = 9.0;       // touch a gunman from this close to shatter him

struct Box { x: f64, y: f64, w: f64, h: f64 }
let COVER = [Box { 48, 30, 14, 24 }, Box { 92, 60, 26, 10 }, Box { 104, 22, 10, 12 }];
struct Gunman { x: f64, y: f64, phase: f64, every: f64 }
let GUNMEN = [Gunman { 146, 18, 1.41, 1.5 }, Gunman { 34, 7, 0.37, 1.0 }, Gunman { 152, 84, 0.54, 1.2 }];

struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, live: bool = false }
struct Shard { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, turn: f64 = 0 }
struct World {
    x: f64 = 20, y: f64 = 80, travel: f64 = -0.6, stride: f64 = 0,
    clock: f64 = 0, scale: f64 = SLOWEST,
    bullets: Bullet[24] = [Bullet {}; 24], shots: i64 = 0,
    fired: i64[3] = [0; 3], flared: f64[3] = [-9; 3], alive: bool[3] = [true; 3],
    shards: Shard[10] = [Shard {}; 10], broke: f64 = -1,
    hits: i64 = 0, flash: f64 = 9, cleared: f64 = 0,
}
var w = World {};
var was_x = 20.0;
var was_y = 80.0;
var pushing = 0.0;

// The trick: every object in the world advances by this fraction of the real time step.
// Standing still leaves a sliver of time, so bullets crawl instead of freezing.
fn time_scale(speed: f64, on: bool) -> f64 {
    return if on { max(SLOWEST, speed / RUN) } else { 1.0 };
}

fn blocked(x: f64, y: f64, margin: f64) -> bool {
    for c in COVER {
        if x > c.x - margin && x < c.x + c.w + margin && y > c.y - margin && y < c.y + c.h + margin { return true; }
    }
    return x < 4 || x > 156 || y < 4 || y > 96;
}

// The replay is a fixed list of keypresses: stand still to read the room, then a short dash
// toward the next point. It presses exactly the same keys with the effect on or off.
struct Dash { from: f64, to: f64, x: f64, y: f64 }
let ROUTE = [Dash { 0.84, 1.32, 81, 60 }, Dash { 1.93, 2.47, 81, 60 }, Dash { 3.01, 3.25, 81, 60 },
             Dash { 3.69, 4.25, 112, 50 }, Dash { 4.61, 4.7, 112, 50 }, Dash { 5.06, 5.62, 146, 18 },
             Dash { 6.08, 6.43, 146, 18 }];

fn pilot() -> Input {
    let t = sim_time();
    for d in ROUTE {
        let gap = hypot(d.x - w.x, d.y - w.y);
        if t >= d.from && t < d.to && gap > 1 && w.alive[0] { return Input { x: (d.x - w.x) / gap, y: (d.y - w.y) / gap }; }
    }
    return Input {};
}

fn step(ctrl: Pad, on: bool) {
    let push = min(1.0, hypot(ctrl.x, ctrl.y));
    // The player always moves in real time.
    if push > 0.05 {
        w.travel = atan2(ctrl.y, ctrl.x);
        let nx = w.x + cos(w.travel) * push * RUN * STEP;
        let ny = w.y + sin(w.travel) * push * RUN * STEP;
        w.stride += hypot(nx-w.x,ny-w.y)*0.46;
        if !blocked(nx, w.y, 3) { w.x = nx; }
        if !blocked(w.x, ny, 3) { w.y = ny; }
    }
    w.scale = time_scale(push * RUN, on);
    let dt = STEP * w.scale;
    w.clock += dt;
    w.flash += STEP;
    for g, k in GUNMEN {
        let due = floor((w.clock + g.phase) / g.every) as i64;
        if w.alive[k] && due > w.fired[k] {
            w.fired[k] = due;
            w.flared[k] = w.clock;
            let a = atan2(w.y - g.y, w.x - g.x);
            w.bullets[w.shots % 24] = Bullet { g.x + cos(a) * 6, g.y + sin(a) * 6, cos(a) * SHOT, sin(a) * SHOT, 0, true };
            w.shots += 1;
        }
        if w.alive[k] && hypot(w.x - g.x, w.y - g.y) < REACH {
            w.alive[k] = false;
            w.broke = w.clock;
            for &s, i in w.shards {
                let a = i * 2.4 + w.travel;
                s = Shard { g.x, g.y, cos(a) * (18 + i * 3), sin(a) * (18 + i * 3), i * 1.7 };
            }
        }
    }
    for &b in w.bullets {
        if !b.live { continue; }
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.age += dt;
        if blocked(b.x, b.y, 0) { b.live = false; }
        if hypot(b.x - w.x, b.y - w.y) < 4 {
            b.live = false;
            w.hits += 1;
            w.flash = 0;
        }
    }
    for &s in w.shards {
        s.x += s.vx * dt;
        s.y += s.vy * dt;
        s.vx *= 1 - 2.5 * dt;
        s.vy *= 1 - 2.5 * dt;
    }
    // Someone playing who clears the room gets a fresh one after a moment.
    if !w.alive[0] && !w.alive[1] && !w.alive[2] { w.cleared += STEP; }
    if w.cleared > 2 { w = World {}; }
}

// White room, black weapons, red glass people: only what matters has a colour.
let ROOM = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_me;        // x, z, heading, stride
        vec4 u_state;     // game clock, how fast time runs, running, how long since the last hit
        vec4 u_foe[3];    // x, z, heading, 0 broken, 1 standing, above 1 firing
        vec4 u_cover[3];  // middle x, middle z, half width, half depth
    };
    const vec3 EYE = vec3(0.35, 9.7, -9.8);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 floor, 2 white wall, 3 white block, 4 dark glass, 10 up the runner, 20 up the red people.
    vec2 scene(vec3 p) {
        vec2 f = abs(fract(p.xz / 1.6) - 0.5);
        vec2 hit = vec2(p.y + 0.012 * smoothstep(0.488, 0.494, max(f.x, f.y)), 1.0);
        // The room: walls with deep panels, and pillars.
        vec3 q = p;
        q.x = abs(q.x);
        float d = min(8.35 - q.x, 5.3 - q.z);
        near(hit, d, 2.0);
        vec3 c = vec3(q.x - 8.35, p.y - 1.6, mod(p.z + 1.3, 2.6) - 1.3);
        near(hit, box(c, vec3(0.34, 3.0, 0.26), 0.03), 3.0);
        c = vec3(mod(p.x + 1.6, 3.2) - 1.6, p.y - 1.6, p.z - 5.3);
        near(hit, box(c, vec3(0.3, 3.0, 0.32), 0.03), 3.0);
        c = vec3(mod(p.x, 3.2) - 1.6, p.y - 1.75, p.z - 5.3);
        near(hit, box(c, vec3(0.95, 1.0, 0.1), 0.02), 4.0);
        near(hit, box(vec3(abs(c.x) - 0.95, c.yz), vec3(0.06, 1.05, 0.16), 0.01), 3.0);
        for (int i = 0; i < 3; i++) {
            vec3 b = p - vec3(u_cover[i].x, 0.55, u_cover[i].y);
            near(hit, box(b, vec3(u_cover[i].z, 0.55, u_cover[i].w), 0.04), 3.0);
            near(hit, box(b - vec3(0.0, 0.58, 0.0), vec3(u_cover[i].z + 0.06, 0.05, u_cover[i].w + 0.06), 0.02), 3.0);
        }
        armed = true;
        for (int i = 0; i < 3; i++) {
            if (u_foe[i].w < 0.5) continue;
            q = p - vec3(u_foe[i].x, 0.0, u_foe[i].y);
            d = length(q - vec3(0.0, 0.95, 0.0)) - 1.3;
            if (d > 0.3) { near(hit, d, 20.0); continue; }
            q.xz = turn(u_foe[i].z) * q.xz;
            q.x += 0.10 * max(u_foe[i].w - 1.0, 0.0) * smoothstep(0.6, 1.5, q.y);
            person(hit, q, 0.7 + 0.12 * sin(u_state.x * 2.0 + float(i)), 0.75, false, 20.0);
        }
        q = p - vec3(u_me.x, 0.0, u_me.y);
        q.xz = turn(u_me.z) * q.xz;
        armed = false;
        person(hit, q, u_me.w, max(u_state.z, 0.12), false, 10.0);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec3 o = EYE, d = looking(uv, 0.80, 1.10);
        vec2 hit = march(o, d, 5.0, 30.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.004);
        vec3 to_sun = normalize(vec3(-0.50, 0.80, -0.34));
        float open = (dot(n, to_sun) > 0.0 ? shadow(p + n * 0.02, to_sun, 6.0, 7.0) : 0.0), ao = corners(p, n, 0.13);
        vec3 paint = vec3(0.86, 0.88, 0.90), col;
        bool red = hit.y > 19.0 && hit.y < 25.9, weapon = hit.y > 25.9 || hit.y > 15.9 && hit.y < 19.0;
        if (hit.y > 3.5 && hit.y < 4.5) paint = vec3(0.35, 0.42, 0.48);
        if (hit.y > 9.0 && hit.y < 15.9) paint = hit.y < 10.5 ? vec3(0.055, 0.06, 0.075) : hit.y < 11.5 ? vec3(0.12, 0.12, 0.14) : vec3(0.03, 0.032, 0.04);
        if (weapon) paint = vec3(0.012);
        if (red) {
            // Red glass: flatten the round shape into facets, each a slightly different angle.
            vec3 cut = floor(n * 2.2 + 0.5 + 0.35 * sin(floor(p.yxz * 7.0) * 2.3));
            n = normalize(n * 0.30 + cut * 0.62 + 0.001);
            float bright = 0.5 + 0.5 * dot(n, to_sun);
            col = mix(vec3(0.16, 0.0, 0.006), vec3(1.5, 0.05, 0.03), bright * bright);
            col += vec3(2.4, 0.75, 0.6) * pow(max(dot(reflect(d, n), to_sun), 0.0), 14.0);
            col += vec3(1.3, 0.12, 0.08) * pow(1.0 - max(dot(n, -d), 0.0), 2.0);
        } else {
            vec3 lit = vec3(1.02, 1.0, 0.96) * 0.80 * open * max(dot(n, to_sun), 0.0) + vec3(0.34, 0.38, 0.45) * ao * (0.75 + 0.25 * n.y);
            // The red people tint the white floor round their feet.
            for (int i = 0; i < 3; i++) {
                if (u_foe[i].w < 0.5) continue;
                vec3 way = vec3(u_foe[i].x, 0.8, u_foe[i].y) - p;
                lit += vec3(0.55, -0.02, -0.02) * ao / (1.0 + 1.6 * dot(way, way));
                if (u_foe[i].w > 1.0) lit += vec3(3.0, 1.6, 0.6) * (u_foe[i].w - 1.0) / (0.4 + dot(way, way));
            }
            col = paint * lit;
            float gloss = weapon ? 0.7 : hit.y < 1.5 ? 0.16 : 0.10;
            col += gloss * pow(1.0 - max(dot(n, -d), 0.0), 4.0) * vec3(0.9, 0.95, 1.0);
            if (hit.y > 9.0) col += 0.55 * shine(n, -d, to_sun, 0.35) * open;
        }
        // The colder the picture, the slower time runs.
        float slow = 1.0 - u_state.y;
        col = mix(col, col * vec3(0.80, 0.93, 1.12), slow * 0.8);
        col = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.0));
        vec2 v = uv - 0.5;
        col *= 1.0 - (0.25 + 0.45 * slow) * dot(v, v);
        col = mix(col, vec3(0.95, 0.10, 0.08), 0.5 * max(0.0, 1.0 - u_state.w / 0.3) * (0.3 + 1.6 * dot(v, v)));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_me: float4, u_state: float4, u_foe: float4[3], u_cover: float4[3] }
var effect = gfx::Pipeline { 0 };
let VIEW = sculpt::Lens { 0.35, 9.7, -9.8, 0.80, 1.10 };

fn metres_x(x: f64) -> f64 { (x - 80) * 0.1 }
fn metres_z(y: f64) -> f64 { (50 - y) * 0.1 }
fn at(x: f64, y: f64, h: f64) -> sculpt::Seen { sculpt::seen(VIEW, metres_x(x), h, metres_z(y)) }

fn range_scene(push: f64) {
    var foes = [float4 { 0.0, 0.0, 0.0, 0.0 }; 3];
    for g, k in GUNMEN {
        let flare = clamp(1 - (w.clock - w.flared[k]) / 0.09, 0, 1);
        foes[k] = float4 { metres_x(g.x) as f32, metres_z(g.y) as f32, (0 - atan2(w.y - g.y, w.x - g.x)) as f32, if w.alive[k] { (1.0 + flare) as f32 } else { 0.0 } };
    }
    var cover = [float4 { 0.0, 0.0, 0.0, 0.0 }; 3];
    for c, k in COVER {
        cover[k] = float4 { metres_x(c.x + c.w / 2) as f32, metres_z(c.y + c.h / 2) as f32, (c.w * 0.05) as f32, (c.h * 0.05) as f32 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { metres_x(w.x) as f32, metres_z(w.y) as f32, (0 - w.travel) as f32, (w.stride * 0.95) as f32 },
        float4 { w.clock as f32, w.scale as f32, (push * 0.95) as f32, w.flash as f32 },
        foes, cover,
    });
    // Glass splinters.
    if w.broke >= 0 {
        let age = w.clock - w.broke;
        for s, i in w.shards {
            for k in 3 {
                let far = 0.45 + 0.4 * k;
                let gx = GUNMEN[0].x;
                let x = s.x + 2.6 * cos(i * 2.1 + k * 1.3) * far;
                let y = s.y + 2.6 * sin(i * 2.1 + k * 1.3) * far;
                let h = max(0.04, 0.5 + 0.5 * k + age * (2.6 - 4.6 * age));
                let c = at(x, y, h);
                let size = (0.11 + 0.10 * scenic_seed(i * 3.0 + k)) * c.scale;
                let a = s.turn + min(age, 0.7) * 7 + k;
                tri(c.x + size * cos(a), c.y + size * sin(a), c.x + size * 0.8 * cos(a + 2.0), c.y + size * 0.8 * sin(a + 2.0), c.x + size * 0.7 * cos(a + 4.1), c.y + size * 0.7 * sin(a + 4.1), if (i + k) % 3 == 0 { "#ff6a55" } else if (i + k) % 3 == 1 { "#e01d1d" } else { "#8e0a12" });
            }
        }
    }
    // Bullets: black, with a red ribbon as long as the last bit of game time.
    for b in w.bullets {
        if !b.live { continue; }
        let tail = min(b.age, 0.62);
        let c = at(b.x, b.y, 1.32);
        let shade = at(b.x, b.y, 0.0);
        opacity(0.22);
        ell(shade.x, shade.y, 1.3, 0.6, "#20303c");
        for i in 12 {
            let near_end = at(b.x - b.vx * tail * i / 12, b.y - b.vy * tail * i / 12, 1.32);
            let far_end = at(b.x - b.vx * tail * (i + 1) / 12, b.y - b.vy * tail * (i + 1) / 12, 1.32);
            opacity(0.85 * (1 - i / 12.0));
            let len = max(hypot(far_end.x - near_end.x, far_end.y - near_end.y), 0.01);
            let nx = (near_end.y - far_end.y) / len * 0.75;
            let ny = (far_end.x - near_end.x) / len * 0.75;
            let a = 1 - i / 13.0;
            let b = 1 - (i + 1) / 13.0;
            quad(near_end.x + nx * a, near_end.y + ny * a, far_end.x + nx * b, far_end.y + ny * b, far_end.x - nx * b, far_end.y - ny * b, near_end.x - nx * a, near_end.y - ny * a, "#e8231c");
        }
        opacity(1);
        let ahead = at(b.x + b.vx * 0.035, b.y + b.vy * 0.035, 1.32);
        line_w(c.x, c.y, ahead.x, ahead.y, "#0b0b0e", 1.5);
        ell(ahead.x, ahead.y, 0.75, 0.75, "#0b0b0e");
    }
}

export "time-moves-when-you-move" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("on");
    let steps, reset = advance(time, dt, 8.0);
    if reset { w = World {}; }
    for i in steps {
        let replay = if playing() { Input {} } else { pilot() };
        step(tick(replay), on);
    }

    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(ROOM); }
    let gone = hypot(w.x - was_x, w.y - was_y);
    was_x = w.x;
    was_y = w.y;
    if steps > 0 && !reset { pushing = min(1.0, gone / (max(steps, 1) * STEP * RUN)); }
    range_scene(pushing);

    // How fast the world runs right now.
    label("TIME", 6, 90.6, "#1b2733", 4.2);
    round_rect(20, 91.4, 40, 2.6, 1.3, "rgba(27,39,51,0.25)");
    round_rect(20, 91.4, max(2.6, 40 * w.scale), 2.6, 1.3, "#e8231c");
    label_number(w.scale, 2, 73, 90.4, "#1b2733", 4.4, 2);
    for i in min(w.hits, 10) { rect(153 - i * 4, 91, 3, 3, "#e8231c"); }
}
