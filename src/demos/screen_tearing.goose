namespace screen_tearing_lesson;
import stage;
import std;
import math;

let SLOW = 0.25;       // the demo runs at quarter speed so each refresh can be seen
let HZ = 60.0;         // the display refreshes 60 times a second
let ACTIVE = 0.92;     // share of each refresh spent drawing rows; the rest is vertical blank
let FRAMES = 256;      // the game's frame times repeat after this many frames
let RUN = 420.0;       // how fast the world scrolls past, in pixels per second
let FLOOR = 82.0;

// When each of the game's frames is finished, within one repeat of the pattern.
// The frame rate drifts between about 47 and 90 frames a second and never lines up with 60.
var done: f64[256] = [0.0; 256];
var period = 0.0;

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

fn time_frames() {
    var t = 0.0;
    for j in FRAMES {
        let fps = clamp(68 + 20 * sin(2 * PI * j / FRAMES) + 12 * (noise(j) - 0.5), 47.0, 90.0);
        t += 1 / fps;
        done[j] = t;
    }
    period = t;
}

// The newest frame the game had finished by time t.
fn newest_frame(t: f64) -> i64 {
    let repeat = floor(t / period);
    let into = t - repeat * period;
    var k = -1;
    while k + 1 < FRAMES && done[k + 1] <= into { k += 1; }
    return repeat as i64 * FRAMES + k;
}

// Frame j shows the world as it was when the game started drawing it: when frame j - 1 finished.
fn world_time(j: i64) -> f64 { div_euclid(j - 1, FRAMES) * period + done[(j - 1) % FRAMES] }

// The display draws row y of refresh n at this moment.
fn scanned(n: f64, y: f64) -> f64 { (n + ACTIVE * y / 100) / HZ }

// The frame row y shows during refresh n. Without vsync the game swaps the moment a frame is
// ready, even halfway down the screen, so each row gets whichever frame was newest when the
// scan reached it. With vsync the swap waits for the blank, so every row gets the same frame.
fn frame_on_row(n: f64, y: f64, vsync: bool) -> i64 {
    return newest_frame(scanned(n, if vsync { 0.0 } else { y }));
}

// ---------- the game: a runner passing a colonnade ----------

// A stone column: straight vertical edges show a tear best.
fn pillar(x: f64) {
    rect(x - 2, 11, 15, 3, "#7d6a52");
    rect(x - 1, 14, 13, 4, "#d9cdb4");
    rect(x, 18, 11, FLOOR - 23, "#c4b597");
    rect(x, 18, 3, FLOOR - 23, "#efe4c8");
    rect(x + 5, 18, 1, FLOOR - 23, "#a8987a");
    rect(x + 8, 18, 3, FLOOR - 23, "#8f7d64");
    rect(x - 1, FLOOR - 5, 13, 5, "#a89676");
}

// One frame of the game: the world as it is s seconds into the run, scrolling past the runner.
fn scene(s: f64) {
    // The mountains repeat as the painting followed by its mirror image, so the join never shows.
    let far = (s * RUN * 0.08) % 320;
    draw_image("bg/belfry.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    save();
    translate(320 - far, 0);
    scale(-1, 1);
    artwork("ridge", 0, 0, 161, 100);
    restore();
    artwork("ridge", 320 - far, 0, 161, 100);
    let mid = (s * RUN * 0.45) % 56;
    for i in 5 { draw_prop("fir", i * 56 - mid - 8, FLOOR - 40, 26, 42); }
    let near = (s * RUN) % 76;
    ledge(-near, FLOOR, 160 + 76, 100 - FLOOR, "snow");
    let cols = (s * RUN) % 52;
    for i in 5 { pillar(i * 52 - cols + 6); }
    actor(46, FLOOR, walk(s * 1.6), 2, "base", "climber");
}

// Clip what follows to the rows from top down to bottom.
fn only_rows(top: f64, bottom: f64) {
    clip_out_quad(-1, -1, 161, -1, 161, top, -1, top);
    clip_out_quad(-1, bottom, 161, bottom, 161, 101, -1, 101);
}

// ---------- the display ----------

export "screen-tearing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if period == 0 { time_frames(); }
    let vsync = toggle("vsync");
    let now = 1 + time * SLOW;    // start a second into the run, after the first frames
    let n = floor(now * HZ);
    var tears = [0.0; 4];
    var count = 0;
    var top = 0;
    while top < 100 {
        let frame = frame_on_row(n, top, vsync);
        var bottom = top + 1;
        while bottom < 100 && frame_on_row(n, bottom, vsync) == frame { bottom += 1; }
        save();
        only_rows(top, bottom);
        scene(world_time(frame));
        restore();
        if bottom < 100 && count < 4 { tears[count] = bottom; count += 1; }
        top = bottom;
    }

    // The scan beam, slowed down: it sweeps each refresh from top to bottom.
    let into = now * HZ - n;
    rect(154, 0, 6, 100, "rgba(6,10,20,0.8)");
    for i in count {
        quad(0, tears[i] - 2.5, 3, tears[i], 0, tears[i] + 2.5, 0, tears[i], RED);
        rect(154, tears[i] - 0.5, 6, 1, RED);
    }
    if vsync { rect(154, 0, 6, 1.5, MOSS); }
    if into < ACTIVE {
        let beam = 100 * into / ACTIVE;
        rect(154, 0, 6, beam, "rgba(111,168,255,0.25)");
        rect(154, beam - 1, 6, 2, WHITE);
    }
}
