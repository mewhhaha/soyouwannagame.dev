namespace tire_grip_lesson;
import stage;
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
    path: f64 = 6, mark: i64 = 0,
}
var car = Car {};

// Skid marks, four rings of 128 points, one per wheel. `born` is -1 where the mark has a break.
var mark_x: f64[512] = [0.0; 512];
var mark_y: f64[512] = [0.0; 512];
var mark_born: f64[512] = [-1.0; 512];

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
            let along = if w < 2 { 2.8 } else { -2.8 };
            let across = if w % 2 == 0 { -2.0 } else { 2.0 };
            let i = w * 128 + (car.mark / 3) % 128;
            mark_x[i] = car.x + fx * along - fy * across;
            mark_y[i] = car.y + fy * along + fx * across;
            mark_born[i] = if on { sim_time() } else { -1.0 };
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
    quad(x - s * 0.5, y + c * 0.5, x + s * 0.5, y - c * 0.5, ex + s * 0.5, ey - c * 0.5, ex - s * 0.5, ey + c * 0.5, colour);
    quad(ex - s * 1.8, ey + c * 1.8, ex + c * 3.2, ey + s * 3.2, ex + s * 1.8, ey - c * 1.8, ex - s * 1.8, ey + c * 1.8, colour);
}

fn draw_track() {
    rect(0, 0, 160, 100, "#2b5a48");
    // The road is the whole stadium shape, the infield is a smaller one on top.
    rect(LEFT, MID - OUTER, RIGHT - LEFT, 2 * OUTER, "#454a66");
    ell(LEFT, MID, OUTER, OUTER, "#454a66");
    ell(RIGHT, MID, OUTER, OUTER, "#454a66");
    rect(LEFT, MID - INNER, RIGHT - LEFT, 2 * INNER, "#2b5a48");
    ell(LEFT, MID, INNER, INNER, "#2b5a48");
    ell(RIGHT, MID, INNER, INNER, "#2b5a48");
    // Dashes along the racing line.
    for i in 46 {
        rect(lane_x(i * LENGTH / 46) - 0.5, lane_y(i * LENGTH / 46) - 0.5, 1.0, 1.0, "#6a7090");
    }
    // The finish line.
    for i in 4 {
        rect(LEFT - 1, MID - OUTER + 0.5 + i * 3.0, 2, 3, if i % 2 == 0 { "#e8e6ee" } else { "#15161f" });
    }
}

fn draw_marks() {
    for w in 4 {
        for n in 127 {
            let a = w * 128 + n;
            let b = a + 1;
            let age = sim_time() - mark_born[a];
            if mark_born[a] >= 0 && mark_born[b] >= mark_born[a] && age < 5.0 {
                opacity(0.8 * (1.0 - age / 5.0));
                let dx = mark_x[b] - mark_x[a];
                let dy = mark_y[b] - mark_y[a];
                let len = max(hypot(dx, dy), 0.001);
                let nx = -dy / len * 0.45;
                let ny = dx / len * 0.45;
                quad(mark_x[a] - nx, mark_y[a] - ny, mark_x[a] + nx, mark_y[a] + ny, mark_x[b] + nx, mark_y[b] + ny, mark_x[b] - nx, mark_y[b] - ny, "#12131c");
            }
        }
    }
    opacity(1);
}

fn draw_car() {
    save();
    translate(car.x, car.y);
    rotate(car.heading);
    scale(1.2, 1.2);
    rect(-4.2, -2.6, 8.8, 6.0, "#00000055");
    rect(-3.6, -3.1, 2.4, 1.5, "#15161f");
    rect(-3.6, 1.6, 2.4, 1.5, "#15161f");
    rect(1.8, -3.1, 2.4, 1.5, "#15161f");
    rect(1.8, 1.6, 2.4, 1.5, "#15161f");
    rect(-4.0, -2.3, 8.6, 4.6, "#ffd447");
    rect(2.6, -1.4, 2.2, 2.8, "#e0a92a");
    rect(-1.6, -1.5, 3.4, 3.0, "#1c1e33");
    rect(-4.2, -2.3, 1.0, 4.6, "#15161f");
    restore();
}

export "tire-grip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grip = number_control("grip", 6) / 100;
    let vectors = toggle("vectors");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot()), grip);
    }

    draw_track();
    draw_marks();
    draw_car();
    if vectors {
        let fx = cos(car.heading);
        let fy = sin(car.heading);
        // Forward part along the nose, sideways part across it, and the velocity they add up to.
        arrow(car.x, car.y, fx * car.forward * 0.45, fy * car.forward * 0.45, "#5ad1ff");
        arrow(car.x, car.y, -fy * car.sideways * 1.3, fx * car.sideways * 1.3, "#ff769d");
        arrow(car.x, car.y, car.vx * 0.45, car.vy * 0.45, "#f3f4ff");
    }
    label("% grip", 156, 90.5, "#8d93b8", 4.5, 2);
    label_number(grip * 100, 1, 134, 90.5, "#ffd447", 4.5, 2);
    if vectors {
        rect(4, 83, 3, 3, "#5ad1ff");
        label("forward", 9, 82.5, "#5ad1ff", 4.5);
        rect(4, 91, 3, 3, "#ff769d");
        label("sideways", 9, 90.5, "#ff769d", 4.5);
    }
    signal_jump(clock.prev.jump);
}
