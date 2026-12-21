namespace recoil_pattern_lesson;
import stage;
import kit;
import std;
import math;

// A spray pattern is a fixed list of offsets, one per bullet: shot 1 lands on the crosshair,
// shot 2 a little above it, and so on up and then left and right. Add a little noise and it
// is a path you can learn. Stop firing for a moment and the count goes back to shot 1.

let LOOP = 9.0;
let CX = 80.0;         // the bullseye, and where you start aiming
let CY = 54.0;
let GAP = 0.1;         // seconds between shots
let RESET = 0.3;       // quiet time before the pattern starts over
let HOLD = 0.95;       // how much of the kick a trained hand pulls back

struct Hole { x: f64 = 0, y: f64 = 0, spray: i64 = 0, shot: i64 = 0 }
struct World {
    t: f64 = 0,
    shot: i64 = 0,          // which bullet of the spray is next
    sprays: i64 = 0,
    idle: f64 = 9, cd: f64 = 0,
    ax: f64 = 0, ay: f64 = 0,    // where the player is aiming, relative to the bullseye
    holes: Hole[64] = [Hole {}; 64], count: i64 = 0,
    seed: i64 = 11,
    flash: f64 = 0,
}
var w = World {};

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// The pattern itself: rises quickly, flattens out, then swings left and right.
fn kick_x(shot: i64) -> f64 {
    let s = max(0.0, min(shot, 29) - 7.0);
    return -15 * sin(0.42 * s) * (1 - exp(-s / 3.0));
}
fn kick_y(shot: i64) -> f64 {
    return -46 * (1 - exp(-min(shot, 29) / 10.0));
}

// Nobody playing: two sprays, three seconds each.
fn pilot() -> Input {
    let t = w.t;
    return Input { action: (t > 0.6 && t < 3.75) || (t > 4.8 && t < 7.95) };
}

fn step(ctrl: Pad, pull: bool, spread: bool, noise: f64) {
    let firing = ctrl.action || ctrl.jump;
    if firing { w.idle = 0; } else { w.idle += STEP; }
    if w.idle > RESET { w.shot = 0; }

    if playing() {
        // The arrow keys are your hand on the mouse.
        w.ax = clamp(w.ax + ctrl.x * 45 * STEP, -30.0, 30.0);
        w.ay = clamp(w.ay + ctrl.y * 45 * STEP, -30.0, 30.0);
        if !firing && w.idle > 0.5 {
            w.ax = approach(w.ax, 0.0, 40 * STEP);
            w.ay = approach(w.ay, 0.0, 40 * STEP);
        }
    } else {
        // A trained player pulls the other way, a little behind the kick.
        let on = pull && firing;
        w.ax = approach(w.ax, if on { -kick_x(w.shot) * HOLD } else { 0.0 }, 120 * STEP);
        w.ay = approach(w.ay, if on { -kick_y(w.shot) * HOLD } else { 0.0 }, 120 * STEP);
    }

    w.cd -= STEP;
    w.flash -= STEP;
    if firing && w.cd <= 0 {
        if w.shot == 0 { w.sprays += 1; }
        var dx = kick_x(w.shot) + (rnd() - 0.5) * 2 * noise;
        var dy = kick_y(w.shot) + (rnd() - 0.5) * 2 * noise;
        if spread {
            // The comparison: no pattern, only a cone that opens up as you keep firing.
            let reach = 3 + 0.6 * min(w.shot, 29);
            let a = rnd() * 6.2832;
            let r = reach * sqrt(rnd());
            dx = cos(a) * r;
            dy = sin(a) * r - 12;
        }
        if w.count < 64 {
            w.holes[w.count] = Hole { CX + w.ax + dx, CY + w.ay + dy, w.sprays, w.shot };
            w.count += 1;
        }
        w.shot += 1;
        w.cd = GAP;
        w.flash = 0.05;
    }
    w.t += STEP;
}

// The paper sits at the camera's focus distance. A world unit there equals
// a screen unit, so impacts land at the exact offsets used by the lesson.
fn range() {
    scene3(w.t,0,0,1,"#132039","#324154",80,0,50,120);
    for j in 17 {
        shape3(BLOCK,8+j*9,-3,50,8.85,4,125,"#37465a",METAL);
        shape3(BLOCK,8+j*9,54,1,8.8,124,3,"#304255",GRAIN);
        shape3(BLOCK,8+j*9,54,104,8.8,124,3,"#1b243d");
    }
    for i in 2 {
        let s = 2*i-1;
        for j in 7 {
            let y = j*16;
            shape3(BLOCK,80+s*51,y,50,5,15.8,108,"#293449",METAL);
            shape3(BLOCK,80+s*48,y,54,1.4,12,2,"#5beeff",NEON);
            shape3(BLOCK,80+s*48,y,86,1.4,12,2,"#ff8242",NEON);
            shape3(BLOCK,80+s*48,y,22,1.4,12,7,"#ffb22e",0,0,-0.5);
        }
        shape3(BLOCK,80+s*18,1,96,2,2,12,"#f99e35",METAL);
        shape3(BLOCK,80+s*18,2,91,5,2,4,"#252630");
    }
    shape3(BLOCK,80,-0.6,50,67,1,86,"#182031");
    shape3(BLOCK,80,0,50,64,0.2,83,"#364454",GRAIN);
    for j in 4 {
        let d = 48-j*12;
        shape3(DRUM,CX,0.3+j*0.2,100-CY,d,d,0.2,if j == 3 { "#b72e32" } else if j%2 == 0 { "#687480" } else { "#283445" },0,0,PI/2);
    }
    // A spring back to rest between rounds, driven by the actual fire timer.
    let kick = clamp(w.cd/GAP,0,1);
    let lift = kick*kick;
    push3(92+w.ax*0.08,85+lift,37+lift-w.ay*0.04,-1.92,0,-0.18-lift*0.12);
    shape3(ROUND,0,0,0,22,6,6,"#1b2032",METAL);
    shape3(ROUND,5,0,1,11,6.3,4,"#d96724",METAL);
    shape3(BLOCK,5,0,3.2,17,3,1,"#132136");
    for i in 8 { shape3(BLOCK,i*1.6,0,3.9,1,3,0.6,"#607082",METAL); }
    for i in 2 {
        shape3(BLOCK,1,2*i-1,4.7,1,0.6,1.5,"#5cffff",NEON);
        shape3(BLOCK,5,3.18*(2*i-1),1.1,7,0.18,1.5,"#1b2233");
    }
    rod3(10,0,0,18,0,0,1.6,"#1b2336",METAL);
    rod3(15,0,0,18,0,0,2,"#445067",METAL);
    shape3(ROUND,9,-3,-2.5,6,5,5,"#1e2d38");
    rod3(8,-4,-3,1,-10,-10,3.1,"#547074");
    if w.flash > 0 { shape3(GEM,20,0,0,8,4,6,"#ffbf2f",NEON); }
    pop3();
    finish3();
    if w.count > 0 && w.cd > 0.01 {
        let h = w.holes[w.count-1];
        draw_frame("motion/impact.webp",floor((1-kick)*8),0,8,1,h.x-6,h.y-6,12,12);
    }
    round_rect(134,1,24,16,2,INK);
    round_rect(2,89,70,9,2,INK);
}

export "recoil-pattern" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pull = toggle("pull");
    let spread = toggle("spread");
    let noise = number_control("noise", 1.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot()), pull, spread, noise);
    }

    range();
    // Every bullet hole, and a line from each to the next in the same spray.
    for i in 64 {
        if i < w.count {
            let h = w.holes[i];
            let color = if h.spray % 2 == 1 { "#ffad59" } else { "#79ffff" };
            if i > 0 && w.holes[i - 1].spray == h.spray {
                opacity(0.45);
                line(w.holes[i - 1].x, w.holes[i - 1].y, h.x, h.y, color);
                opacity(1);
            }
        }
    }
    for i in 64 {
        if i < w.count {
            let h = w.holes[i];
            let color = if h.spray % 2 == 1 { "#ffad59" } else { "#79ffff" };
            ell(h.x, h.y, 1.5, 1.5, color);
            ell(h.x, h.y, 0.75, 0.75, "#0a0a10");
            // Number a few bullets of the spray being fired, so the order reads.
            if !pull && h.spray == w.sprays && (h.shot == 0 || h.shot == 9 || h.shot == 19 || h.shot == 29) {
                label_number(h.shot + 1, 0, h.x + 4, h.y - 6, WHITE, 4);
            }
        }
    }

    // The crosshair is where the player is aiming, not where the bullets go.
    let ax = CX + w.ax;
    let ay = CY+w.ay;
    let glow = if w.flash > 0 { WHITE } else { MINT };
    line(ax - 5, ay, ax - 2, ay, glow);
    line(ax + 2, ay, ax + 5, ay, glow);
    line(ax, ay - 5, ax, ay - 2, glow);
    line(ax, ay + 2, ax, ay + 5, glow);

    let mode = if spread { "random spread" } else if pull { "pulling against the kick" } else { "no pull" };
    label(mode, 37, 91, if pull && !spread { MINT } else { "#d6e5ff" }, 4.4, 1);
    label_number(w.shot, 0, 154, 3, WHITE, 6, 2);
    label("shot", 154, 10, "#8d93b8", 4, 2);
    signal_jump(clock.prev.jump);
}
