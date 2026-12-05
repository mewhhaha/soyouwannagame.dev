namespace arcade_drift_lesson;
import stage;
import kit;
import std;
import math;

// An arcade powerslide. The car has two angles: the way its nose points (facing) and the way
// it is actually moving (travel). Normally travel is pulled onto the facing at once, so the car
// goes where it points. While drifting, travel is pulled only slowly, so the nose can swing far
// out past the path while the car keeps sliding round a smooth arc. Let go and travel catches up.

let LOOP = 20.0;
let SPEED = 58.0;
let TURN = 3.4;          // how fast the nose turns when not drifting (radians per second)
let SLIP_MAX = 1.1;      // the furthest the nose may swing from the path while drifting
let PULL_GRIP = 16.0;    // how hard travel is pulled onto facing in normal driving
let PULL_DRIFT = 2.6;    // and while drifting
let CONE_A = [50.0, 50.0];
let CONE_B = [110.0, 50.0];

struct Car {
    x: f64 = 80, y: f64 = 50, facing: f64 = 0, travel: f64 = 0, drifting: bool = false,
    path: f64 = 0,           // how far round the figure of eight the autopilot is aiming
    mark: i64 = 0,
}
var car = Car {};

// Tyre marks: two rings of points, one per rear wheel. `born` is -1 where the mark has a break.
var mark_x: f64[512] = [0.0; 512];
var mark_y: f64[512] = [0.0; 512];
var mark_born: f64[512] = [-1.0; 512];

// The figure of eight the autopilot follows, as a point for each value of s.
fn path_x(s: f64) -> f64 { return 80 + 56 * sin(s); }
fn path_y(s: f64) -> f64 { return 50 + 60 * sin(s) * cos(s); }

fn start_over() {
    car = Car { x: path_x(0.0), y: path_y(0.0) };
    car.facing = atan2(path_y(0.1) - path_y(0.0), path_x(0.1) - path_x(0.0));
    car.travel = car.facing;
    for i in 512 { mark_born[i] = -1.0; }
}

// How far the path ahead is turned away from where the car is moving.
fn aim_error() -> f64 {
    // Aim at a point on the path a little further along than the car.
    while hypot(path_x(car.path) - car.x, path_y(car.path) - car.y) < 20 {
        car.path += 0.02;
    }
    return angle_delta(car.travel, atan2(path_y(car.path) - car.y, path_x(car.path) - car.x));
}

// The autopilot: hold the drift button through the bends, and steer to bring travel round.
fn autopilot(on: bool) -> Input {
    let error = aim_error();
    if !on {
        return Input { x: clamp(error * 3.0, -1.0, 1.0) };
    }
    // Drifting: steering sets how far the nose swings out, which sets how fast travel turns.
    let hold = if car.drifting { abs(error) > 0.12 } else { abs(error) > 0.3 };
    if hold {
        return Input { x: clamp(error * 3.4 / PULL_DRIFT / SLIP_MAX, -1.0, 1.0), jump: true };
    }
    return Input { x: clamp(error * 3.0, -1.0, 1.0) };
}

fn step(ctrl: Pad, drift_model: bool) {
    car.drifting = drift_model && ctrl.jump && abs(ctrl.x) > 0.05;
    if car.drifting {
        // The nose swings out to an angle chosen by the steering, measured from the path.
        let want = car.travel + ctrl.x * SLIP_MAX;
        car.facing += angle_delta(car.facing, want) * min(1.0, 12.0 * STEP);
        car.travel += angle_delta(car.travel, car.facing) * min(1.0, PULL_DRIFT * STEP);
    } else if drift_model {
        // Not drifting: steer the nose, and the path follows it almost at once.
        car.facing += ctrl.x * TURN * STEP;
        car.travel += angle_delta(car.travel, car.facing) * min(1.0, PULL_GRIP * STEP);
    } else {
        // The plain version: the car always goes where it points.
        car.facing += ctrl.x * TURN * STEP;
        car.travel = car.facing;
    }
    car.x += cos(car.travel) * SPEED * STEP;
    car.y += sin(car.travel) * SPEED * STEP;
    car.x = clamp(car.x, 4.0, 156.0);
    car.y = clamp(car.y, 4.0, 96.0);

    // Leave tyre marks from the rear wheels while the nose is well off the path.
    car.mark += 1;
    if car.mark % 2 == 0 {
        let slip = abs(angle_delta(car.travel, car.facing));
        for side in 2 {
            let s = (if side == 0 { -1.0 } else { 1.0 });
            let i = (car.mark / 2) % 256 + side * 256;
            let on = slip > 0.22;
            mark_x[i] = car.x - cos(car.facing) * 2.6 - sin(car.facing) * s * 1.8;
            mark_y[i] = car.y - sin(car.facing) * 2.6 + cos(car.facing) * s * 1.8;
            mark_born[i] = if on { sim_time() } else { -1.0 };
        }
    }
}

fn arrow(x: f64, y: f64, angle: f64, length: f64, colour: const u8[:]) {
    let c = cos(angle);
    let s = sin(angle);
    let ex = x + c * length;
    let ey = y + s * length;
    quad(x - s * 0.5, y + c * 0.5, x + s * 0.5, y - c * 0.5, ex + s * 0.5, ey - c * 0.5, ex - s * 0.5, ey + c * 0.5, colour);
    quad(ex - s * 2.0, ey + c * 2.0, ex + c * 3.6, ey + s * 3.6, ex + s * 2.0, ey - c * 2.0, ex - s * 2.0, ey + c * 2.0, colour);
}

fn cone(x: f64, y: f64) {
    ell(x, y, 3.2, 3.2, "#00000044");
    ell(x, y, 2.4, 2.4, "#ff8a2a");
    ell(x, y, 1.2, 1.2, "#f4efe6");
}

fn draw_marks() {
    for side in 2 {
        for n in 255 {
            let a = side * 256 + n;
            let b = a + 1;
            let age = sim_time() - mark_born[a];
            if mark_born[a] >= 0 && mark_born[b] >= mark_born[a] && age < 4.0 {
                opacity(0.75 * (1.0 - age / 4.0));
                let dx = mark_x[b] - mark_x[a];
                let dy = mark_y[b] - mark_y[a];
                let len = max(hypot(dx, dy), 0.001);
                let nx = -dy / len * 0.55;
                let ny = dx / len * 0.55;
                quad(mark_x[a] - nx, mark_y[a] - ny, mark_x[a] + nx, mark_y[a] + ny, mark_x[b] + nx, mark_y[b] + ny, mark_x[b] - nx, mark_y[b] - ny, "#12131c");
            }
        }
    }
    opacity(1);
}

fn draw_car() {
    save();
    translate(car.x, car.y);
    rotate(car.facing);
    scale(1.25, 1.25);
    rect(-4.2, -2.6, 8.8, 6.0, "#00000055");
    rect(-3.6, -3.1, 2.4, 1.5, "#15161f");
    rect(-3.6, 1.6, 2.4, 1.5, "#15161f");
    rect(1.8, -3.1, 2.4, 1.5, "#15161f");
    rect(1.8, 1.6, 2.4, 1.5, "#15161f");
    rect(-4.0, -2.3, 8.6, 4.6, "#ff5d6c");
    rect(2.6, -1.4, 2.2, 2.8, "#d9434f");
    rect(-1.4, -1.5, 3.2, 3.0, "#1c1e33");
    rect(-4.2, -1.8, 0.8, 3.6, "#f4efe6");
    restore();
}

export "arcade-drift" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drift_model = toggle("drift");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot(drift_model)), drift_model);
    }

    rect(0, 0, 160, 100, "#383c52");
    // A faint dotted figure of eight to follow.
    for i in 64 {
        rect(path_x(i * 0.1) - 0.4, path_y(i * 0.1) - 0.4, 0.8, 0.8, "#4a4f6a");
    }
    cone(CONE_A[0], CONE_A[1]);
    cone(CONE_B[0], CONE_B[1]);
    draw_marks();
    draw_car();
    // The two directions: where the nose points, and where the car is going.
    arrow(car.x, car.y, car.facing, 21, "#5ad1ff");
    arrow(car.x, car.y, car.travel, 21, "#ffd447");

    rect(4, 83, 3, 3, "#5ad1ff");
    label("facing", 9, 82.5, "#5ad1ff", 4.5);
    rect(4, 91, 3, 3, "#ffd447");
    label("travel", 9, 90.5, "#ffd447", 4.5);
    label_number(abs(angle_delta(car.travel, car.facing)) * 180 / PI, 0, 125, 90.5, "#f3f4ff", 4.5, 2);
    label("deg apart", 156, 90.5, "#8d93b8", 4.5, 2);
    signal_jump(clock.prev.jump);
}
