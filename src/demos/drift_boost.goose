namespace drift_boost_lesson;
import stage;
import diorama;
import kit;
import std;
import math;

// A kart that charges a mini-turbo while it drifts. Holding the drift button through a corner
// fills a charge meter. The meter has stages, and the sparks change colour as each one is
// reached. Letting go gives a burst of speed that is longer for a higher stage.

let LOOP = 22.0;
let HALF = 13.0;         // half the road width
let HOP_STEPS = 30;     // a quarter second at 120 Hz
let HOP_HEIGHT = 1.85;
let CRUISE = 76.0;
let BOOSTED = 118.0;
let PER = 11;            // curve points between two corners
let N = 143;             // points on the track centre line (13 corners)

// Charge needed for each stage, in seconds of drifting at charge speed 1.
let STAGE_AT = [0.0, 0.5, 1.1, 1.8];
// How long the burst lasts after releasing at each stage.
let BURST = [0.0, 0.6, 1.1, 1.7];
let SPARK_COLOUR = ["#fff4cc", "#38b6ff", "#ff8c1a", "#d252ff"];
// The track: a closed loop through these points, smoothed with a Catmull-Rom curve.
let CORNERS = [
    -2.0, 0.0, 100.0, -10.0, 190.0, 10.0, 232.0, 70.0, 190.0, 130.0, 112.0, 138.0, 82.0, 178.0,
    112.0, 224.0, 62.0, 262.0, -20.0, 242.0, -52.0, 182.0, -42.0, 110.0, -30.0, 50.0,
];
var track_x: f64[143] = [0.0; 143];
var track_y: f64[143] = [0.0; 143];
var built = false;

struct Kart {
    x: f64 = 0, y: f64 = 0, heading: f64 = 0, speed: f64 = 70,
    hop: i64 = 0,            // steps until the tyres touch down
    drift: f64 = 0,          // 0 = driving, -1 or 1 = drifting to that side
    charge: f64 = 0,         // seconds of drifting, scaled by charge speed
    burst: f64 = 0,          // seconds of boost left
    spin: f64 = 0,           // how far the body is turned out of line with the path
    spawn: i64 = 0, roll: f64 = 0,
}
var k = Kart {};
var near = 0;                // index of the closest track point

struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, colour: i64 = 0, lift: f64 = 0 }
var sparks: Spark[72] = [Spark {}; 72];
var next_spark = 0;

// Passive visual rubber drift skidmarks (2 rear wheels x 128 points)
var skid_x: f64[256] = [0.0; 256];
var skid_y: f64[256] = [0.0; 256];
var skid_born: f64[256] = [-1.0; 256];

fn noise(n: i64) -> f64 {
    let s = sin(n * 12.9898 + 4.1414) * 43758.5453;
    return s - floor(s);
}

fn catmull(a: f64, b: f64, c: f64, d: f64, t: f64) -> f64 {
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
}

fn build_track() {
    let corners = 13;
    var n = 0;
    for i in corners {
        for j in PER {
            if n < N {
                let t = j as f64 / PER;
                let p0 = (i + corners - 1) % corners;
                let p1 = i;
                let p2 = (i + 1) % corners;
                let p3 = (i + 2) % corners;
                track_x[n] = catmull(CORNERS[p0 * 2], CORNERS[p1 * 2], CORNERS[p2 * 2], CORNERS[p3 * 2], t);
                track_y[n] = catmull(CORNERS[p0 * 2 + 1], CORNERS[p1 * 2 + 1], CORNERS[p2 * 2 + 1], CORNERS[p3 * 2 + 1], t);
                n += 1;
            }
        }
    }
    built = true;
}

fn start_over() {
    k = Kart { x: track_x[0], y: track_y[0] };
    k.heading = atan2(track_y[3] - track_y[0], track_x[3] - track_x[0]);
    near = 0;
    for i in 72 { sparks[i] = Spark {}; }
    for i in 256 { skid_born[i] = -1.0; }
}

fn stage_of(charge: f64) -> i64 {
    var s = 0;
    for i in 4 {
        if charge >= STAGE_AT[i] && i > 0 { s = i; }
    }
    return s;
}

// The angle between where the kart points and the track point `ahead` steps further on.
fn bend_to(ahead: i64) -> f64 {
    let i = (near + ahead) % N;
    return angle_delta(k.heading, atan2(track_y[i] - k.y, track_x[i] - k.x));
}

// The autopilot: steer at a point on the track a little ahead. Hold the drift button when a bend
// is coming, and let go once it has gone by.
fn autopilot() -> Input {
    let aim = bend_to(4);
    var steer = clamp(aim * 2.6, -1.0, 1.0);
    // Start the hop a couple of track samples ahead of the slide.
    let bend = bend_to(13);
    var hold = false;
    if k.drift != 0 {
        hold = bend_to(11) * k.drift > 0.12;
    } else if k.hop > 0 || abs(bend) > 0.5 {
        hold = true;
        steer = (if bend > 0 { 1.0 } else { -1.0 }) * max(abs(steer), 0.5);
    }
    return Input { x: steer, jump: hold };
}

fn hop_height() -> f64 {
    let flight = (k.hop as f64) / HOP_STEPS;
    return 4 * HOP_HEIGHT * flight * (1 - flight);
}

fn burst_sparks(x: f64, y: f64, vx: f64, vy: f64, colour: i64, life: f64) {
    sparks[next_spark] = Spark { x, y, vx, vy, life, colour, hop_height() };
    next_spark = (next_spark + 1) % 72;
}

fn step(ctrl: Pad, boost_on: bool, rate: f64) {
    // A tap buys a hop. Only a held button and a steering direction at
    // touchdown start the slide. Holding the button cannot retrigger the hop.
    if ctrl.jump_pressed && k.hop == 0 && k.drift == 0 {
        k.hop = HOP_STEPS;
    }
    if k.hop > 0 {
        k.hop -= 1;
        if k.hop == 0 && ctrl.jump && abs(ctrl.x) > 0.25 && k.speed > 40 {
            k.drift = if ctrl.x > 0 { 1.0 } else { -1.0 };
        }
    }
    // Let go: the stage reached decides how long the burst lasts.
    if k.drift != 0 && !ctrl.jump {
        if boost_on {
            let got = stage_of(k.charge);
            if got > 0 { k.burst = BURST[got]; }
        }
        k.drift = 0;
        k.charge = 0;
    }

    // Steering. A drift turns at its own rate, and steering into the bend tightens it.
    var turn = ctrl.x * 1.9;
    if k.drift != 0 {
        turn = k.drift * (1.5 + 0.8 * ctrl.x * k.drift);
        k.charge += STEP * rate;
    }
    k.heading += turn * STEP;
    // Wind the nose into the corner before the rear tyres break traction.
    let yaw = if k.hop > 0 { ctrl.x * 0.36 } else { k.drift * 0.45 };
    k.spin = approach(k.spin, yaw, 3.0 * STEP);

    // Speed eases toward cruising, or toward the boosted speed while the burst lasts.
    var want = CRUISE;
    if k.burst > 0 {
        want = BOOSTED;
        k.burst -= STEP;
    }
    k.speed = approach(k.speed, want, (if want > k.speed { 150.0 } else { 40.0 }) * STEP);
    k.roll += k.speed * STEP;
    k.x += cos(k.heading) * k.speed * STEP;
    k.y += sin(k.heading) * k.speed * STEP;

    // Closest point on the track, and a wall at the edge of the road.
    var best = 1.0e9;
    for i in N {
        let d = hypot(track_x[i] - k.x, track_y[i] - k.y);
        if d < best { best = d; near = i; }
    }
    if best > HALF - 2 {
        let push = (best - (HALF - 2)) / best;
        k.x += (track_x[near] - k.x) * push;
        k.y += (track_y[near] - k.y) * push;
        k.speed = max(k.speed * 0.985, 50.0);
    }

    // Sparks from both rear wheels while drifting, in the colour of the stage reached.
    k.spawn += 1;
    let back_x = -cos(k.heading);
    let back_y = -sin(k.heading);
    let body_ang = k.heading + k.spin;
    let bbx = -cos(body_ang);
    let bby = -sin(body_ang);

    // Record rubber drift skidmarks passively for both rear tires
    if k.spawn % 2 == 0 {
        for side in 2 {
            let s = if side == 0 { -1.0 } else { 1.0 };
            let idx = (k.spawn / 2) % 128 + side * 128;
            skid_x[idx] = k.x + bbx * 3.1 - bby * s * 2.5;
            skid_y[idx] = k.y + bby * 3.1 + bbx * s * 2.5;
            skid_born[idx] = if k.drift != 0 { sim_time() } else { -1.0 };
        }
    }

    if k.drift != 0 && k.spawn % 2 == 0 {
        let colour = stage_of(k.charge);
        for side in 2 {
            let s = (if side == 0 { -1.0 } else { 1.0 });
            let jitter = noise(k.spawn * 2 + side);
            let wx = k.x + bbx * 3.2 - bby * s * 2.5;
            let wy = k.y + bby * 3.2 + bbx * s * 2.5;
            // Sparks fly out sideways on the outside of the bend, and a little backward.
            let out = -k.drift * 0.65 + (jitter - 0.5) * 0.85;
            let vx = back_x * (16 + 24 * jitter) - back_y * out * 32;
            let vy = back_y * (16 + 24 * jitter) + back_x * out * 32;
            burst_sparks(wx, wy, vx, vy, colour, 0.25 + 0.22 * noise(k.spawn * 3 + side));
        }
    }
    // Flames from the exhaust during the burst.
    if k.burst > 0 && k.spawn % 2 == 0 {
        let jitter = noise(k.spawn + 7);
        burst_sparks(k.x + bbx * 4.5, k.y + bby * 4.5, bbx * (52 + 32 * jitter), bby * (52 + 32 * jitter), 4, 0.22);
    }
    for i in 72 {
        var p = sparks[i];
        if p.life > 0 {
            p.x += p.vx * STEP;
            p.y += p.vy * STEP;
            p.vx *= 0.97;
            p.vy *= 0.97;
            p.life -= STEP;
            sparks[i] = p;
        }
    }
}

fn draw_skids() {
    for side in 2 {
        for n in 127 {
            let a = side * 128 + n;
            let b = a + 1;
            let age = sim_time() - skid_born[a];
            if skid_born[a] >= 0 && skid_born[b] >= skid_born[a] && age < 4.5 {
                diorama::strip(skid_x[a]-80,skid_y[a]-120,skid_x[b]-80,skid_y[b]-120,
                               0.53,0.74*(1.0-age/4.5));
            }
        }
    }
}

export "drift-boost" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_track(); start_over(); }
    let boost_on = toggle("boost");
    let rate = number_control("rate", 1.0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot()), boost_on, rate);
    }

    if !diorama::begin(diorama::ORCHARD, "meshes/orchard.png") { return; }
    let x = k.x-80;
    let z = k.y-120;
    // Keep the chase camera and the shadow on the road through the arc.
    diorama::actor_at(x,z,k.heading+k.spin,0,1.0,k.roll,k.spin,hop_height());
    // Follow the velocity, so the body can swing out while the road stays in view.
    let pitch = number_control("pitch", 18.0)*PI/180;
    let look = 9.2-10.0*max(0.0,pitch-0.32);
    let speed = clamp((k.speed-CRUISE)/(BOOSTED-CRUISE),0.0,1.0);
    diorama::render(diorama::ORCHARD,time,x+look*cos(k.heading),0,z+look*sin(k.heading),
                     -PI*0.5-k.heading,pitch,27.5,0.96+0.18*speed);
    draw_skids();
    for p in sparks {
        if p.life <= 0 { continue; }
        let hot = p.colour == 4;
        let size = if hot { 1.8 } else { 0.68+0.19*p.colour };
        let height = if hot { 1.6 + p.lift } else { 0.41+abs(sin(p.life*8.0))*1.91 };
        diorama::puff(p.x-80,p.y-120,height,size,min(1.0,p.life*6.0),3+p.colour);
    }
    diorama::finish();

    // Sleek Mario Kart mini-turbo drift charge gauge HUD
    let got = stage_of(k.charge);
    let top = STAGE_AT[3] * 1.1;
    let fill = if k.drift != 0 { min(k.charge / top, 1.0) } else { 0.0 };

    round_rect(41.0, 81.0, 78.0, 16.5, 4.0, "rgba(11,14,26,0.82)");
    // Stage status header
    if k.hop > 0 {
        label("HOP", 80.0, 82.8, "#ffffff", 4.4, 1);
    } else if k.drift != 0 {
        let tier = if got == 3 { "ULTRA DRIFT" } else if got == 2 { "SUPER DRIFT" } else if got == 1 { "MINI DRIFT" } else { "CHARGING..." };
        label(tier, 80.0, 82.8, SPARK_COLOUR[got], 4.2, 1);
    } else if k.burst > 0 {
        label("MINI-TURBO!", 80.0, 82.8, "#ffd447", 4.4, 1);
    } else {
        label("DRIFT CHARGE", 80.0, 82.8, "#9aa5c4", 3.9, 1);
    }

    // Segmented charge trough & glowing fill bar
    round_rect(46.0, 89.5, 68.0, 5.4, 2.2, "#1c2236");
    if fill > 0.01 {
        let fw = max(3.0, 66.0 * fill);
        round_rect(47.0, 90.3, fw, 3.8, 1.5, SPARK_COLOUR[got]);
        opacity(0.42);
        round_rect(47.0, 90.3, fw, 1.5, 0.8, "#ffffff");
        opacity(1.0);
    }
    // Crisp stage threshold ticks colored Blue / Orange / Purple
    for i in 3 {
        let tx = 47.0 + 66.0 * STAGE_AT[i + 1] / top;
        rect(tx - 0.5, 89.2, 1.0, 6.0, "#0b0e1a");
        ell(tx, 95.3, 1.0, 1.0, SPARK_COLOUR[i + 1]);
    }
    signal_jump(clock.prev.jump);
}
