namespace procedural_legs_lesson;
import stage;
import kit;
import std;
import math;

// Rain World-inspired procedural IK locomotion:
// No walk cycle. Each foot stays planted on the steel deck until its
// home spot drifts past `distance`, then lifts and steps ahead while two-bone IK bends
// every articulated leg in real time.

let LOOP = 20.0;
let SPEED = 36.0;
let MAXL = 12;
let BONE = 13.0;        // each of the two leg bones
let STEP_TIME = 0.17;   // seconds a foot spends in the air

struct World {
    x: f64 = 80, y: f64 = 50, vx: f64 = 0, vy: f64 = 0, heading: f64 = 0,
    fx: f64[12] = [0.0; 12],      // where each foot is planted
    fy: f64[12] = [0.0; 12],
    sx: f64[12] = [0.0; 12],      // where the step started
    sy: f64[12] = [0.0; 12],
    tx: f64[12] = [0.0; 12],      // where it will land
    ty: f64[12] = [0.0; 12],
    air: f64[12] = [-1.0; 12],    // how far through a step, 0 to 1, or -1 on the ground
    dots_x: f64[160] = [0.0; 160],
    dots_y: f64[160] = [0.0; 160],
    dots_t: f64[160] = [-99.0; 160],
    next_dot: i64 = 0,
}
var w = World {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;
var pairs = 3;

// Where leg `i` lives on the body, and where its foot would like to be, both in the body's
// own frame (x ahead, y to the side). The first half of the legs are on the left.
fn side_of(i: i64) -> f64 { return if i < pairs { -1.0 } else { 1.0 }; }
fn slot_of(i: i64) -> f64 { return (i % pairs) - (pairs - 1) / 2.0; }

fn to_world(lx: f64, ly: f64) -> f64, f64 {
    let c = cos(w.heading);
    let s = sin(w.heading);
    return w.x + lx * c - ly * s, w.y + lx * s + ly * c;
}

fn hip_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 4.0, side_of(i) * 5.0);
}

fn home_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 9.0 + 2.0, side_of(i) * 19.0);
}

fn restart() {
    w = World {};
    for i in MAXL {
        let hx, hy = home_of(i);
        w.fx[i] = hx;
        w.fy[i] = hy;
    }
}

// Nobody playing: follow a figure of eight. Pointing at the picture steers toward the pointer instead.
fn replay() -> Input {
    var dx = 0.0;
    var dy = 0.0;
    if aiming && !playing() {
        dx = aim_x - w.x;
        dy = aim_y - w.y;
    } else {
        let t = sim_time();
        dx = 80 + 52 * sin(0.4 * t) - w.x;
        dy = 50 + 26 * sin(0.8 * t) - w.y;
    }
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp((d - 4) / 8, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn lay_dot(x: f64, y: f64) {
    w.dots_x[w.next_dot] = x;
    w.dots_y[w.next_dot] = y;
    w.dots_t[w.next_dot] = sim_time();
    w.next_dot = (w.next_dot + 1) % 160;
}

fn step(ctrl: Pad, reach: f64, stepping: bool) {
    // The body glides toward where the controls point, and turns to face the way it goes.
    w.vx = approach(w.vx, ctrl.x * SPEED, 160 * STEP);
    w.vy = approach(w.vy, ctrl.y * SPEED, 160 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 26.0, 134.0);
    w.y = clamp(w.y + w.vy * STEP, 24.0, 76.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 4 {
        let want = atan2(w.vy, w.vx);
        w.heading = w.heading + angle_delta(w.heading, want) * min(1.0, 5 * STEP);
    }

    for i in pairs * 2 {
        let hx, hy = home_of(i);
        if !stepping {
            // No stepping: the foot is simply glued to its home, so it drags along.
            w.fx[i] = hx;
            w.fy[i] = hy;
            w.air[i] = -1.0;
            continue;
        }
        if w.air[i] >= 0 {
            // In the air: slide from the start to the landing spot, and land.
            w.air[i] = w.air[i] + STEP / STEP_TIME;
            let u = min(w.air[i], 1.0);
            let e = u * u * (3 - 2 * u);
            w.fx[i] = w.sx[i] + (w.tx[i] - w.sx[i]) * e;
            w.fy[i] = w.sy[i] + (w.ty[i] - w.sy[i]) * e;
            if w.air[i] >= 1 {
                w.air[i] = -1.0;
                lay_dot(w.fx[i], w.fy[i]);
            }
        } else {
            // On the ground: step when the home spot has got `reach` away. Legs are in two
            // groups, and one group never steps while the other is in the air.
            let far = hypot(hx - w.fx[i], hy - w.fy[i]);
            let ax, ay = hip_of(i);
            let stretched = hypot(w.fx[i] - ax, w.fy[i] - ay) > BONE * 1.85;
            let mine = (i % pairs + (if side_of(i) > 0 { 1 } else { 0 })) % 2;
            var blocked = false;
            for j in pairs * 2 {
                let theirs = (j % pairs + (if side_of(j) > 0 { 1 } else { 0 })) % 2;
                if w.air[j] >= 0 && theirs != mine { blocked = true; }
            }
            if (far > reach && !blocked) || stretched {
                w.sx[i] = w.fx[i];
                w.sy[i] = w.fy[i];
                // Land a little ahead of home, in the direction of travel.
                w.tx[i] = hx + w.vx * 0.12;
                w.ty[i] = hy + w.vy * 0.12;
                w.air[i] = 0;
            }
        }
    }
}

fn angle_delta(from: f64, to: f64) -> f64 {
    var d = to - from;
    while d > PI { d = d - 2 * PI; }
    while d < -PI { d = d + 2 * PI; }
    return d;
}

// The knee is on the perpendicular bisector of the hip-foot line. Bend
// toward the sky in the vertical plane that contains both endpoints.
fn leg(i: i64, z: f64) {
    let ax, ay = hip_of(i);
    let x = w.fx[i];
    let y = w.fy[i];
    let foot = 1.0 + 4.0 * sin(PI * max(0.0, w.air[i]));
    let flat = max(0.01, hypot(x - ax, y - ay));
    let d = hypot(flat, foot - z);
    let h = sqrt(max(0.0, BONE * BONE - d * d * 0.25));
    let u = 0.5 + h * (z - foot) / (flat * d);
    let kx = ax + u * (x - ax);
    let ky = ay + u * (y - ay);
    let kz = (z + foot) * 0.5 + h * flat / d;

    rod3(ax, ay, z, kx, ky, kz, 1.97, "#ff9926");
    rod3(kx, ky, kz, x, y, foot, 1.0, "#b2c8ce", METAL);
    rod3(kx, ky, kz, kx + (x-kx)*0.63, ky + (y-ky)*0.63, kz + (foot-kz)*0.63, 1.52, "#253142", METAL);
    shape3(BALL, kx, ky, kz, 5, 5, 5, "#303548", METAL);
    shape3(DRUM, kx, ky, kz+2.2, 2.8, 2.8, 0.7, "#ffce62");
    shape3(DRUM, x, y, foot, 3.8, 3.8, 2, "#182035");
    shape3(DRUM, x, y, foot+1, 3.6, 3.6, 0.6, if w.air[i] < 0 { "#60ffe2" } else { "#ff7338" }, NEON);
}

fn walker(t: f64) {
    let z = 6.0 + 0.45 * sin(t*18) * hypot(w.vx,w.vy) / SPEED;
    for i in pairs * 2 { leg(i, z); }
    let length = 4.0 * pairs + 4;
    push3(w.x, w.y, z, w.heading);
    shape3(ROUND, 0, 0, 0, length, 11, 6, "#242c40", METAL);
    shape3(ROUND, -2, 0, 3, length-3, 10.6, 5.5, "#f47921");
    for i in 3 {
        shape3(ROUND, -length*0.5+1+i*1.7, 0, 5.7, 1, 6, 0.54, "#512937");
    }
    let front = length*0.5-2;
    shape3(ROUND, front, 0, 3, 7, 12, 6, "#ffe4ac");
    shape3(ROUND, front+2.4, 0, 3.5, 4, 10, 4, "#192031");
    for i in 2 {
        shape3(BALL, front+4, i*4-2, 4.4, 2, 2.8, 2.3, "#71ffe6", NEON);
    }
    rod3(-3, -3, 5, -5, -3, 12, 0.35, "#17243b");
    shape3(BALL, -5, -3, 12, 2, 2, 2, "#ff4023", NEON);
    pop3();
}

fn deck() {
    shape3(BLOCK,80,50,-2,270,190,3,"#13182a");
    for i in 12 {
        for j in 9 {
            let x = i*22-41;
            let y = j*22-38;
            shape3(BLOCK,x,y,-0.6,21.8,21.8,1.2,if (i+j)%2==0 { "#39485d" } else { "#415167" }, METAL);
            shape3(DRUM,x-9,y-9,0,1.3,1.3,0.2,"#21283a");
            if j == 2 || j == 6 {
                shape3(BLOCK,x,y,0,22,3,0.3,"#172337");
                shape3(BLOCK,x,y,0.2,15,0.6,0.1,"#69cbef",NEON);
            }
        }
    }
    for i in 160 {
        let age = sim_time() - w.dots_t[i];
        if age < 1.25 {
            let d = 2.5 - 2*age;
            shape3(DRUM,w.dots_x[i],w.dots_y[i],0.3,d,d,0.1,"#48c1c8",NEON);
        }
    }
}

export "procedural-legs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stepping = toggle("stepping");
    let reach = number_control("distance", 7);
    let count = clamp(number_control("legs", 3), 2.0, 6.0) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset || count != pairs {
        pairs = count;
        restart();
    }
    scene3(time,0,1.06,1.42,"#182136","#264761",80+(w.x-80)*0.46,50+(w.y-50)*0.74,4);
    aiming = hover;
    aim_x = pick3(0,px,py);
    aim_y = pick3(1,px,py);
    for i in steps { step(tick(replay()), reach, stepping); }
    deck();
    walker(sim_time());
    finish3();
    if toggle("homes") {
        for i in pairs*2 {
            let hx, hy = home_of(i);
            let x = screen3(0,hx,hy,0);
            let y = screen3(1,hx,hy,0);
            line_w(x,y,screen3(0,w.fx[i],w.fy[i],0),screen3(1,w.fx[i],w.fy[i],0),"#ffe994",0.48,1,1);
            ring_w(x,y,2.1,"#ffe994",0.55);
        }
    }
}
