namespace ninja_rope_lesson;
import stage;
import kit;
import std;
import math;

// A rope that bends around corners. The rope is a list of pivots: a hook, then one more for
// every corner it is wrapped around. Only the last piece, from the last pivot to the player,
// is free to swing. When that piece would cut through the terrain, the corner it cuts becomes a
// new pivot. When the player swings back and the corner is no longer in the way, it is dropped.

let GRAVITY = 300.0;
let RADIUS = 3.0;
let LOOP = 10.0;
let MAXP = 8;

let TERRAIN = [
    Solid { -10, -10, 180, 16 },   // ceiling
    Solid { -10, 90, 180, 20 },    // floor
    Solid { -10, -10, 10, 120 },   // left wall
    Solid { 160, -10, 10, 120 },   // right wall
    Solid { 0, 62, 34, 30 },       // ledge the player starts on
    Solid { 48, 0, 22, 36 },       // hanging rock
    Solid { 100, 0, 16, 52 },      // second hanging rock
    Solid { 124, 70, 36, 20 },     // landing block
];

struct World {
    x: f64 = 27, y: f64 = 59, vx: f64 = 0, vy: f64 = 0,
    face: f64 = 1,
    ground: bool = false,
    n: i64 = 0,                    // pivots in the rope; 0 means no rope
    pivot_x: f64[8] = [0.0; 8],
    pivot_y: f64[8] = [0.0; 8],
    bend: f64[8] = [0.0; 8],       // which way the rope turned at each pivot
    len: f64 = 0,                  // the rope's whole length
    held: f64 = 0,                 // seconds on this rope
    shots: i64 = 0,                // ropes fired so far (the autopilot counts them)
    trail_x: f64[18] = [27.0; 18],
    trail_y: f64[18] = [59.0; 18],
    trail_i: i64 = 0,
    trail_n: i64 = 0,
    trail_tick: i64 = 0,
}
var w = World {};

// ---- geometry ----

// Where along the line from (ax, ay) to (bx, by) it first enters the box, from 0 to 1,
// or -1 when it misses. Clip the line against each of the four sides in turn.
fn enter_box(ax: f64, ay: f64, bx: f64, by: f64, x0: f64, y0: f64, x1: f64, y1: f64) -> f64 {
    let dx = bx - ax;
    let dy = by - ay;
    let p = [-dx, dx, -dy, dy];
    let q = [ax - x0, x1 - ax, ay - y0, y1 - ay];
    var t0 = 0.0;
    var t1 = 1.0;
    for k in 4 {
        if p[k] == 0 {
            if q[k] < 0 { return -1.0; }
        } else {
            let t = q[k] / p[k];
            if p[k] < 0 {
                if t > t1 { return -1.0; }
                if t > t0 { t0 = t; }
            } else {
                if t < t0 { return -1.0; }
                if t < t1 { t1 = t; }
            }
        }
    }
    return t0;
}

// Does the line cut through this rock? The rock is shrunk a little so grazing it is fine.
fn cuts(ax: f64, ay: f64, bx: f64, by: f64, s: Solid, shrink: f64) -> bool {
    return enter_box(ax, ay, bx, by, s.x + shrink, s.y + shrink, s.x + s.w - shrink, s.y + s.h - shrink) >= 0;
}

fn blocked(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    for s in TERRAIN {
        if cuts(ax, ay, bx, by, s, 0.4) { return true; }
    }
    return false;
}

fn cross2(ax: f64, ay: f64, bx: f64, by: f64) -> f64 { return ax * by - ay * bx; }

// ---- the rope ----

fn fixed_length() -> f64 {
    var total = 0.0;
    for i in 1..w.n {
        total = total + hypot(w.pivot_x[i] - w.pivot_x[i - 1], w.pivot_y[i] - w.pivot_y[i - 1]);
    }
    return total;
}

// Shoot up and ahead. The first thing the shot touches becomes the hook.
fn fire() {
    let dx = w.face * 0.5;
    let dy = -1.0;
    let n = hypot(dx, dy);
    let ex = w.x + dx / n * 90;
    let ey = w.y + dy / n * 90;
    var best = 2.0;
    for s in TERRAIN {
        let t = enter_box(w.x, w.y, ex, ey, s.x, s.y, s.x + s.w, s.y + s.h);
        if t >= 0 && t < best { best = t; }
    }
    if best <= 1 {
        w.pivot_x[0] = w.x + (ex - w.x) * best;
        w.pivot_y[0] = w.y + (ey - w.y) * best;
        w.n = 1;
        w.len = hypot(w.pivot_x[0] - w.x, w.pivot_y[0] - w.y);
        w.held = 0;
    }
    w.shots += 1;
}

// When the free piece cuts through a rock, wrap the rope round the corner that makes the
// shortest way past, and remember which side the rope bent to.
fn wrap_corners() {
    for pass in 4 {
        let m = w.n - 1;
        let ax = w.pivot_x[m];
        let ay = w.pivot_y[m];
        var found = false;
        var best_x = 0.0;
        var best_y = 0.0;
        var best_len = 9999.0;
        for s in TERRAIN {
            if cuts(ax, ay, w.x, w.y, s, 0.5) {
                for c in 4 {
                    // Corners are pushed out of the rock a little so the rope clears it.
                    let sx = if c % 2 == 0 { -1.0 } else { 1.0 };
                    let sy = if c < 2 { -1.0 } else { 1.0 };
                    let cx = s.x + (if sx > 0 { s.w } else { 0.0 }) + sx * 0.8;
                    let cy = s.y + (if sy > 0 { s.h } else { 0.0 }) + sy * 0.8;
                    let reach = hypot(cx - ax, cy - ay) + hypot(w.x - cx, w.y - cy);
                    if hypot(cx - ax, cy - ay) > 1.2 && reach < best_len
                        && !blocked(ax, ay, cx, cy) && !blocked(cx, cy, w.x, w.y) {
                        found = true;
                        best_len = reach;
                        best_x = cx;
                        best_y = cy;
                    }
                }
            }
        }
        if !found || w.n >= MAXP { return; }
        w.pivot_x[w.n] = best_x;
        w.pivot_y[w.n] = best_y;
        w.bend[w.n] = cross2(best_x - ax, best_y - ay, w.x - best_x, w.y - best_y);
        w.n += 1;
    }
}

// The last corner stays only while the rope still bends the way it did. Once the player swings
// back across the line, and nothing is in the way, the rope straightens and the pivot goes.
fn unwrap_corners() {
    while w.n > 1 {
        let m = w.n - 1;
        let ax = w.pivot_x[m - 1];
        let ay = w.pivot_y[m - 1];
        let turn = cross2(w.pivot_x[m] - ax, w.pivot_y[m] - ay, w.x - w.pivot_x[m], w.y - w.pivot_y[m]);
        if turn * w.bend[m] <= 0 && !blocked(ax, ay, w.x, w.y) {
            w.n -= 1;
        } else {
            return;
        }
    }
}

// ---- the player ----

fn push_out_of_rocks() {
    w.ground = false;
    for s in TERRAIN {
        let nx = clamp(w.x, s.x, s.x + s.w);
        let ny = clamp(w.y, s.y, s.y + s.h);
        let dx = w.x - nx;
        let dy = w.y - ny;
        let d = hypot(dx, dy);
        if d < RADIUS {
            var ux = 0.0;
            var uy = -1.0;
            if d > 0.0001 {
                ux = dx / d;
                uy = dy / d;
            } else {
                // The centre is inside the rock: leave through the nearest top.
                ux = 0.0;
                uy = -1.0;
            }
            w.x = nx + ux * RADIUS;
            w.y = ny + uy * RADIUS;
            let into = w.vx * ux + w.vy * uy;
            if into < 0 {
                w.vx -= into * ux * 1.3;
                w.vy -= into * uy * 1.3;
            }
            if uy < -0.5 { w.ground = true; }
        }
    }
}

fn step(ctrl: Pad, pump: f64, wrap: bool) {
    if ctrl.x != 0 { w.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    if ctrl.action_pressed {
        if w.n > 0 { w.n = 0; } else { fire(); }
    }
    if w.n > 0 && ctrl.jump_pressed {
        // Let go with a hop.
        w.n = 0;
        w.vy -= 30;
    } else if w.n == 0 && ctrl.jump_pressed && w.ground {
        w.vy = -135;
    }

    w.vy += GRAVITY * STEP;
    if w.n > 0 {
        // Swinging: lean on the rope to pump it, and reel it in or out.
        w.vx += ctrl.x * 190 * pump * STEP;
        w.len = clamp(w.len + ctrl.y * 34 * STEP, fixed_length() + 6.0, 95.0);
        w.held += STEP;
    } else if w.ground {
        w.vx = approach(w.vx, ctrl.x * 55, 500 * STEP);
    } else {
        w.vx = approach(w.vx, w.vx + ctrl.x * 20, 60 * STEP);
    }
    let sp = hypot(w.vx, w.vy);
    if sp > 230 {
        w.vx = w.vx / sp * 230;
        w.vy = w.vy / sp * 230;
    }
    w.x += w.vx * STEP;
    w.y += w.vy * STEP;

    if w.n > 0 {
        // The free piece cannot be longer than what is left of the rope.
        let free = w.len - (if wrap { fixed_length() } else { 0.0 });
        let m = if wrap { w.n - 1 } else { 0 };
        let dx = w.x - w.pivot_x[m];
        let dy = w.y - w.pivot_y[m];
        let d = hypot(dx, dy);
        if d > free {
            let ux = dx / d;
            let uy = dy / d;
            w.x = w.pivot_x[m] + ux * free;
            w.y = w.pivot_y[m] + uy * free;
            // Cancel the speed that points away from the pivot.
            let out = w.vx * ux + w.vy * uy;
            if out > 0 {
                w.vx -= out * ux;
                w.vy -= out * uy;
            }
        }
    }
    push_out_of_rocks();
    if w.n > 0 && wrap {
        unwrap_corners();
        wrap_corners();
    }
    if w.n > 0 && !wrap { w.n = 1; }

    // Record a subtle motion trail every 3 physics ticks.
    w.trail_tick += 1;
    if w.trail_tick % 3 == 0 {
        w.trail_x[w.trail_i] = w.x;
        w.trail_y[w.trail_i] = w.y;
        w.trail_i = (w.trail_i + 1) % 18;
        if w.trail_n < 18 { w.trail_n += 1; }
    }
}

// Nobody playing: fire from the ledge and swing under the first rock, let go on the way up,
// fire again into the gap between the rocks and swing round the corners of both.
fn replay() -> Input {
    let t = sim_time();
    if w.n == 0 {
        if w.shots == 0 { return Input { action: t > 0.4 }; }
        if w.shots == 1 { return Input { x: 1, action: w.x > 64 && !w.ground }; }
        return Input { x: 1 };
    }
    // Push the way the player is already moving, so each swing is a little bigger.
    let pump = if w.vx > 1 { 1.0 } else if w.vx < -1 { -1.0 } else { w.face };
    var go = false;
    if w.shots == 1 { go = w.held > 3.3 && w.vx > 20 && w.vy < 0; }
    return Input { x: pump, jump: go };
}

fn lantern(x: f64, y: f64, t: f64) {
    line_w(x,y-7,x,y,"#251939",0.7);
    radial_glow(x,y,10+sin(7*t+x),"#ff9b45aa","#ff750000");
    round_rect(x-1.6,y-2.2,3.2,4.4,0.65,"#ff9c36");
    ell(x,y,1,1.9,"#fff9b7");
    for i in 2 { rect(x-2,y-2.9+i*5,4,0.85,"#261334"); }
}

fn draw_world_scenery(t: f64) {
    draw_image("bg/moonvale.webp",-58,-6,220,138);
    for i in 44 {
        let x = (37*i+3*t)%160;
        let y = 44+sin(i*4.3+t*0.9)*42;
        ell(x,y,0.24,0.33,"#ffdd8e");
    }
    for i in [4,5,6,7] {
        let s = TERRAIN[i];
        if i==5 || i==6 {
            draw_image("expedition/belfry.svg",s.x,s.h-52,s.w,52);
            lantern(s.x+s.w*0.5,s.h+6,t);
        } else {
            draw_frame("expedition/belfry.svg",0,0,1,1,s.x,s.y,s.w,66,false,PI);
            line_w(s.x,s.y,s.x+s.w,s.y,"#b7bdfc",0.8);
            for j in 3 { lantern(s.x+6+j*10,s.y+8,t); }
        }
    }
    rect(0,0,160,6,"#16132e");
    for i in 16 {
        rect(i*10,3,9.7,2.6,"#403664");
        tri(i*10,0,i*10+4,0,i*10+2,8,"#17132f");
    }
    grad_rect(0,90,160,10,"#595bba","#121436");
    for i in 60 {
        let x=(i*67+t*4)%164-3;
        let y=90+(i%9)+sin(x*0.4+t*3)*0.45;
        line_w(x,y,x+2+sin(t*3+i),y,"#98aaff91",0.4);
    }
    line_w(0,90,160,90,"#a4caff",0.65);
}

fn draw_motion_trail() {
    if w.trail_n < 3 { return; }
    for i in 1..w.trail_n {
        let i0 = (w.trail_i - w.trail_n + i - 1 + 18) % 18;
        let i1 = (w.trail_i - w.trail_n + i + 18) % 18;
        let d = hypot(w.trail_x[i1] - w.trail_x[i0], w.trail_y[i1] - w.trail_y[i0]);
        if d > 0.2 && d < 18.0 {
            let u = i / (w.trail_n * 1.0);
            opacity(0.38 * u * u);
            line_w(w.trail_x[i0], w.trail_y[i0], w.trail_x[i1], w.trail_y[i1], "#ffffff", 0.5 + 1.8 * u);
        }
    }
    opacity(1.0);
}

fn draw_braided_segment(x0: f64, y0: f64, x1: f64, y1: f64) {
    // Crisp dark rope outline, warm braided hemp core, and bright twist highlight.
    line_w(x0, y0, x1, y1, "#332215", 2.0);
    line_w(x0, y0, x1, y1, "#e6c17a", 1.1);
    line_w(x0, y0, x1, y1, "#fff2c6", 0.65, 1.3, 1.4);
}

fn draw_anchor_claw(hx: f64, hy: f64, nx: f64, ny: f64) {
    let ang = atan2(hy - ny, hx - nx);
    save();
    translate(hx, hy);
    rotate(ang);
    // Metallic 3-prong grappling anchor claw embedded in the rock.
    line_w(-1.5, 0.0, 2.6, 0.0, "#232a38", 2.2);
    line_w(-1.5, 0.0, 2.2, 0.0, "#c8d6eb", 1.1);
    tri(0.8, 0.0, -2.0, -3.4, 2.4, -2.0, "#8fa0bd");
    tri(0.8, 0.0, -2.0, 3.4, 2.4, 2.0, "#8fa0bd");
    ell(-1.6, 0.0, 1.4, 1.4, "#232a38");
    ell(-1.6, 0.0, 0.8, 0.8, "#eef5ff");
    restore();
}

fn draw_rope(pivots: bool) {
    let last = w.n - 1;
    for i in 0..last {
        draw_braided_segment(w.pivot_x[i], w.pivot_y[i], w.pivot_x[i + 1], w.pivot_y[i + 1]);
    }
    draw_braided_segment(w.pivot_x[last], w.pivot_y[last], w.x, w.y);

    // Metallic anchor claw at the hook point.
    let nx = if w.n > 1 { w.pivot_x[1] } else { w.x };
    let ny = if w.n > 1 { w.pivot_y[1] } else { w.y };
    draw_anchor_claw(w.pivot_x[0], w.pivot_y[0], nx, ny);

    // Crisp glowing corner wrap pivots when enabled.
    if pivots {
        for i in 1..w.n {
            let px = w.pivot_x[i];
            let py = w.pivot_y[i];
            ell(px, py, 3.4, 3.4, "rgba(12,16,32,0.72)");
            ring_w(px, py, 2.9, "#ffd94a", 1.1);
            ell(px, py, 1.3, 1.3, "#fff6b8");
        }
    }
}

// The scarf trails velocity. The grip always reaches along the last free segment.
fn acrobat(t: f64) {
    let drag = clamp(w.vx*0.045,-7.0,7.0);
    let lift = clamp(w.vy*0.03,-4.0,4.0);
    save();
    translate(w.x,w.y);
    if w.ground { ell(0,3,4,0.7,"#100e27"); }
    let tail = -w.face*4-drag;
    let wave = sin(15*t);
    quad(0,-2,tail,-lift+wave-2,tail*1.6,-lift-wave-3,tail,1-lift+wave,"#ff334d");
    tri(0,0,tail,-lift+wave,tail*1.25,3-lift,"#cf2043");
    for i in 2 {
        let sign = i*2-1;
        let foot = sign*1.8-drag*0.45;
        let y = if w.ground { 2.2 } else { 3.2+sign*sin(12*t)-abs(drag)*0.25 };
        line_w(0,0,foot,y,"#100f27",2.0);
        line_w(foot,y,foot+w.face*0.75,y,"#f0ab54",1.3);
    }
    ell(0,-0.5,2.8,2.6,"#291c40");
    if w.n>0 {
        let a = atan2(w.pivot_y[w.n-1]-w.y,w.pivot_x[w.n-1]-w.x);
        let x = cos(a)*5.7;
        let y = sin(a)*5.7;
        line_w(0,0,x,y,"#201731",2.3);
        ell(x,y,1.4,1.4,"#ffe7b0");
    }
    rotate(drag*0.055);
    scale(w.face,1);
    // Owl hood and two swept tufts.
    tri(-4,-4,-5.1,-9,0,-6,"#ffbd50");
    tri(1,-6,4.1,-8.7,3.7,-3,"#ffbd50");
    ell(0,-4,4.35,3.95,"#e87925");
    ell(0,-4.7,4.1,3.2,"#ffbf43");
    ell(0.7,-3.6,3.7,2.45,"#180f2c");
    for i in 2 { ell(-0.15+2.7*i,-3.6,0.57,1.26,"#d1ffff"); }
    tri(-3,-7,2,-7,0.6,-5.4,"#fff2b6");
    line_w(-2.2,-0.9,2.3,-0.6,"#ff3e39",1.4);
    restore();
}

export "ninja-rope" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wrap = toggle("wrap");
    let pivots = toggle("pivots");
    let pump = number_control("pump", 1);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), pump, wrap);
    }

    draw_world_scenery(sim_time());
    draw_motion_trail();

    if w.n > 0 {
        draw_rope(pivots);
    } else {
        // Aim guide line showing where the next grappling shot fires.
        let n = hypot(w.face * 0.5, -1.0);
        let ex = w.x + w.face * 0.5 / n * 16.0;
        let ey = w.y - 1.0 / n * 16.0;
        line_w(w.x, w.y, ex, ey, "rgba(14,20,38,0.6)", 1.6, 1.6, 1.6);
        line_w(w.x, w.y, ex, ey, "#fff4b8", 0.9, 1.6, 1.6);
        ring_w(ex, ey, 1.6, "#ff4d5a", 0.8);
    }
    acrobat(sim_time());

    // Clean top-right pill readout for wrap mode & corner count.
    opacity(0.78);
    round_rect(116.5, 8.0, 40.5, 9.0, 1.8, "#0d1629");
    opacity(1.0);
    box(116.5, 8.0, 40.5, 9.0, if wrap { "#6ee655" } else { "#ff8866" });
    if wrap {
        label("WRAPS", 120.0, 10.4, "#b8d6ff", 3.6);
        label_number(max(0, w.n - 1) as f64, 0, 153.5, 10.4, "#ffe25c", 3.8, 2);
    } else {
        label("NO WRAP", 136.8, 10.4, "#ff9980", 3.6, 1);
    }
}
