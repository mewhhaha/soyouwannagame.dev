namespace air_strafing_lesson;
import stage;
import kit;
import std;
import math;

// The air-acceleration rule of the Quake movement code. It never limits how fast you
// are going. It only limits how fast you are going ALONG the direction you push, and
// that limit is tiny (30). Push at a right angle to your velocity and you may always
// add a little more, and every turn of the view moves the push round the corner again.
// Speeds are in Quake-style units per second; one stage unit is 10 of them.

let LOOP = 12.0;
let RUN = 320.0;        // top speed on the ground
let WISH_CAP = 30.0;    // the air rule treats your push as if it were no faster than this
let SCALE = 0.1;        // stage units per simulation unit
let CX = 41.0;
let CY = 29.0;

struct Dot { x: f64 = 0, y: f64 = 0 }
struct World {
    x: f64 = 0, y: f64 = 0, vx: f64 = RUN, vy: f64 = 0,
    view: f64 = 0,           // where the player is looking, in radians
    t: f64 = 0,
    wish: bool = false,      // pushing this step
    trail: Dot[40] = [Dot {}; 40], head: i64 = 0,
    graph: f64[148] = [0.0; 148], upto: i64 = 0,
}
var w = World {};

fn speed_of() -> f64 { return hypot(w.vx, w.vy); }

// How fast the view may turn. Fast enough to keep the push square to the velocity,
// which swings round more slowly the faster you go.
fn turn_rate(accel: f64) -> f64 {
    return clamp(1.4 * accel * WISH_CAP / max(speed_of(), 150.0), 0.5, 3.5);
}

// Nobody playing: hold the push and keep the view about 85 degrees off the velocity.
// That is the angle where the rule lets the most speed through.
fn pilot(accel: f64) -> Input {
    let v = speed_of();
    let ideal = acos(clamp((WISH_CAP - accel * WISH_CAP * STEP) / v, 0.0, 1.0));
    let want = atan2(w.vy, w.vx) + ideal;
    let off = atan2(sin(want - w.view), cos(want - w.view));
    return Input { x: clamp(off / (turn_rate(accel) * STEP), -1.0, 1.0), y: -1 };
}

fn step(ctrl: Pad, accel: f64, cap: bool) {
    w.view += ctrl.x * turn_rate(accel) * STEP;
    w.wish = ctrl.y < 0;
    if w.wish {
        let dx = cos(w.view);
        let dy = sin(w.view);
        // The whole trick: only the speed along the push is measured against the limit.
        let along = w.vx * dx + w.vy * dy;
        let room = WISH_CAP - along;
        if room > 0 {
            let gain = min(accel * WISH_CAP * STEP, room);
            w.vx += dx * gain;
            w.vy += dy * gain;
        }
    }
    // The comparison: a plain top speed on everything.
    let v = speed_of();
    if cap && v > RUN {
        w.vx = w.vx * RUN / v;
        w.vy = w.vy * RUN / v;
    }
    w.x += w.vx * STEP;
    w.y += w.vy * STEP;
    w.t += STEP;
    let col = min(147, floor(w.t / LOOP * 148) as i64);
    w.graph[col] = speed_of();
    w.upto = col;
    if floor(w.t * 20) as i64 != floor((w.t - STEP) * 20) as i64 {
        w.trail[w.head] = Dot { w.x, w.y };
        w.head = (w.head + 1) % 40;
    }
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    let len = hypot(dx, dy);
    if len < 1 { return; }
    let ux = dx / len;
    let uy = dy / len;
    let tx = x + dx;
    let ty = y + dy;
    line(x, y, tx, ty, color);
    line(tx, ty, tx - ux * 3 + uy * 1.8, ty - uy * 3 - ux * 1.8, color);
    line(tx, ty, tx - ux * 3 - uy * 1.8, ty - uy * 3 + ux * 1.8, color);
}

fn gy(speed: f64) -> f64 { return 96 - (clamp(speed, 250.0, 700.0) - 250) / 450 * 21; }

// The camera rides the simulated position and looks along the push direction.
// Painted seams are fixed in the world so sideways velocity is visible.
fn arena() {
    let a = w.view;
    let x = w.x*SCALE;
    let y = w.y*SCALE;
    let pitch = 0.29;
    let reach = 40*cos(pitch);
    scene3(w.t,-PI/2-a,pitch,2,"#411463","#ff803b",
           x+reach*cos(a),y+reach*sin(a),8-40*sin(pitch),40);
    for i in 60 {
        let b = i*PI/30;
        let h = 16+scenic_seed(i)*57;
        push3(x+211*cos(b),y+211*sin(b),0,b);
        shape3(BLOCK,0,0,h/2,24,20,h,"#372459");
        shape3(BLOCK,-12,6,h/2,1,1.8,h,"#ff5070",NEON);
        for j in 4 {
            shape3(BLOCK,-12,0,h-4-j*4,1,17,1.3,"#a067ff",NEON);
        }
        pop3();
    }
    shape3(BLOCK,x,y,-1.7,480,480,3,"#2b2d57",METAL);
    for i in 289 {
        let u = (floor(x/20)+i%17-8)*20;
        let v = (floor(y/20)+i/17-8)*20;
        if (u-x)*cos(a)+(v-y)*sin(a) < -16 { continue; }
        shape3(BLOCK,u,v,-0.5,19.86,19.86,1,"#313d63",METAL);
        shape3(BLOCK,u,v+9.5,0.02,16,0.38,0.06,"#36e8ff",NEON);
        shape3(BLOCK,u+9.5,v,0.02,0.38,16,0.06,"#ab6af6",NEON);
        shape3(BLOCK,u+7,v+7,0.03,1.7,1.7,0.08,"#ffcb36",NEON);
    }
    // Wrist guards framing the view.
    push3(x,y,8,a);
    for j in 2 {
        let s = 2*j-1;
        push3(9+0.25*sin(w.t*6)*s,s*6.6,-4.54+0.15*s*cos(w.t*6),-0.45*s,0,-0.38);
        shape3(ROUND,0,0,0,5,2.4,2.1,"#20213b");
        shape3(ROUND,0,0,0.2,3.2,2.6,2.4,"#ec501b",METAL);
        shape3(ROUND,1,0,0.3,0.5,2.75,2.5,"#ffd854",NEON);
        for k in 4 {
            shape3(ROUND,2.6,k*0.52-0.78,0.24,2.1,0.48,1.25,"#252338");
        }
        pop3();
    }
    pop3();
    finish3();
    ring_w(80,34,2,WHITE,0.5);
    ell(80,34,0.48,0.48,WHITE);
    ell(CX,CY,26,26,"rgba(10,11,30,0.82)");
    ring_w(CX,CY,26,SKY,0.45);
    round_rect(131,2,26,10,2,"rgba(10,11,30,0.84)");
}

export "air-strafing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let accel = number_control("accel", 10);
    let cap = toggle("cap");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot(accel)), accel, cap);
    }

    arena();
    // Where you have been.
    for k in 40 {
        let d = w.trail[(w.head + k) % 40];
        if w.t > 0.05 * (40 - k) {
            let a = 0.1 + 0.5 * k / 40.0;
            opacity(a);
            let sx = CX + (d.x - w.x) * SCALE;
            let sy = CY + (d.y - w.y) * SCALE;
            if hypot(sx-CX,sy-CY) < 25 { ell(sx, sy, 0.9, 0.9, WHITE); }
        }
    }
    opacity(1);

    // The ring is the ground speed. A velocity arrow that pokes out of it is going faster than you can run.
    ring(CX, CY, RUN * SCALE * 0.39, "#9299c0", 2, 2);
    let v = speed_of();
    arrow(CX, CY, w.vx * SCALE * 0.39, w.vy * SCALE * 0.39, MINT);
    if w.wish { arrow(CX, CY, cos(w.view) * 14, sin(w.view) * 14, GOLD); }
    ell(CX, CY, 3.2, 3.2, SKY);
    ell(CX + cos(w.view) * 1.6, CY + sin(w.view) * 1.6, 1.2, 1.2, WHITE);

    // The speed over time, against the ground speed.
    rect(0, 70, 160, 30, BG2);
    line(6, gy(RUN), 154, gy(RUN), "#555c80", 2, 2);
    label("run speed", 154, gy(RUN) - 5.5, "#8d93b8", 3.6, 2);
    var prev = gy(w.graph[0]);
    for i in 148 {
        if i > 0 && i <= w.upto {
            let cur = gy(w.graph[i]);
            line(6 + i - 1, prev, 6 + i, cur, MINT);
            prev = cur;
        }
    }
    label("speed", 6, 71.5, MINT, 4);
    label_number(floor(v), 0, 154, 3, WHITE, 6, 2);
    rect(14,58,51,9,"#14162e");
    label("velocity", 17, 60, MINT, 4);
    label("push", 49, 60, GOLD, 4);
    signal_jump(clock.prev.jump);
}
