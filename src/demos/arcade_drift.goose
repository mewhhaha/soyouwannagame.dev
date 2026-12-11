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

// ---- Ridge Racer coastal twilight asphalt hairpin rendering ----

fn draw_coastal_arena(time: f64) {
    // Dramatic Ridge Racer coastal twilight bay backdrop
    grad_rect(0, 0, 160, 100, "#161938", "#3a2552");
    // Warm sunset horizon sheen along the top coast
    grad_rect(0, 0, 160, 24, "rgba(255,112,92,0.34)", "rgba(58,37,82,0.0)");
    // Shimmering twilight bay water ripples near the outer corners
    additive(true);
    for k in 14 {
        let kf = k as f64;
        let rx = 6.0 + ((kf * 23.0 + time * 3.2) % 148.0);
        let ry = if k % 2 == 0 { 4.0 + (kf % 3.0) * 2.4 } else { 92.0 + (kf % 3.0) * 2.0 };
        opacity(0.24 + 0.14 * sin(time * 2.5 + kf));
        line_w(rx, ry, rx + 7.5, ry, "#ff9e7a", 0.7);
    }
    additive(false);
    opacity(1.0);

    // Sweeping coastal hairpin asphalt circuit (stadium envelope embracing the full figure-8)
    let r_out = 40.2;
    // Outer red-and-white coastal hairpin curb border
    ell(CONE_A[0], CONE_A[1], r_out + 2.4, r_out + 2.4, "#242838");
    ell(CONE_B[0], CONE_B[1], r_out + 2.4, r_out + 2.4, "#242838");
    rect(CONE_A[0], CONE_A[1] - r_out - 2.4, CONE_B[0] - CONE_A[0], (r_out + 2.4) * 2.0, "#242838");

    // Segmented red-and-white curbs around the left & right coastal hairpins
    for side in 2 {
        let cx = if side == 0 { CONE_A[0] } else { CONE_B[0] };
        let start_a = if side == 0 { PI * 0.5 } else { -PI * 0.5 };
        for s in 18 {
            let a0 = start_a + (s as f64) * PI / 18.0;
            let a1 = start_a + ((s + 1) as f64) * PI / 18.0;
            let col = if s % 2 == 0 { "#f2f4fa" } else { "#e63946" };
            arc_stroke(cx, 50.0, r_out + 0.9, a0, a1, col, 2.3);
        }
    }
    // Red-and-white straight coastal edge curbs along top and bottom
    for s in 12 {
        let x0 = CONE_A[0] + (s as f64) * 5.0;
        let col = if s % 2 == 0 { "#f2f4fa" } else { "#e63946" };
        rect(x0, 50.0 - r_out - 2.0, 5.0, 2.2, col);
        rect(x0, 50.0 + r_out - 0.2, 5.0, 2.2, col);
    }

    // Main twilight coastal asphalt tarmac
    ell(CONE_A[0], CONE_A[1], r_out - 0.3, r_out - 0.3, "#2a2e3e");
    ell(CONE_B[0], CONE_B[1], r_out - 0.3, r_out - 0.3, "#2a2e3e");
    rect(CONE_A[0], CONE_A[1] - r_out + 0.3, CONE_B[0] - CONE_A[0], (r_out - 0.3) * 2.0, "#2a2e3e");
    // Subtle lighter asphalt driving surface sheen
    ell(CONE_A[0], CONE_A[1], r_out - 4.0, r_out - 4.0, "#32374a");
    ell(CONE_B[0], CONE_B[1], r_out - 4.0, r_out - 4.0, "#32374a");
    rect(CONE_A[0], CONE_A[1] - r_out + 4.0, CONE_B[0] - CONE_A[0], (r_out - 4.0) * 2.0, "#32374a");

    // Crisp white trackside boundary lines
    arc_stroke(CONE_A[0], 50.0, r_out - 0.6, PI * 0.5, PI * 1.5, "rgba(255,255,255,0.45)", 0.6);
    arc_stroke(CONE_B[0], 50.0, r_out - 0.6, -PI * 0.5, PI * 0.5, "rgba(255,255,255,0.45)", 0.6);
    line_w(CONE_A[0], 50.0 - r_out + 0.6, CONE_B[0], 50.0 - r_out + 0.6, "rgba(255,255,255,0.45)", 0.6);
    line_w(CONE_A[0], 50.0 + r_out - 0.6, CONE_B[0], 50.0 + r_out - 0.6, "rgba(255,255,255,0.45)", 0.6);

    // Subtle crisp dashed white figure-8 racing line & apex directional markers
    for i in 48 {
        let s0 = (i as f64) * 2.0 * PI / 48.0;
        let s1 = s0 + 0.065;
        line_w(path_x(s0), path_y(s0), path_x(s1), path_y(s1), "rgba(220,232,255,0.28)", 0.75);
    }

    // Two dramatic red-and-white apex hairpin islands with white racing apex chevrons
    for side in 2 {
        let cx = if side == 0 { CONE_A[0] } else { CONE_B[0] };
        let cy = 50.0;
        // White apex corner chevron markers painted on the asphalt outside the curb
        for c in 3 {
            let ca = if side == 0 { PI * 0.72 + (c as f64) * 0.28 } else { -0.28 + (c as f64) * 0.28 };
            let ax = cx + cos(ca) * 14.2;
            let ay = cy + sin(ca) * 14.2;
            let tx = -sin(ca);
            let ty = cos(ca);
            let dir = if side == 0 { -1.0 } else { 1.0 };
            opacity(0.62);
            line_w(ax - cos(ca) * 1.4 - tx * dir * 1.2, ay - sin(ca) * 1.4 - ty * dir * 1.2, ax + tx * dir * 1.4, ay + ty * dir * 1.4, "#ffffff", 0.9);
            line_w(ax + cos(ca) * 1.4 - tx * dir * 1.2, ay + sin(ca) * 1.4 - ty * dir * 1.2, ax + tx * dir * 1.4, ay + ty * dir * 1.4, "#ffffff", 0.9);
        }
        opacity(1.0);

        // Red-and-white striped inner hairpin curb ring
        for s in 12 {
            let a0 = (s as f64) * 2.0 * PI / 12.0;
            let a1 = ((s + 1) as f64) * 2.0 * PI / 12.0;
            let col = if s % 2 == 0 { "#f2f4fa" } else { "#e63946" };
            arc_stroke(cx, cy, 9.6, a0, a1, col, 2.0);
        }
        ell(cx, cy, 8.6, 8.6, "#1f2333");
        ring_w(cx, cy, 8.5, "rgba(255,255,255,0.22)", 0.5);
        // Glowing Ridge Racer apex pylon cone at the exact cone center
        ell(cx + 0.6, cy + 0.9, 3.8, 3.6, "rgba(0,0,0,0.45)");
        ell(cx, cy, 3.1, 3.1, "#ff7b1c");
        ell(cx, cy, 2.0, 2.0, "#fff4e6");
        ell(cx, cy, 1.0, 1.0, "#ff5126");
    }
}

fn draw_marks() {
    for side in 2 {
        for n in 255 {
            let a = side * 256 + n;
            let b = a + 1;
            let age = sim_time() - mark_born[a];
            if mark_born[a] >= 0 && mark_born[b] >= mark_born[a] && age < 4.2 {
                opacity(0.78 * (1.0 - age / 4.2));
                line_w(mark_x[a], mark_y[a], mark_x[b], mark_y[b], "#0c0e17", 1.25);
            }
        }
    }
    opacity(1.0);
}

fn draw_smoke() {
    for i in 56 {
        let p = puffs[i];
        if p.life > 0 {
            let u = p.life / p.max_life;
            opacity(u * 0.42);
            radial_glow(p.x, p.y, p.r * 1.6, "rgba(242,246,255,0.85)", "rgba(210,224,250,0.0)");
            opacity(u * 0.28);
            ell(p.x, p.y, p.r * 0.85, p.r * 0.85, "#eef3ff");
        }
    }
    opacity(1.0);
}

fn draw_car() {
    let fx = cos(car.facing);
    let fy = sin(car.facing);
    let nx = -fy;
    let ny = fx;

    // Warm twilight headlight cones sweeping out ahead of the sports car
    additive(true);
    for side in 2 {
        let s = if side == 0 { -2.1 } else { 2.1 };
        let hx = car.x + fx * 6.0 + nx * s;
        let hy = car.y + fy * 6.0 + ny * s;
        opacity(0.24);
        tri(
            hx, hy,
            hx + fx * 22.0 + nx * (s * 2.2 - 3.0), hy + fy * 22.0 + ny * (s * 2.2 - 3.0),
            hx + fx * 22.0 + nx * (s * 2.2 + 3.0), hy + fy * 22.0 + ny * (s * 2.2 + 3.0),
            "#fff1b8"
        );
    }
    // Ruby twilight taillight glow
    let tx = car.x - fx * 6.4;
    let ty = car.y - fy * 6.4;
    opacity(0.65);
    radial_glow(tx + nx * 2.0, ty + ny * 2.0, 3.6, "rgba(255,48,72,0.9)", "rgba(255,40,60,0.0)");
    radial_glow(tx - nx * 2.0, ty - ny * 2.0, 3.6, "rgba(255,48,72,0.9)", "rgba(255,40,60,0.0)");
    additive(false);
    opacity(1.0);

    // Ridge Racer sports car sprite powersliding sideways (natural aspect 2.1099)
    let cw = 20.5;
    let ch = cw / 2.1099;
    draw_frame("sprites/sportscar.webp", 0, 0, 1, 1, car.x - cw * 0.5, car.y - ch * 0.5, cw, ch, false, car.facing);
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

    draw_coastal_arena(time);
    draw_marks();
    draw_smoke();

    // Subtle shaded slip-angle wedge between travel & facing while powersliding
    let diff = angle_delta(car.travel, car.facing);
    if abs(diff) > 0.08 {
        let a0 = if diff > 0 { car.travel } else { car.facing };
        let a1 = if diff > 0 { car.facing } else { car.travel };
        opacity(0.24);
        arc_fill(car.x, car.y, 17.5, a0, a1, "#5ad1ff");
        opacity(0.65);
        arc_stroke(car.x, car.y, 17.5, a0, a1, "#ffffff", 0.75);
        opacity(1.0);
    }

    draw_car();

    // Crisp anti-aliased facing vs travel velocity arrows
    arrow(car.x, car.y, car.facing, 21.0, "#5ad1ff");
    arrow(car.x, car.y, car.travel, 21.0, "#ffd447");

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
