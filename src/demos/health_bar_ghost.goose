namespace health_bar_ghost_lesson;
import stage;
import std;
import math;

let LOOP = 9.6;
let STEP = 1.0 / 60.0;
let BAR_X = 12.0;
let BAR_W = 136.0;
let DRAIN = 60.0;    // how fast the ghost catches up, in bar percent per second

// The fight: when each hit lands and how much of the bar it takes.
let HIT_TIME = [0.8, 1.7, 2.1, 3.6, 4.9, 6.2, 7.0];
let HIT_COST = [12.0, 8.0, 20.0, 10.0, 26.0, 6.0, 12.0];

struct Bar { real: f64 = 100, ghost: f64 = 100, wait: f64 = 0, hits: i64 = 0, since: f64 = 99 }

// Play the fight from the start up to `until`. Replaying it every frame keeps it
// right when the timeline is scrubbed, and it is only a few hundred small steps.
fn play(until: f64, delay: f64) -> Bar {
    var b = Bar {};
    let steps = floor(until / STEP) as i64;
    for s in steps {
        let now = s * STEP;
        // A hit drops the real bar at once. The ghost stays where it was and starts waiting.
        if b.hits < 7 && now >= HIT_TIME[b.hits] {
            b.real = b.real - HIT_COST[b.hits];
            b.wait = delay;
            b.hits = b.hits + 1;
            b.since = 0;
        }
        b.since = b.since + STEP;
        // Once the wait is over, the ghost drains down to the real bar.
        if b.wait > 0 {
            b.wait = b.wait - STEP;
        } else if b.ghost > b.real {
            b.ghost = max(b.real, b.ghost - DRAIN * STEP);
        }
    }
    return b;
}

fn fighter(x: f64, y: f64, w: f64, h: f64, body: const u8[:], dark: const u8[:], squint: bool) {
    ell(x, y + h + 1, w * 0.9, 2.2, "#06060c");
    ell(x, y, w, h, dark);
    ell(x, y - 1, w - 1.2, h - 1.2, body);
    let ey = y - h * 0.25;
    if squint {
        line(x - 5, ey - 1, x - 2, ey + 1, INK);
        line(x - 5, ey + 1, x - 2, ey - 1, INK);
        line(x + 2, ey - 1, x + 5, ey + 1, INK);
        line(x + 2, ey + 1, x + 5, ey - 1, INK);
    } else {
        ell(x - 3.5, ey, 1.8, 2.4, WHITE);
        ell(x + 3.5, ey, 1.8, 2.4, WHITE);
        ell(x - 3.0, ey + 0.4, 0.9, 1.2, INK);
        ell(x + 4.0, ey + 0.4, 0.9, 1.2, INK);
    }
}

export "health-bar-ghost" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ghost_on = toggle("ghost");
    let delay = number_control("delay", 0.6);
    let b = play(time % LOOP, delay);

    rect(0, 0, 160, 100, "#10121f");
    rect(0, 70, 160, 30, "#171a2e");

    // The bar. The ghost sits behind the real fill and shows what was just lost.
    label("HP", BAR_X, 4, "#9aa0c8", 5.0);
    label_number(max(b.real, 0.0), 0, BAR_X + BAR_W, 4, WHITE, 5.0, 2.0);
    rect(BAR_X - 1, 11, BAR_W + 2, 18, "#05050a");
    rect(BAR_X, 12, BAR_W, 16, "#1c2038");
    if ghost_on {
        rect(BAR_X, 12, BAR_W * b.ghost / 100.0, 16, if b.wait > 0 { "#ffe9a8" } else { "#ffb35c" });
    }
    rect(BAR_X, 12, BAR_W * max(b.real, 0.0) / 100.0, 16, MOSS);
    // A flash on the new edge right after a hit.
    if b.since < 0.1 {
        rect(BAR_X + BAR_W * b.real / 100.0 - 1, 12, 2, 16, WHITE);
    }

    // A small fight so the hits have a reason: the knight stands, the brute lunges.
    let jolt = if b.since < 0.1 { 1.0 - b.since / 0.1 } else { 0.0 };
    let lunge = 7.0 * jolt;
    fighter(44 - 3 * jolt, 58, 11, 9, SKY, "#2a4a9a", false);
    fighter(116 - lunge, 56, 12, 11, RED, "#8a2a38", false);
    if jolt > 0 {
        cross(54, 51, WHITE, 3 + 4 * jolt);
    }

    // The two readouts that make the comparison.
    if ghost_on {
        label("THE BAR REMEMBERS WHAT THE HIT TOOK", 80, 86, "#ffb35c", 4.5, 1.0);
    } else {
        label("THE BAR JUST JUMPS", 80, 86, "#9aa0c8", 4.5, 1.0);
    }
}
