namespace tire_grip_lesson;
import stage;
import diorama;
import kit;
import std;
import math;

// Why a car slides, and the one line that stops it. Each step the car's velocity is split into
// two parts relative to the car: forward (along its nose) and sideways (across it). The engine
// and drag work on the forward part. Grip removes a fraction of the sideways part every step.
// Remove almost nothing and the car drifts on ice. Remove nearly all of it and it runs on rails.

let LOOP = 24.0;
let ENGINE = 62.0;
let DRAG = 1.1;          // forward speed levels off at ENGINE / DRAG
let TURN = 2.7;          // radians per second of steering at full speed
let LEFT = 52.0;         // the track is a stadium: two half circles joined by straights
let RIGHT = 108.0;
let MID = 50.0;
let LANE = 26.0;         // radius of the line the autopilot follows
let OUTER = 37.0;        // the walls
let INNER = 15.0;
let LENGTH = 2 * 56.0 + 2 * PI * 26.0;

struct Car {
    x: f64 = 52, y: f64 = 24, heading: f64 = 0, vx: f64 = 40, vy: f64 = 0,
    forward: f64 = 40, sideways: f64 = 0,    // the two parts of the velocity, kept for drawing
    path: f64 = 6, mark: i64 = 0, roll: f64 = 0,
}
var car = Car {};

// Skid marks, four rings of 128 points, one per wheel. `born` is -1 where the mark has a break.
var mark_x: f64[512] = [0.0; 512];
var mark_y: f64[512] = [0.0; 512];
var mark_born: f64[512] = [-1.0; 512];

// Passive visual tire smoke on heavy lateral slip
struct Puff { x: f64 = 0, y: f64 = 0, life: f64 = 0, r: f64 = 1.2 }
var puffs: Puff[32] = [Puff {}; 32];
var next_puff = 0;

// A point u along the racing line, going clockwise round the track.
fn lane_x(u: f64) -> f64 {
    let s = u % LENGTH;
    if s < 56 { return LEFT + s; }
    if s < 56 + PI * LANE { return RIGHT + LANE * sin((s - 56) / LANE); }
    if s < 112 + PI * LANE { return RIGHT - (s - 56 - PI * LANE); }
    return LEFT - LANE * sin((s - 112 - PI * LANE) / LANE);
}
fn lane_y(u: f64) -> f64 {
    let s = u % LENGTH;
    if s < 56 { return MID - LANE; }
    if s < 56 + PI * LANE { return MID - LANE * cos((s - 56) / LANE); }
    if s < 112 + PI * LANE { return MID + LANE; }
    return MID + LANE * cos((s - 112 - PI * LANE) / LANE);
}

fn start_over() {
    car = Car {};
    for i in 512 { mark_born[i] = -1.0; }
    for i in 32 { puffs[i] = Puff {}; }
    next_puff = 0;
}

// The autopilot steers at a point on the racing line a little ahead of the car.
fn autopilot() -> Input {
    while hypot(lane_x(car.path) - car.x, lane_y(car.path) - car.y) < 16 {
        car.path += 1.0;
    }
    let aim = atan2(lane_y(car.path) - car.y, lane_x(car.path) - car.x);
    return Input { x: clamp(angle_delta(car.heading, aim) * 2.4, -1.0, 1.0) };
}

fn step(ctrl: Pad, grip: f64) {
    let fx = cos(car.heading);
    let fy = sin(car.heading);
    // Split the velocity: how much of it is along the nose, and how much is across it.
    var forward = car.vx * fx + car.vy * fy;
    var sideways = -car.vx * fy + car.vy * fx;

    forward += (ENGINE - DRAG * forward) * STEP;
    // The whole trick: grip takes a fraction of the sideways speed away every step.
    sideways *= 1.0 - grip;

    // Put the two parts back together as a velocity in the world.
    car.vx = fx * forward - fy * sideways;
    car.vy = fy * forward + fx * sideways;
    car.forward = forward;
    car.roll += forward * STEP;
    car.sideways = sideways;

    // Steering turns the nose. It does nothing until the wheels are rolling.
    car.heading += ctrl.x * TURN * clamp(forward / 30, 0.0, 1.0) * STEP;
    car.x += car.vx * STEP;
    car.y += car.vy * STEP;

    // Walls: the outer edge of the stadium and the infield.
    let cx = clamp(car.x, LEFT, RIGHT);
    let dx = car.x - cx;
    let dy = car.y - MID;
    let d = max(hypot(dx, dy), 0.001);
    if d > OUTER - 3 || d < INNER + 3 {
        let edge = if d > OUTER - 3 { OUTER - 3 } else { INNER + 3 };
        let nx = dx / d;
        let ny = dy / d;
        car.x = cx + nx * edge;
        car.y = MID + ny * edge;
        // Lose the speed that pointed into the wall.
        let into = car.vx * nx + car.vy * ny;
        if (d > OUTER - 3 && into > 0) || (d < INNER + 3 && into < 0) {
            car.vx -= nx * into * 1.25;
            car.vy -= ny * into * 1.25;
        }
    }

    // Skid marks from all four wheels while the car is moving sideways.
    car.mark += 1;
    if car.mark % 3 == 0 {
        let on = abs(sideways) > 5.0;
        for w in 4 {
            let along = if w < 2 { 3.0 } else { -3.0 };
            let across = if w % 2 == 0 { -2.2 } else { 2.2 };
            let i = w * 128 + (car.mark / 3) % 128;
            let wx = car.x + fx * along - fy * across;
            let wy = car.y + fy * along + fx * across;
            mark_x[i] = wx;
            mark_y[i] = wy;
            mark_born[i] = if on { sim_time() } else { -1.0 };
            if on && w >= 2 && abs(sideways) > 8.5 && car.mark % 6 == 0 {
                puffs[next_puff] = Puff { wx, wy, 0.45, 1.2 };
                next_puff = (next_puff + 1) % 32;
            }
        }
    }
    for i in 32 {
        if puffs[i].life > 0 {
            puffs[i].life -= STEP;
            puffs[i].r += 4.2 * STEP;
        }
    }
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, colour: const u8[:]) {
    let len = hypot(dx, dy);
    if len < 1.5 { return; }
    let c = dx / len;
    let s = dy / len;
    let shown = min(len, 32.0);
    let ex = x + c * shown;
    let ey = y + s * shown;
    line_w(x, y, ex, ey, "rgba(10,12,20,0.68)", 2.2);
    line_w(x, y, ex, ey, colour, 1.2);
    tri(
        ex - s * 2.0, ey + c * 2.0,
        ex + c * 3.4, ey + s * 3.4,
        ex + s * 2.0, ey - c * 2.0,
        colour
    );
}

fn draw_marks() {
    for w in 4 {
        for n in 127 {
            let a = w * 128 + n;
            let b = a + 1;
            let age = sim_time() - mark_born[a];
            if mark_born[a] >= 0 && mark_born[b] >= mark_born[a] && age < 5.0 {
                diorama::strip(mark_x[a]-80,mark_y[a]-50,mark_x[b]-80,mark_y[b]-50,0.48,0.78*(1.0-age/5.0));
            }
        }
    }
    for i in 32 {
        if puffs[i].life > 0 {
            diorama::puff(puffs[i].x-80,puffs[i].y-50,1.3,puffs[i].r,0.68*puffs[i].life/0.45);
        }
    }
}

fn vector(x: f64,z: f64,dx: f64,dz: f64,colour: const u8[:]) {
    let a,b = diorama::project(x,z,3.8);
    let c,d = diorama::project(x+dx,z+dz,3.8);
    arrow(a,b,c-a,d-b,colour);
}

fn draw_friction_circle() {
    // Live Motorsport Friction-Circle Telemetry widget in the top-right corner
    let bx = 132.0;
    let by = 2.5;
    let cx = bx + 12.8;
    let cy = by + 15.8;
    let rad = 8.4;

    round_rect(bx, by, 25.5, 26.8, 3.2, "rgba(11,14,26,0.86)");
    label("TRACTION", cx, by + 2.0, "#9aa6c4", 3.2, 1);

    let slip_ratio = clamp(abs(car.sideways) / 14.0, 0.0, 1.4);
    let sliding = abs(car.sideways) > 5.0;
    // Outer traction limit circle & subtle inner ring
    ell(cx, cy, rad, rad, "rgba(255,255,255,0.05)");
    ring_w(cx, cy, rad, if sliding { "#ff5d78" } else { "#4ef0a8" }, 0.9);
    ring_w(cx, cy, rad * 0.5, "rgba(255,255,255,0.16)", 0.45);
    line_w(cx - rad, cy, cx + rad, cy, "rgba(255,255,255,0.18)", 0.45);
    line_w(cx, cy - rad, cx, cy + rad, "rgba(255,255,255,0.18)", 0.45);

    // Plot normalized lateral (X) & forward (Y) load inside the friction circle
    let gx = clamp(car.sideways / 16.0, -1.0, 1.0);
    let gy = clamp(-car.forward / 85.0, -1.0, 1.0);
    let mag = hypot(gx, gy);
    let sx = if mag > 1.0 { gx / mag } else { gx };
    let sy = if mag > 1.0 { gy / mag } else { gy };
    let px = cx + sx * (rad - 0.8);
    let py = cy + sy * (rad - 0.8);

    line_w(cx, cy, px, py, if sliding { "#ff6e9c" } else { "#5ad1ff" }, 1.1);
    if sliding {
        additive(true);
        radial_glow(px, py, 3.6 + slip_ratio, "rgba(255,95,130,0.85)", "rgba(255,95,130,0.0)");
        additive(false);
    }
    ell(px, py, 1.6, 1.6, if sliding { "#ff6e9c" } else { "#5ad1ff" });
    ell(px, py, 0.7, 0.7, "#ffffff");
}

export "tire-grip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grip = number_control("grip", 6) / 100;
    let vectors = toggle("vectors");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot()), grip);
    }

    if !diorama::begin(diorama::ALPINE,"meshes/alpine.png") { return; }
    let x = car.x-80;
    let z = car.y-50;
    let zoom = number_control("follow",0.49);
    diorama::actor_at(x,z,car.heading,0,1.02,car.roll,
                      clamp(car.sideways/25,-0.52,0.52));
    diorama::render(diorama::ALPINE,time,x*zoom,0,z*zoom,-0.14,0.94,167-97*zoom,0.62);
    draw_marks();
    diorama::finish();
    if vectors {
        let fx = cos(car.heading);
        let fy = sin(car.heading);
        // Forward part along the nose, sideways part across it, and the velocity they add up to.
        vector(x,z, fx * car.forward * 0.45, fy * car.forward * 0.45, "#5ad1ff");
        vector(x,z, -fy * car.sideways * 1.3, fx * car.sideways * 1.3, "#ff769d");
        vector(x,z, car.vx * 0.45, car.vy * 0.45, "#f3f4ff");
    }

    draw_friction_circle();

    // Sleek dark translucent bottom telemetry pills
    round_rect(112.0, 87.5, 45.5, 10.0, 3.0, "rgba(11,14,26,0.86)");
    label_number(grip * 100, 1, 132.0, 90.2, "#ffd447", 4.3, 2);
    label("% grip", 154.5, 90.4, "#a6b0cf", 4.0, 2);

    if vectors {
        round_rect(3.0, 80.5, 48.0, 17.0, 3.0, "rgba(11,14,26,0.86)");
        round_rect(6.0, 83.2, 3.2, 3.2, 0.8, "#5ad1ff");
        label("forward", 11.2, 82.9, "#5ad1ff", 4.0);
        round_rect(6.0, 90.5, 3.2, 3.2, 0.8, "#ff769d");
        label("sideways", 11.2, 90.2, "#ff769d", 4.0);
    }
    signal_jump(clock.prev.jump);
}
