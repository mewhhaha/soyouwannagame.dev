namespace light_gem_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// How visible you are is one number: the light that reaches you, scaled down when you keep
// still or creep. The guard reads that number, not a cone and a distance alone.
// The floor is lit by a fragment shader; the very same light sum runs on the CPU at the
// player's feet, so the gem and the picture can never disagree.

let LOOP = 20.0;
let AMBIENT = 0.04;
let RANGE = 58.0;         // how far the guard can see at best
let HALF_VIEW = 0.9;      // half of the guard's field of view, in radians
let BODY = 2.6;           // radius of the player

struct Box { x: f64, y: f64, w: f64, h: f64 }
struct Lamp { x: f64, y: f64, r: f64, k: f64 }

let WALLS = [Box { 54, 26, 8, 30 }, Box { 88, 50, 30, 8 }, Box { 14, 62, 22, 10 }, Box { 128, 18, 10, 26 }];
let LAMPS = [Lamp { 36, 34, 54, 1.3 }, Lamp { 122, 68, 52, 1.3 }];

struct World {
    heading: f64 = 0, stride: f64 = 0, patrol: f64 = 0,
    px: f64 = 12, py: f64 = 86, speed: f64 = 0, creep: bool = false,
    aware: f64 = 0,      // 0 the guard has noticed nothing, 1 the guard has you
    caught: f64 = 0,     // seconds left of the "caught" flash
    gx: f64 = 72, gy: f64 = 34, face: f64 = 0,
}
var w = World {};

var effect = gfx::Pipeline { 0 };
var built = false;

// ---- the light ----

// Does the segment a to b pass through the box? Clip it against each pair of box edges.
fn hits(b: Box, ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    var t0 = 0.0;
    var t1 = 1.0;
    for k in 2 {
        var o = ax;
        var d = bx - ax;
        var lo = b.x;
        var hi = b.x + b.w;
        if k == 1 {
            o = ay;
            d = by - ay;
            lo = b.y;
            hi = b.y + b.h;
        }
        if abs(d) < 0.00001 {
            if o < lo || o > hi { return false; }
        } else {
            let u = (lo - o) / d;
            let v = (hi - o) / d;
            t0 = max(t0, min(u, v));
            t1 = min(t1, max(u, v));
        }
    }
    return t0 < t1;
}

fn blocked(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    for b in WALLS {
        if hits(b, ax, ay, bx, by) { return true; }
    }
    return false;
}

// Lamps flicker a little, so the number is never a constant.
fn strength(i: i64) -> f64 {
    let t = sim_time();
    if i == 0 { return LAMPS[0].k * (0.94 + 0.06 * sin(t * 6.1)); }
    return LAMPS[1].k * (0.93 + 0.07 * sin(t * 4.3 + 1.0));
}

// The light that reaches a point: each lamp's smooth falloff, unless a wall is in the way.
fn light_at(x: f64, y: f64) -> f64 {
    var total = AMBIENT;
    for i in 2 {
        let l = LAMPS[i];
        let d = hypot(x - l.x, y - l.y);
        if d < l.r && !blocked(l.x, l.y, x, y) {
            let t = 1.0 - d / l.r;
            total += strength(i) * t * t * (3.0 - 2.0 * t);
        }
    }
    return min(total, 1.0);
}

// The gem. Light, times how much of you the guard can pick out: movement gives you away.
fn visibility() -> f64 {
    var stance = 1.0;
    if w.speed < 2.0 { stance = 0.55; } else if w.creep { stance = 0.7; }
    return light_at(w.px, w.py) * stance;
}

// ---- who goes where ----

// The guard walks between two posts and turns round at each end, so the cone sweeps the room.
fn guard_at(t: f64) -> f64, f64, f64 {
    let c = t % 10.0;
    var f = 0.0;
    if c < 3.5 {
        f = c / 3.5;
    } else if c < 5.0 {
        f = 1.0;
    } else if c < 8.5 {
        f = 1.0 - (c - 5.0) / 3.5;
    }
    var face = 0.0;
    if c >= 3.5 && c < 5.0 { face = PI * (c - 3.5) / 1.5; }
    if c >= 5.0 && c < 8.5 { face = PI; }
    if c >= 8.5 { face = PI + PI * (c - 8.5) / 1.5; }
    return 70 + 48 * f, 34.0, face;
}

// Nobody playing: sneak through the dark to the pocket under the guard's path, wait for the
// turn, then step into the lamp light and back out.
fn route(t: f64) -> f64, f64, f64 {
    let wx = [12.0, 66.0, 80.0, 98.0, 98.0, 122.0, 122.0, 98.0, 70.0, 12.0, 12.0];
    let wy = [86.0, 86.0, 62.0, 47.0, 47.0, 47.0, 47.0, 47.0, 80.0, 86.0, 86.0];
    let wt = [0.0, 2.5, 4.5, 6.0, 8.5, 10.0, 12.5, 14.0, 16.0, 18.5, 20.0];
    for i in 10 {
        if t >= wt[i] && t < wt[i + 1] {
            let u = (t - wt[i]) / (wt[i + 1] - wt[i]);
            var creep = 0.0;
            if i == 1 || i == 2 || i == 3 { creep = 1.0; }
            return wx[i] + (wx[i + 1] - wx[i]) * u, wy[i] + (wy[i + 1] - wy[i]) * u, creep;
        }
    }
    return 12.0, 86.0, 0.0;
}

fn replay() -> Input {
    let t = sim_time();
    let tx, ty, creep = route(t);
    let dx = tx - w.px;
    let dy = ty - w.py;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 2.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go, action: creep > 0.5 };
}

// Can the guard see this point at all: close enough, inside the view and no wall between?
fn in_view(x: f64, y: f64) -> f64 {
    let dx = x - w.gx;
    let dy = y - w.gy;
    let d = hypot(dx, dy);
    if d > RANGE { return 0.0; }
    var off = atan2(dy, dx) - w.face;
    while off > PI { off -= 2 * PI; }
    while off < -PI { off += 2 * PI; }
    if abs(off) > HALF_VIEW { return 0.0; }
    if blocked(w.gx, w.gy, x, y) { return 0.0; }
    return 1.0 - 0.45 * d / RANGE;
}

fn step(ctrl: Pad, by_light: bool) {
    // Walk, or creep while the button is held; stop at walls.
    let top = if ctrl.action { 15.0 } else { 32.0 };
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    let vx = ctrl.x / len * top;
    let vy = ctrl.y / len * top;
    w.px = clamp(w.px + vx * STEP, 4.0, 156.0);
    w.py = clamp(w.py + vy * STEP, 16.0, 96.0);
    for b in WALLS {
        let cx = clamp(w.px, b.x, b.x + b.w);
        let cy = clamp(w.py, b.y, b.y + b.h);
        let d = hypot(w.px - cx, w.py - cy);
        if d < BODY {
            if d > 0.0001 {
                w.px = cx + (w.px - cx) / d * BODY;
                w.py = cy + (w.py - cy) / d * BODY;
            } else {
                w.py = b.y - BODY;
            }
        }
    }
    w.speed = hypot(vx, vy);
    w.creep = ctrl.action;
    if w.speed > 0 { w.heading = atan2(vy,vx); w.stride += STEP*w.speed*0.6; }

    let gx, gy, face = guard_at(sim_time());
    w.patrol += abs(gx-w.gx)*0.63;
    w.gx = gx;
    w.gy = gy;
    w.face = face;

    // The guard notices at a rate set by what it can see of you: with the gem, that is your
    // visibility; without it, being in the cone is enough.
    let seen = in_view(w.px, w.py);
    let how_much = if by_light { visibility() } else { 1.0 };
    if seen > 0.0 {
        w.aware += 2.2 * how_much * seen * STEP;
    } else {
        w.aware -= 0.4 * STEP;
    }
    w.aware = clamp(w.aware, 0.0, 1.0);
    if w.caught > 0.0 { w.caught -= STEP; }
    if w.aware >= 1.0 {
        w.caught = 1.0;
        w.aware = 0.35;
    }
}

// ---- drawing ----

let FLOOR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lampa;   // x, y, radius, strength
        vec4 lampb;
        vec4 wall0;   // x, y, width, height
        vec4 wall1;
        vec4 wall2;
        vec4 wall3;
        vec4 opts;    // bands on
    };

    // Does the segment a to b pass through this box? Clip it against each pair of edges.
    bool crosses(vec2 a, vec2 b, vec4 box) {
        vec2 d = b - a;
        vec2 lo = box.xy;
        vec2 hi = box.xy + box.zw;
        float t0 = 0.0;
        float t1 = 1.0;
        for (int k = 0; k < 2; k++) {
            if (abs(d[k]) < 0.00001) {
                if (a[k] < lo[k] || a[k] > hi[k]) return false;
            } else {
                float u = (lo[k] - a[k]) / d[k];
                float v = (hi[k] - a[k]) / d[k];
                t0 = max(t0, min(u, v));
                t1 = min(t1, max(u, v));
            }
        }
        return t0 < t1;
    }

    bool shadowed(vec2 a, vec2 b) {
        return crosses(a, b, wall0) || crosses(a, b, wall1) || crosses(a, b, wall2) || crosses(a, b, wall3);
    }

    // One lamp's smooth falloff, zero behind a wall. The same sum the gem uses.
    float shine(vec4 source, vec2 p) {
        float d = distance(source.xy, p);
        if (d >= source.z || shadowed(source.xy, p)) return 0.0;
        float t = 1.0 - d / source.z;
        return source.w * t * t * (3.0 - 2.0 * t);
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        float lit = min(0.04 + shine(lampa, p) + shine(lampb, p), 1.0);

        vec2 tile = p / vec2(11., 6.);
        tile.x += mod(floor(tile.y), 2.) * 0.5;
        float tone = fract(sin(dot(floor(tile), vec2(12.9,78.2))) * 4375.5);
        float grit = fract(sin(dot(floor(p * 2.0), vec2(29.3,51.4))) * 971.3);
        vec2 edge = abs(fract(tile) - 0.5);
        float d = max(edge.x,edge.y) + grit * 0.016;
        float seam = smoothstep(0.45,0.49,d);
        vec3 stone = vec3(0.46,0.41,0.39) * (0.72 + 0.27*tone + 0.14*grit);
        stone *= 1.0 - 0.55*seam + 0.19*smoothstep(0.42,0.46,d);
        vec3 col = stone * (vec3(0.13,0.19,0.39) + vec3(2.4,1.23,0.4)*lit);

        if (opts.x > 0.5) {
            // Show the number itself: bands of equal light, with a line between bands.
            float level = lit * 6.0;
            vec3 ramp = mix(vec3(0.05, 0.08, 0.28), vec3(1.0, 0.86, 0.35), floor(level) / 6.0);
            float f = fract(level);
            float line = 1.0 - smoothstep(0.0, fwidth(level) * 1.2, min(f, 1.0 - f));
            col = ramp * (0.8 + 0.2 * seam);
            col = mix(col, vec3(0.0), line * 0.6);
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { lampa: float4, lampb: float4, wall0: float4, wall1: float4, wall2: float4, wall3: float4, opts: float4 }

fn lamp_numbers(i: i64) -> float4 {
    let l = LAMPS[i];
    return float4 { l.x as f32, l.y as f32, l.r as f32, strength(i) as f32 };
}

fn wall_numbers(i: i64) -> float4 {
    let b = WALLS[i];
    return float4 { b.x as f32, b.y as f32, b.w as f32, b.h as f32 };
}

// The gem: dark glass when you are hidden, blazing when you are lit.
fn gem(x: f64, y: f64, v: f64) {
    let s = 5.5;
    quad(x, y - s, x + s * 0.8, y, x, y + s, x - s * 0.8, y, "#0b0f1d");
    quad(x, y - s + 1, x + s * 0.8 - 1.2, y, x, y + s - 1, x - s * 0.8 + 1.2, y, "#1d2a52");
    opacity(clamp(v * 1.15, 0.0, 1.0));
    quad(x, y - s + 1, x + s * 0.8 - 1.2, y, x, y + s - 1, x - s * 0.8 + 1.2, y, "#fff0a8");
    opacity(clamp(v * 1.15 - 0.4, 0.0, 1.0) * 0.8);
    quad(x, y - s + 1, x + s * 0.4, y - 1, x, y + 1, x - s * 0.4, y - 1, "#ffffff");
    opacity(1);
    ring(x, y, s + 1.5, "#8d93b8", 0, 0);
}

// Cut the part of the view that lies behind a wall: extend the wall's near edge away from the guard.
fn shade_edge(ax: f64, ay: f64, bx: f64, by: f64, distance: f64) {
    let k = 1 + RANGE / distance;
    clip_out_quad(ax, ay, bx, by,
        w.gx + (bx - w.gx) * k, w.gy + (by - w.gy) * k,
        w.gx + (ax - w.gx) * k, w.gy + (ay - w.gy) * k);
}

fn shade_wall(b: Box) {
    let right = b.x + b.w;
    let bottom = b.y + b.h;
    if w.gx < b.x { shade_edge(b.x, b.y, b.x, bottom, b.x - w.gx); }
    if w.gx > right { shade_edge(right, b.y, right, bottom, w.gx - right); }
    if w.gy < b.y { shade_edge(b.x, b.y, right, b.y, b.y - w.gy); }
    if w.gy > bottom { shade_edge(b.x, bottom, right, bottom, w.gy - bottom); }
}

fn watch(x: f64, y: f64, face: f64, phase: f64, sentry: bool, v: f64) {
    save();
    translate(x,y);
    ell(0,1.4,5.3,4,"rgba(0,0,15,0.65)");
    rotate(face);
    let stride = sin(phase);
    for j in 2 {
        let s = 2*j-1;
        ell(s*stride*3.5,s*1.6,2,1.15,"#342438");
        line_w(0,s*3.2,2.4-s*stride*1.8,s*4.4,"#be8457",1.65);
    }
    if sentry {
        line_w(1,4,8,4,"#f6e5bb",1.1);
        line_w(3,2.5,3,5.4,GOLD,0.9);
    }
    opacity(0.78+v*0.22);
    draw_frame("sprites/night-watch.svg",if sentry { 1 } else { 0 },0,2,1,-5,-5,10,10);
    restore();
}

fn masonry(b: Box) {
    rect(b.x,b.y,b.w,b.h,"#0e1020");
    let nx = max(1,floor(b.w/6) as i64);
    let ny = max(1,floor(b.h/6) as i64);
    let dx = b.w/nx;
    let dy = b.h/ny;
    for i in nx {
        for j in ny {
            let x = b.x+i*dx;
            let y = b.y+j*dy-1.6;
            grad_rect(x,y,dx-0.35,dy-0.35,"#595671","#272840");
            rect(x,y,dx-0.35,0.45,"#a68d89");
            rect(x+1.4,y+1.4,dx-3,dy-3,"#383851");
            if (i+j)%3 == 0 { ell(x+dx/2,y+dy/2,0.85,0.85,"#e59e47"); }
        }
    }
}

fn guard_mark() {
    let a = w.aware;
    if w.caught > 0.0 {
        label("!", w.gx, w.gy - 15, "#ff5d6c", 8, 1);
    } else if a > 0.12 {
        label("?", w.gx, w.gy - 15, "#ffd447", 7, 1);
    }
    // A thin meter over the head.
    rect(w.gx - 7, w.gy - 8, 14, 2, "#10131f");
    rect(w.gx - 7, w.gy - 8, 14 * a, 2, if a > 0.6 { "#ff5d6c" } else { "#ffd447" });
}

export "light-gem" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FLOOR);
        built = true;
    }
    let by_light = toggle("light");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), by_light); }

    fill_screen(effect, Numbers {
        lamp_numbers(0), lamp_numbers(1),
        wall_numbers(0), wall_numbers(1), wall_numbers(2), wall_numbers(3),
        float4 { if toggle("bands") { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 },
    });

    for b in WALLS { masonry(b); }
    for l,i in LAMPS {
        ell(l.x,l.y+1,5,4,"#341c28");
        ring_w(l.x,l.y,4,"#de7e2a",1);
        ell(l.x,l.y,3,2.6,"#ff7b18");
        for j in 5 {
            let a = j*PI*0.4;
            ell(l.x+4*cos(a),l.y+3.4*sin(a),0.72,0.72,"#412137");
        }
        fire_frame(l.x,l.y-3,16*strength(i),sim_time()*10+i,false);
    }

    // The guard's view.
    save();
    clip_sector(w.gx, w.gy, w.face, HALF_VIEW * 2, RANGE);
    for b in WALLS { shade_wall(b); }
    rect(0, 0, W, H, "rgba(255,206,93,0.24)");
    restore();

    // The player: darker when the light is low, as the gem says.
    let v = visibility();
    watch(w.px,w.py,w.heading,w.stride,false,v);
    if v < 0.3 { ring_w(w.px,w.py,5.1,"#4bb7aa",0.48); }
    if w.creep { ring(w.px,w.py,6.1,"#73eada",1.5,1.5); }
    watch(w.gx,w.gy,w.face,w.patrol,true,1);
    guard_mark();

    // HUD.
    rect(0, 0, W, 15, "rgba(8,10,22,0.82)");
    gem(10, 7.5, v);
    for i in 12 { rect(36+i*3.5,8,2.8,4,if v*12 > i { GOLD } else { "#34314b" }); }
    label("VISIBILITY", 22, 2, "#8d93b8", 4, 0);
    label_number(v * 100, 0, 22, 8, "#f3f4ff", 5, 0);
    label(if by_light { "guard reads the gem" } else { "guard reads the cone only" }, 156, 5, "#8d93b8", 4, 2);
}
