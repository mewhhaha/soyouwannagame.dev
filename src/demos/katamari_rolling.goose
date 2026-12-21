namespace katamari_rolling_lesson;
import stage;
import kit;
import std;
import math;

// A sticky ball seen from above. Anything that touches it and is small enough sticks to it and
// makes it bigger. Bigger things only bump it. Each stuck thing remembers where on the ball it
// is, so the ball's turning carries it round, and the ball's outline becomes the things on it.

let LOOP = 20.0;
let COUNT = 300;       // things lying around
let MAXSTUCK = 260;
let START_R = 4.0;
let GROWTH = 4.5;      // how much each thing adds: the ball's volume grows by this times the thing's volume
let WORLD = 330.0;     // the field is this far from the middle in every direction

let COLS = ["#ff5268", "#ffd447", "#36d98c", "#52a8ff", "#ff74a8", "#6be8d4", "#ff9f42", "#b88cff"];

struct Thing { x: f64 = 0, y: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, taken: bool = false, shake: f64 = 0, turn: f64 = 0 }
// A thing on the ball: a direction on the ball's surface (in the ball's own frame, so it turns
// with the ball), how far from the middle it sits, and what it is.
struct Stuck { nx: f64 = 0, ny: f64 = 0, nz: f64 = 0, d: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, turn: f64 = 0 }

struct World {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0,
    r: f64 = 4,
    heading: f64 = 0,      // smooth visual push angle for the robot behind the ball
    pwalk: f64 = 0,        // accumulated push stride for the robot’s leg animation
    // How the ball is turned: three columns say where its own x, y and z axes point in the world.
    m: f64[9] = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
    things: Thing[300] = [Thing {}; 300],
    stuck: Stuck[260] = [Stuck {}; 260],
    nstuck: i64 = 0,
    eaten: i64 = 0,
    target: i64 = -1,
    zoom: f64 = 1,
    bump: f64 = 0,
}
var w = World {};
var seed: i64 = 4242;

fn random() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return seed / 2147483648.0;
}

fn build_field() {
    seed = 4242;
    for i in COUNT {
        // Small things lie near the start, bigger things further out.
        let far = random();
        let dist = 16 + 300 * far * far;
        let a = random() * 2 * PI;
        let grow = clamp(dist / 260.0 * (0.3 + 0.9 * random()), 0.0, 1.0);
        let s = 1.5 + 55 * grow * grow + 3 * random();
        var kind = 0;
        let pick = random();
        if s < 3.5 { kind = if pick < 0.5 { 0 } else { 1 }; }
        else if s < 8 { kind = if pick < 0.34 { 2 } else if pick < 0.67 { 3 } else { 0 }; }
        else if s < 15 { kind = if pick < 0.34 { 5 } else if pick < 0.67 { 4 } else { 2 }; }
        else { kind = if pick < 0.4 { 6 } else if pick < 0.7 { 7 } else { 5 }; }
        w.things[i] = Thing { cos(a) * dist, sin(a) * dist, s, kind, (random() * 8) as i64, false, 0, random() * 6.28 };
    }
}

// Turn the ball by `angle` about the horizontal axis (ax, ay). The ball turns the way a ball
// rolls on the floor: the top moves the way the ball is going.
fn turn_ball(ax: f64, ay: f64, angle: f64) {
    let c = cos(angle);
    let s = sin(angle);
    let t = 1 - c;
    let r00 = c + ax * ax * t;
    let r01 = ax * ay * t;
    let r02 = ay * s;
    let r11 = c + ay * ay * t;
    let r12 = -ax * s;
    let old = w.m;
    var next = [0.0; 9];
    // next = rotation x old, one column of the ball's frame at a time.
    for col in 3 {
        let ox = old[col * 3];
        let oy = old[col * 3 + 1];
        let oz = old[col * 3 + 2];
        next[col * 3] = r00 * ox + r01 * oy + r02 * oz;
        next[col * 3 + 1] = r01 * ox + r11 * oy + r12 * oz;
        next[col * 3 + 2] = -r02 * ox - r12 * oy + c * oz;
    }
    w.m = next;
}

// Where a direction fixed on the ball points in the world right now.
fn world_dir(nx: f64, ny: f64, nz: f64) -> f64[3] {
    return [w.m[0] * nx + w.m[3] * ny + w.m[6] * nz,
            w.m[1] * nx + w.m[4] * ny + w.m[7] * nz,
            w.m[2] * nx + w.m[5] * ny + w.m[8] * nz];
}

// The size rule. A thing sticks when it is smaller than this fraction of the ball's width.
fn can_stick(s: f64, ratio: f64, rule: bool) -> bool {
    return !rule || s <= ratio * 2 * w.r;
}

fn step(ctrl: Pad, ratio: f64, rule: bool) {
    // Steer, with a little slide, and a top speed that grows with the ball so it feels the same on screen.
    let top = 28 + 3.4 * w.r;
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    w.vx = approach(w.vx, ctrl.x / len * top, top * 3.2 * STEP);
    w.vy = approach(w.vy, ctrl.y / len * top, top * 3.2 * STEP);
    w.x = clamp(w.x + w.vx * STEP, -WORLD, WORLD);
    w.y = clamp(w.y + w.vy * STEP, -WORLD, WORLD);
    let speed = hypot(w.vx, w.vy);
    if speed > 0.5 {
        turn_ball(-w.vy / speed, w.vx / speed, speed * STEP / w.r);
        let want = atan2(w.vy, w.vx);
        var d = want - w.heading;
        while d > PI { d -= 2 * PI; }
        while d < -PI { d += 2 * PI; }
        w.heading += clamp(d, -10.0 * STEP, 10.0 * STEP);
        w.pwalk += speed * STEP / max(3.5, w.r * 0.45);
    }
    w.bump = max(0.0, w.bump - STEP);

    for i in COUNT {
        var t .= w.things[i];
        t.shake = max(0.0, t.shake - STEP);
        if t.taken { continue; }
        let dx = t.x - w.x;
        let dy = t.y - w.y;
        let d = hypot(dx, dy);
        if d >= w.r + t.s / 2 { continue; }
        if can_stick(t.s, ratio, rule) {
            // Stick: remember the direction in the ball's own frame, by turning the world
            // direction back through the ball's current turn.
            let nx = dx / max(d, 0.01);
            let ny = dy / max(d, 0.01);
            let nz = -0.2;
            let norm = sqrt(nx * nx + ny * ny + nz * nz);
            let wx = nx / norm;
            let wy = ny / norm;
            let wz = nz / norm;
            if w.nstuck < MAXSTUCK {
                w.stuck[w.nstuck] = Stuck {
                    w.m[0] * wx + w.m[1] * wy + w.m[2] * wz,
                    w.m[3] * wx + w.m[4] * wy + w.m[5] * wz,
                    w.m[6] * wx + w.m[7] * wy + w.m[8] * wz,
                    w.r + t.s * 0.12, t.s, t.kind, t.hue, t.turn };
                w.nstuck += 1;
            }
            t.taken = true;
            w.eaten += 1;
            // The ball's volume grows by the thing's volume. A pea is nothing; a crate is a lot.
            let tr = t.s / 2;
            w.r = cbrt(w.r * w.r * w.r + GROWTH * tr * tr * tr);
        } else {
            // Too big: push the ball back out and bounce it off.
            let nx = (w.x - t.x) / max(d, 0.01);
            let ny = (w.y - t.y) / max(d, 0.01);
            let over = w.r + t.s / 2 - d;
            w.x = clamp(w.x + nx * over, -WORLD, WORLD);
            w.y = clamp(w.y + ny * over, -WORLD, WORLD);
            let into = w.vx * nx + w.vy * ny;
            if into < 0 {
                w.vx -= 1.35 * into * nx;
                w.vy -= 1.35 * into * ny;
                if into < -8 { t.shake = 0.35; w.bump = 0.25; }
            }
        }
    }
}

// Nobody playing: roll toward the nearest thing that will stick, and keep going.
fn replay() -> Input {
    let ratio = number_control("ratio", 0.5);
    let rule = toggle("rule");
    var best = -1;
    var best_d = 1000000.0;
    // Keep the current target while it is still there and still small enough.
    let cur = w.target;
    if cur >= 0 && !w.things[cur].taken && can_stick(w.things[cur].s, ratio, rule) {
        best = cur;
    } else {
        for i in COUNT {
            let t = w.things[i];
            // With the rule off everything sticks, so go for the big things to show it.
            if !t.taken && can_stick(t.s, ratio, rule) && (rule || t.s > 8) {
                let d = hypot(t.x - w.x, t.y - w.y);
                if d < best_d { best_d = d; best = i; }
            }
        }
    }
    w.target = best;
    if best < 0 { return Input {}; }
    let t = w.things[best];
    let dx = t.x - w.x;
    let dy = t.y - w.y;
    let d = max(hypot(dx, dy), 0.001);
    return Input { x: dx / d, y: dy / d };
}

// Pickups share one model on the ground and on the rotating surface.
// Local units are fractions of the item's diameter.
fn toy(kind: i64, hue: i64) {
    let c = COLS[hue%8];
    if kind == 0 {
        shape3(ROUND,0,0,0,0.82,0.82,0.82,c);
        shape3(DRUM,0,0,0.42,0.46,0.46,0.18,c);
    } else if kind == 1 {
        shape3(HEX,0,0,0,0.84,0.23,0.23,"#ffbd33",0,0,0,PI/2);
        shape3(CONE,0.45,0,0,0.23,0.23,0.24,"#ffeda1",0,0,0,PI/2);
        shape3(DRUM,-0.43,0,0,0.24,0.24,0.2,"#ff5a77",0,0,0,PI/2);
    } else if kind == 2 {
        shape3(ROUND,0,0,0,0.83,0.78,0.76,c);
        shape3(BLOCK,0,0,0.34,0.88,0.84,0.17,c);
        shape3(BLOCK,0,0,0.02,0.13,0.85,0.83,"#fff4c4");
        shape3(BLOCK,0,0,0.02,0.89,0.13,0.84,"#fff4c4");
    } else if kind == 3 {
        shape3(BLOCK,0,0,-0.38,0.7,0.7,0.12,"#f45730");
        shape3(CONE,0,0,0,0.65,0.65,0.96,"#ff551f");
        shape3(DRUM,0,0,0,0.38,0.38,0.12,WHITE);
    } else if kind == 4 {
        shape3(BALL,0,0,0,0.91,0.91,0.91,c);
        shape3(DRUM,0,0,0,0.92,0.92,0.15,"#ffefb5");
    } else if kind == 5 {
        shape3(ROUND,0,0,0,1,0.57,0.29,c);
        shape3(ROUND,-0.07,0,0.18,0.53,0.5,0.31,"#28516c",METAL);
        shape3(BLOCK,-0.07,0,0.34,0.45,0.48,0.05,c);
        for i in 2 {
            for j in 2 {
                shape3(DRUM,i*0.6-0.3,j*0.56-0.28,-0.11,0.29,0.29,0.12,INK,0,0,PI/2);
            }
        }
    } else if kind == 6 {
        pine3(0,0,-0.42,0.067);
    } else {
        lodge3(0,0,-0.4,0.067,c);
    }
}

fn base_height(kind: i64) -> f64 {
    return [0.41,0.12,0.38,0.44,0.455,0.255,0.42,0.4][kind];
}

fn draw_world(ratio: f64, rule: bool, time: f64) {
    // Keep the shadows and the camera local as the ball grows.
    let z = w.zoom*1.65;
    let r = w.r*z;
    scene3(time,0,0.84,1,"#8acfe2","#ffe2a2",0,0,r*0.58,183);
    shape3(BLOCK,0,0,-3,450,560,5.9,"#81cdb4",GRAIN);
    let tile = 42*z;
    let cells = (floor(180/tile) as i64)+2;
    for i in -cells..cells+1 {
        let x = (floor(w.x/42)+i)*tile-w.x*z;
        let y = (floor(w.y/42)+i)*tile-w.y*z;
        shape3(BLOCK,x,0,0,0.35,520,0.04,"#b6dfba");
        shape3(BLOCK,0,y,0,440,0.35,0.04,"#b6dfba");
    }
    for i in COUNT {
        let t = w.things[i];
        if t.taken { continue; }
        let x = (t.x-w.x)*z;
        let y = (t.y-w.y)*z;
        let size = t.s*z;
        if abs(x)>160+size || y>80+size || y < -175-size { continue; }
        let wobble = t.shake*sin(time*60)*0.46;
        push3(x,y,size*base_height(t.kind),t.turn,wobble,0,size);
        toy(t.kind,t.hue);
        pop3();
        if can_stick(t.s,ratio,rule) && hypot(x,y)<r+18 {
            shape3(DRUM,x,y,0.09,size+1.6,size+1.6,0.08,"#fff7bc",NEON);
        }
    }
    shape3(BALL,0,0,r,2*r,2*r,2*r,if w.bump>0 { "#ff7853" } else { "#166dde" });
    for i in 20 {
        let v = (i+0.5)*0.1-1;
        let h = sqrt(1-v*v);
        let n = world_dir(h*cos(i*2.4),h*sin(i*2.4),v);
        shape3(BALL,r*n[0],r*n[1],r*(1+n[2]),r*0.34,r*0.34,r*0.34,"#ffdc45");
    }
    for i in w.nstuck {
        let t = w.stuck[i];

        let n = world_dir(t.nx,t.ny,t.nz);
        let d = max(t.d,w.r-t.s*0.08)*z;
        push3(n[0]*d,n[1]*d,r+n[2]*d,atan2(n[1],n[0]),0,acos(clamp(n[2],-1,1)),t.s*z);
        push3(0,0,0,t.turn);
        toy(t.kind,t.hue);
        pop3();
        pop3();
    }
    let behind = r+3.2;
    push3(-cos(w.heading)*behind,-sin(w.heading)*behind,0,w.heading-PI/2,0,0,0.77);
    bot3(w.pwalk,"#ff6035");
    pop3();
    finish3();
}

export "katamari-rolling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ratio = number_control("ratio", 0.5);
    let rule = toggle("rule");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.r = START_R;
        build_field();
    }
    for i in steps {
        step(tick(replay()), ratio, rule);
        // The camera pulls back as the ball grows.
        w.zoom += (14 / (w.r + 10) - w.zoom) * min(1.0, 2.2 * STEP);
    }

    draw_world(ratio, rule, time);
    round_rect(3.5, 3.0, 62.0, 13.5, 2.4, "rgba(12,16,28,0.86)");
    box(3.7, 3.2, 61.6, 13.1, "rgba(148,242,126,0.55)");
    label("DIAMETER", 7.0, 4.8, "#9ef584", 3.3);
    label_number(w.r * 5.0, 0, 54.0, 4.4, "#ffe45e", 4.2, 2);
    label("cm", 62.5, 5.1, "#ffe45e", 3.1, 2);

    // Ball size bar + golden size-threshold needle.
    round_rect(7.0, 10.6, 54.0, 3.6, 1.2, "#1c2638");
    let bar_fill = min(54.0, w.r * 1.55);
    grad_rect(7.0, 10.8, bar_fill, 3.2, "#46e078", "#ffe45e", true);
    if rule {
        let thresh_x = 7.0 + min(54.0, w.r * 1.55 * ratio);
        rect(thresh_x - 0.7, 9.4, 1.4, 6.0, "#ff5c72");
        tri(thresh_x, 9.8, thresh_x - 1.6, 8.0, thresh_x + 1.6, 8.0, "#ffd447");
    }

    // Compact size-rule status badge (top-right).
    round_rect(114.5, 3.0, 42.0, 8.2, 2.0, "rgba(12,16,28,0.84)");
    box(114.7, 3.2, 41.6, 7.8, if rule { "rgba(255,212,71,0.55)" } else { "rgba(255,92,114,0.55)" });
    label(if rule { "SIZE RULE ON" } else { "NO SIZE LIMIT" }, 135.5, 5.1, if rule { "#ffe45e" } else { "#ff8c9a" }, 3.4, 1);
}
