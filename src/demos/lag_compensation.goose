namespace lag_compensation_lesson;
import stage;
import std;
import math;

// You aim at what your screen shows. Your screen is one way-trip behind the server, and your
// shot takes another way-trip to get there, so by the time the server checks it the target has
// moved on. Lag compensation makes the server check against where you saw the target instead.

let RUN = 2.4;            // how fast the target swings up and down
let PERIOD = 2 * PI / RUN;  // one shot per swing, in seconds
let FIRE = PI / RUN;      // the shot leaves the gun when the target crosses the middle
let LANE = 118.0;         // x of the target's lane
let GUN_X = 22.0;
let GUN_Y = 42.0;
let HALF = 7.5;           // half the height of the target's hitbox

// The target runs up and down its lane. The server knows its true position at every instant.
fn lane_y(t: f64) -> f64 { return 42 + 30 * sin(RUN * t); }

fn blob(x: f64, y: f64, body: const u8[:]) {
    ell(x, y + 7, 6, 1.5, "#07080f");
    ell(x, y, 6, 6, INK);
    ell(x, y, 5, 5, body);
    rect(x - 3.2, y - 1.6, 2, 2.8, INK);
    rect(x + 1.2, y - 1.6, 2, 2.8, INK);
}

export "lag-compensation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let comp = toggle("comp");
    let half_trip = ping / 2000.0;       // seconds from the server to you, or back
    let p = time % PERIOD;               // seconds into this shot
    let start = time - p;
    let sent = start + FIRE;             // when the shot leaves your gun
    let arrives = sent + half_trip;      // when the server gets it

    draw_image("bg/planks.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    rect(6, 6, 148, 88, "rgba(18,23,42,0.36)");
    box(6, 6, 148, 88, "#4b6187");
    line(LANE, 10, LANE, 90, "#4b6187", 2, 2);

    // Your screen shows the target as it was one half-trip ago.
    let seen = lane_y(time - half_trip);
    ring(LANE, seen, 8.5, SKY);
    ell(LANE, seen, 5, 5, "#243a66");

    // The target as it really is on the server right now.
    var body = PINK;
    let aim = lane_y(sent - half_trip);   // what you were aiming at when you fired
    let tested = if comp { aim } else { lane_y(arrives) };
    let hit = abs(aim - tested) < HALF;
    let since = time - arrives;
    if hit && since > 0 && since < 0.2 { body = WHITE; }
    blob(LANE, lane_y(time), body);

    // You and your gun.
    blob(GUN_X, GUN_Y, MINT);
    rect(GUN_X + 4, GUN_Y - 1.5, 12, 3, STONE);
    rect(GUN_X + 4, GUN_Y - 1.5, 12, 1, "#b8bde0");
    let muzzle = GUN_X + 16;

    // Before you fire, you track what you see. After, the shot flies to the server.
    if p < FIRE {
        line(muzzle, GUN_Y, LANE, seen, SKY, 2, 2);
    } else {
        let flown = if half_trip > 0 { min((time - sent) / half_trip, 1.0) } else { 1.0 };
        line(muzzle, GUN_Y, muzzle + (LANE - muzzle) * flown, GUN_Y + (aim - GUN_Y) * flown, SKY);
        if time - sent < 0.1 {
            opacity(1 - (time - sent) / 0.1);
            ell(muzzle + 2, GUN_Y, 4, 3, SUN);
            opacity(1);
        }
        cross(LANE, aim, SKY, 3);
    }

    // When the shot arrives the server tests it against one hitbox: where the target is now,
    // or, with lag compensation, where it was on your screen.
    if since >= 0 {
        let fade = min(1.0, (PERIOD - p) / 0.4);
        opacity(fade);
        let colour = if comp { SUN } else { RED };
        dash_box(LANE - 9, tested - HALF, 18, 2 * HALF, colour, 2);
        if hit {
            opacity(fade * max(0.0, 1 - since / 0.5));
            ring(LANE, aim, 6 + 26 * since, SUN);
            ring(LANE, aim, 3 + 18 * since, WHITE);
        } else {
            cross(LANE, aim, RED, 4);
        }
        opacity(fade);
        rect(10, 10, 12, 6, if hit { MOSS } else { RED });
        opacity(1);
    }
}
