namespace lag_compensation_lesson;
import stage;
import std;
import math;

// You aim at what your screen shows. Your screen is one way-trip behind the server, and your
// shot takes another way-trip to get there, so by the time the server checks it the target has
// moved on. Lag compensation makes the server check against where you saw the target instead.

let RUN = 2.4;            // how fast the target swings up and down
let PERIOD = 2 * PI / RUN;  // one shot per swing, in seconds
let FIRE = PI / RUN;      // the shot leaves when the target crosses the middle
let LANE = 118.0;         // x of the target's lane
let GUN_X = 22.0;
let GUN_Y = 42.0;
let HALF = 7.5;           // half the height of the target's hitbox

// The target runs up and down its lane. The server knows its true position at every instant.
fn lane_y(t: f64) -> f64 { return 42 + 30 * sin(RUN * t); }

// A snowball fight. The target runs along a lane between two walls of snow.
fn runner(t: f64, coat: const u8[:], cap: const u8[:], ghost: bool) {
    // Face the way the lane is being run, and turn round at each end.
    let going = cos(RUN * t);
    let yaw = if going > 0 { PI / 2 } else { -PI / 2 };
    let turn = PI * (1 - min(1.0, abs(going) * 5)) / 2;
    let stride = 9 * sin(RUN * t);
    push3(LANE, lane_y(t), 0, yaw + turn, 0, 0, 1.2);
    if ghost {
        shape3(ROUND, 0, 0, 5.6, 5.6, 6.8, 6, coat, GHOST);
        shape3(ROUND, 0.4, 0, 11, 8, 8.2, 7.4, coat, GHOST);
        for j in 2 {
            let s = 2 * j - 1.0;
            let x = s * 2.2 * sin(stride);
            rod3(0, s * 1.4, 5, x, s * 1.6, 1, 1.2, coat, GHOST);
            rod3(0, s * 3.1, 7, -x, s * 3, 4, 1.2, coat, GHOST);
        }
    } else {
        scout3(stride, coat, cap, false);
        shape3(BALL, -0.4, 0, 16, 3, 3, 3, "#ffffff");
        shape3(ROUND, 0.4, 0, 7.8, 6.4, 7, 1.8, "#ffffff");
    }
    pop3();
}

fn village(t: f64) {
    shape3(BLOCK, 80, 50, -3, 460, 360, 5, "#eef5ff", GRAIN);
    // The lane, trodden flat, with a bank on each side.
    shape3(BLOCK, LANE, 44, -0.4, 19, 92, 0.8, "#cfdff3", GRAIN);
    for s in 2 {
        for i in 11 {
            let y = -3 + i * 9.4;
            let k = scenic_seed(i + s * 20);
            shape3(ROCK, LANE - 13.5 + s * 27.0, y, 0, 8, 12, 4 + 3 * k, "#ffffff", GRAIN, k);
        }
    }
    for i in 7 {
        // Low drifts.
        let x = 20 + 78 * scenic_seed(i + 60);
        let y = 4 + 84 * scenic_seed(i + 90);
        shape3(DRUM, x, y, -0.4, 26 + 16 * scenic_seed(i), 18, 0.5 + 0.3 * scenic_seed(i + 5), "#f7fbff", GRAIN, i);
    }
    // The thrower's fort.
    for i in 5 {
        let a = -0.9 + i * 0.45;
        shape3(BLOCK, GUN_X + 14 * cos(a), GUN_Y + 17 * sin(a), 2, 6, 7.6, 5, "#dcebfb", GRAIN, a);
        shape3(BLOCK, GUN_X + 14 * cos(a), GUN_Y + 17 * sin(a), 5.2, 5, 4, 2, "#f4f9ff", GRAIN, a);
    }
    for i in 6 { shape3(BALL, GUN_X - 6 + i % 3 * 3.2, GUN_Y + 14 + i / 3 * 2.4, 1.6 + i / 3 * 1.6, 3.6, 3.6, 3.6, "#ffffff"); }
    let roofs = ["#c8483f", "#3f74b8", "#d18b34", "#4f9360"];
    for i in 4 {
        let x = 12 + i * 32.0;
        lodge3(x, -10, 0, 1.25, roofs[i]);
        shape3(BLOCK, x, -10, 15, 7, 13, 2.4, "#ffffff", GRAIN);
        for k in 3 {
            let u = (t * 0.3 + k / 3.0 + i * 0.2) % 1.0;
            shape3(ROCK, x + 4 + 3 * u, -12.6, 18 + 12 * u, 2 + 4 * u, 2 + 4 * u, 2 + 4 * u, "#ffffff", 0, u * 3);
        }
    }
    for i in 10 {
        let x = if i < 5 { 146 + i % 2 * 9.0 } else { 30 + (i - 5) * 17.0 };
        let y = if i < 5 { 2 + i * 19.0 } else { -24.0 };
        pine3(x, y, 0, 1.4);
        shape3(CONE, x, y, 20, 6, 6, 5, "#ffffff");
    }
    // A snowman to watch.
    for k in 3 { shape3(BALL, 62, 14, 3 + k * 5.6, 9 - k * 2.0, 9 - k * 2.0, 8.4 - k * 1.6, "#ffffff"); }
    shape3(CONE, 63, 18, 14.2, 1.2, 1.2, 4, "#ff8a3c", 0, 0, -PI / 2);
    shape3(DRUM, 62, 14, 17.4, 6.4, 6.4, 0.8, "#3a3f5c");
    shape3(DRUM, 62, 14, 19.4, 4, 4, 3.6, "#3a3f5c");
}

// A frame of four posts: the hitbox the server tests.
fn hitbox(y: f64, c: const u8[:]) {
    for z in 2 {
        for s in 2 {
            rod3(LANE - 8, y - HALF + s * 2 * HALF, z * 17 + 0.6, LANE + 8, y - HALF + s * 2 * HALF, z * 17 + 0.6, 0.45, c, NEON);
            rod3(LANE - 8 + s * 16, y - HALF, z * 17 + 0.6, LANE - 8 + s * 16, y + HALF, z * 17 + 0.6, 0.45, c, NEON);
        }
    }
    for i in 4 { rod3(LANE - 8 + i % 2 * 16, y - HALF + i / 2 * 2 * HALF, 0.6, LANE - 8 + i % 2 * 16, y - HALF + i / 2 * 2 * HALF, 17.6, 0.45, c, NEON); }
}

export "lag-compensation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let comp = toggle("comp");
    let half_trip = ping / 2000.0;       // seconds from the server to you, or back
    let p = time % PERIOD;               // seconds into this shot
    let start = time - p;
    let sent = start + FIRE;             // when the snowball leaves your hand
    let arrives = sent + half_trip;      // when the server hears about it

    let seen = lane_y(time - half_trip);
    let aim = lane_y(sent - half_trip);  // what you were aiming at when you threw
    let tested = if comp { aim } else { lane_y(arrives) };
    let hit = abs(aim - tested) < HALF;
    let since = time - arrives;
    let ice = "#2f9bff";

    scene3(time, 0, 0.92, 0.94, "#a8cdf2", "#dcebfa", 80, 43, 0, 420);
    village(time);
    let struck = hit && since > 0 && since < 0.12;
    runner(time, if struck { "#ffffff" } else { "#e23d6d" }, if struck { "#ffffff" } else { "#ff83a5" }, false);
    if ping > 0 { runner(time - half_trip, ice, ice, true); }
    hoop3(LANE, seen, 0.8, 9.5, 0.45, ice, NEON);

    // You. Before the throw you track what you see.
    let y = if p < FIRE { seen } else { aim };
    let a = atan2(y - GUN_Y, LANE - GUN_X);
    let swing = clamp(1 - abs(time - sent - 0.05) * 7, 0.0, 1.0);
    push3(GUN_X, GUN_Y, 0, a, 0, 0.25 * swing, 1.25);
    scout3(0, "#23a182", "#6fe3bf", false);
    shape3(BALL, -0.4, 0, 16, 3, 3, 3, "#ffffff");
    let wind = if p < FIRE { -5.0 } else { 7 * swing - 2 };
    rod3(0, 3.4, 8, wind, 4.4, 11, 1.1, "#23a182");
    if p < FIRE { shape3(BALL, wind, 4.4, 12.6, 3.6, 3.6, 3.6, "#ffffff"); }
    pop3();
    if p < FIRE {
        for i in 1..12 {
            let u = i / 12.0;
            shape3(GEM, GUN_X + (LANE - GUN_X) * u, GUN_Y + (seen - GUN_Y) * u, 9, 1.2, 1.2, 1.2, ice, NEON);
        }
    } else {
        // The snowball takes half a ping to arrive.
        let flown = if half_trip > 0 { min((time - sent) / half_trip, 1.0) } else { 1.0 };
        if flown < 1 {
            for k in 4 {
                let u = max(0.0, flown - k * 0.045);
                let size = 5 - k * 1.1;
                shape3(ROCK, GUN_X + 4 + (LANE - GUN_X - 4) * u, GUN_Y + (aim - GUN_Y) * u, 12 + 16 * u * (1 - u) - 3 * u, size, size, size, "#ffffff", 0, time * 9);
            }
        }
        for k in 2 { rod3(LANE - 6, aim - 6 + k * 12, 0.9, LANE + 6, aim + 6 - k * 12, 0.9, 0.5, ice, NEON); }
    }
    if since >= 0 {
        if PERIOD - p > 0.12 { hitbox(tested, if comp { "#ffc21f" } else { "#ff3f55" }); }
        if since < 0.5 {
            let u = since / 0.5;
            for k in 12 {
                // On a hit the snow bursts on the runner. On a miss it lands behind.
                let b = k * 0.52;
                let size = 4 * (1 - u);
                let z = if hit { 9.0 } else { 1.0 };
                shape3(ROCK, LANE + cos(b) * 15 * u, aim + sin(b) * 15 * u, z + 30 * u * (1 - u), size, size, size, "#ffffff", 0, b);
            }
        }
    }
    finish3();
    for s in 26 {
        let near = 0.35 + 0.5 * scenic_seed(s);
        let x = (scenic_seed(s + 40) * 170 + 3 * sin(time + s)) % 170.0 - 5;
        ell(x, (scenic_seed(s + 80) * 96 + time * 14 * near) % 96.0 - 4, near * 0.8, near * 0.8, "#ffffff");
    }

    rect(0, 87, 160, 13, "#17213f");
    ell(6, 93.6, 1.7, 1.7, "#62b8ff");
    label("YOU SEE", 9.4, 91, "#a7d6ff", 4.8);
    ell(39, 93.6, 1.7, 1.7, "#ff7f9f");
    label("SERVER", 42.4, 91, "#ffb0c4", 4.8);
    box(69, 91.4, 4.4, 4.4, if comp { "#ffc21f" } else { "#ff5a6d" });
    label(if comp { "TESTS THE PAST" } else { "TESTS RIGHT NOW" }, 76, 91, if comp { "#ffe08a" } else { "#ff9aa8" }, 4.8);
    if since >= 0 {
        opacity(min(1.0, (PERIOD - p) / 0.4));
        label(if hit { "HIT" } else { "MISS" }, 156, 89.6, if hit { "#7df5c0" } else { "#ff7f90" }, 7.6, 2);
        opacity(1);
    }
}
