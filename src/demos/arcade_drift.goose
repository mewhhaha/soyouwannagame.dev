namespace arcade_drift_lesson;
import stage;
import diorama;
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

// Passive visual billowing white tire smoke puffs
struct Smoke { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, max_life: f64 = 0.7, r: f64 = 1.8 }
var puffs: Smoke[56] = [Smoke {}; 56];
var next_puff = 0;

// The figure of eight the autopilot follows, as a point for each value of s.
fn path_x(s: f64) -> f64 { return 80 + 56 * sin(s); }
fn path_y(s: f64) -> f64 { return 50 + 60 * sin(s) * cos(s); }

fn start_over() {
    car = Car { x: path_x(0.0), y: path_y(0.0) };
    car.facing = atan2(path_y(0.1) - path_y(0.0), path_x(0.1) - path_x(0.0));
    car.travel = car.facing;
    for i in 512 { mark_born[i] = -1.0; }
    for i in 56 { puffs[i] = Smoke {}; }
    next_puff = 0;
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

fn spawn_puff(x: f64, y: f64, vx: f64, vy: f64, r: f64) {
    puffs[next_puff] = Smoke { x, y, vx, vy, 0.72, 0.72, r };
    next_puff = (next_puff + 1) % 56;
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

    // Leave tyre marks and billowing smoke from the rear wheels while the nose is well off the path.
    car.mark += 1;
    let slip = abs(angle_delta(car.travel, car.facing));
    if car.mark % 2 == 0 {
        for side in 2 {
            let s = (if side == 0 { -1.0 } else { 1.0 });
            let i = (car.mark / 2) % 256 + side * 256;
            let on = slip > 0.22;
            let wx = car.x - cos(car.facing) * 3.6 - sin(car.facing) * s * 2.3;
            let wy = car.y - sin(car.facing) * 3.6 + cos(car.facing) * s * 2.3;
            mark_x[i] = wx;
            mark_y[i] = wy;
            mark_born[i] = if on { sim_time() } else { -1.0 };
            if on && car.mark % 4 == 0 {
                let jitter = sin((car.mark as f64) * 1.7 + (side as f64) * 2.3);
                let svx = -cos(car.travel) * 9.0 + jitter * 5.0;
                let svy = -sin(car.travel) * 9.0 + cos((car.mark as f64) * 2.1) * 5.0;
                spawn_puff(wx, wy, svx, svy, 1.5 + slip * 1.6);
            }
        }
    }
    for i in 56 {
        if puffs[i].life > 0 {
            puffs[i].x += puffs[i].vx * STEP;
            puffs[i].y += puffs[i].vy * STEP;
            puffs[i].vx *= 0.96;
            puffs[i].vy *= 0.96;
            puffs[i].r += 6.2 * STEP;
            puffs[i].life -= STEP;
        }
    }
}

fn draw_marks() {
    for side in 2 {
        for n in 255 {
            let a = side * 256 + n;
            let b = a + 1;
            let age = sim_time() - mark_born[a];
            if mark_born[a] >= 0 && mark_born[b] >= mark_born[a] && age < 4.2 {
                diorama::strip(mark_x[a]-80,mark_y[a]-50,mark_x[b]-80,mark_y[b]-50,0.62,0.84*(1.0-age/4.2));
            }
        }
    }
    for p in puffs {
        if p.life > 0 {
            let f = p.life/p.max_life;
            diorama::puff(p.x-80,p.y-50,1.2+3.0*(1-f),p.r*1.25,0.63*f);
        }
    }
}

fn arrow(x: f64, y: f64, angle: f64, length: f64, colour: const u8[:]) {
    let c = cos(angle);
    let s = sin(angle);
    let ex = x + c * length;
    let ey = y + s * length;
    // Subtle dark halo for razor-sharp contrast over bright smoke & curbs
    line_w(x, y, ex, ey, "rgba(10,12,22,0.72)", 2.3);
    line_w(x, y, ex, ey, colour, 1.25);
    tri(
        ex - s * 2.2, ey + c * 2.2,
        ex + c * 3.8, ey + s * 3.8,
        ex + s * 2.2, ey - c * 2.2,
        colour
    );
}

export "arcade-drift" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drift_model = toggle("drift");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot(drift_model)), drift_model);
    }

    if !diorama::begin(diorama::QUAY,"meshes/quay.png") { return; }
    let diff = angle_delta(car.travel,car.facing);
    let x = car.x-80;
    let z = car.y-50;
    diorama::actor_at(x,z,car.facing,0,1.18,sim_time()*SPEED,diff);
    let zoom = number_control("follow",0.58);
    diorama::render(diorama::QUAY,time,x*zoom,0,z*zoom,0.22,0.89,176-109*zoom,0.61);
    draw_marks();
    diorama::finish();

    // Project the tips as well as the centre. The readout is the true angle on
    // the ground, independent of how much the lens foreshortens either vector.
    let sx,sy = diorama::project(x,z,3);
    let fx,fy = diorama::project(x+cos(car.facing)*18,z+sin(car.facing)*18,3);
    let tx,ty = diorama::project(x+cos(car.travel)*18,z+sin(car.travel)*18,3);
    let facing = atan2(fy-sy,fx-sx);
    let travel = atan2(ty-sy,tx-sx);
    let arc = angle_delta(travel,facing);
    if abs(diff)>0.08 {
        let start = min(travel,travel+arc);
        opacity(0.24);
        arc_fill(sx,sy,15,start,start+abs(arc),"#5ad1ff");
        opacity(0.65);
        arc_stroke(sx,sy,15,start,start+abs(arc),"#ffffff",0.75);
        opacity(1.0);
    }
    arrow(sx,sy,facing,21,"#5ad1ff");
    arrow(sx,sy,travel,21,"#ffd447");

    // Sleek dark translucent drift-angle telemetry HUD pills
    round_rect(3.0, 81.5, 42.0, 16.0, 3.0, "rgba(10,12,24,0.84)");
    round_rect(6.0, 84.3, 3.4, 3.4, 0.9, "#5ad1ff");
    label("facing", 11.5, 84.0, "#5ad1ff", 4.1);
    round_rect(6.0, 91.3, 3.4, 3.4, 0.9, "#ffd447");
    label("travel", 11.5, 91.0, "#ffd447", 4.1);

    let deg = abs(diff) * 180.0 / PI;
    round_rect(96.0, 86.5, 61.0, 11.0, 3.0, "rgba(10,12,24,0.84)");
    label_number(deg, 0, 121.0, 89.6, if deg > 14.0 { "#ffd447" } else { "#f3f4ff" }, 4.6, 2);
    label("deg apart", 154.0, 89.8, "#a6b0cf", 4.1, 2);

    if car.drifting {
        round_rect(57.0, 3.0, 46.0, 8.2, 3.0, "rgba(10,12,24,0.8)");
        label("POWERSLIDE", 80.0, 5.2, "#ffd447", 3.8, 1);
    }
    signal_jump(clock.prev.jump);
}
