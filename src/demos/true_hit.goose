namespace true_hit_lesson;
import stage;
import std;
import math;

let LOOP = 10.0;
let BUCKETS = 19;      // displayed chances 5%, 10% ... 95%
let MAX_ROLLS = 300;   // attacks simulated per displayed chance
let RATE = 50.0;       // attacks per second while the chart fills
let CX = 12.0;         // the chart: 5% on the left at x = 12
let CW = 136.0;
let TALL = 40.0;       // a tower this high hits every time
let SHOT = 0.5;        // seconds per arrow

var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 48271) % 2147483647;
    return seed / 2147483647.0;
}

// Attack `k` against a displayed chance: two random numbers, drawn the same way in both modes.
fn roll_a(bucket: i64, k: i64) -> f64 {
    seed = (bucket * 1000003 + k * 7919 + 17) % 2147483647;
    rnd();
    rnd();
    return rnd();
}
fn roll_b(bucket: i64, k: i64) -> f64 {
    seed = (bucket * 1000003 + k * 7919 + 17) % 2147483647;
    rnd();
    rnd();
    rnd();
    rnd();
    return rnd();
}

// The trick: roll twice, average, and compare with the displayed chance.
// One roll is the honest version. Two rolls pull the result towards the middle.
fn hits(bucket: i64, k: i64, shown: f64, twice: bool) -> bool {
    let a = roll_a(bucket, k);
    if !twice { return a < shown; }
    return (a + roll_b(bucket, k)) / 2 < shown;
}

// What the average of two rolls gives in the long run.
fn expected(shown: f64) -> f64 {
    if shown < 0.5 { return 2 * shown * shown; }
    return 1 - 2 * (1 - shown) * (1 - shown);
}

fn tower_x(shown: f64) -> f64 { return CX + shown * CW; }

// ---- the picture ----
fn field(time: f64) {
    shape3(BLOCK, 80, 40, -4, 560, 380, 6, "#79b356", GRAIN);
    for i in 40 {
        shape3(DRUM, -30 + 220 * scenic_seed(i), -40 + 130 * scenic_seed(i + 60), -0.95, 16 + 22 * scenic_seed(i + 30), 7 + 8 * scenic_seed(i + 90), 0.12, if i % 2 == 0 { "#88c162" } else { "#6da64d" }, GRAIN);
    }
    shape3(BLOCK, 80, 48, -0.86, 260, 15, 0.2, "#d8b878", GRAIN);
    for i in 24 { pine3(-46 + i * 11 + 5 * scenic_seed(i), -28 - 26 * scenic_seed(i + 44), -1, 1.1 + 0.9 * scenic_seed(i + 12)); }
    // A windmill on the hill.
    shape3(BALL, 150, -44, -6, 90, 50, 30, "#8cc466", GRAIN);
    shape3(CONE, 142, -40, 24, 17, 17, 48, "#fbeedd", GRAIN);
    shape3(CONE, 142, -40, 41, 12, 12, 9, "#c2533f");
    push3(142, -33, 37, 0, 0, time * 0.5);
    for q in 4 {
        push3(0, 0, 0, 0, 0, q * PI / 2);
        rod3(0, 0, 0, 0, 0, 19, 0.5, "#6b4a33");
        shape3(BLOCK, 1.9, 0, 11.5, 3.6, 0.3, 14, "#fff7ea");
        pop3();
    }
    pop3();
    for i in 7 {
        // Clouds.
        let x = (scenic_seed(i) * 300 + time * 2) % 300 - 70;
        for q in 3 { shape3(BALL, x + q * 9, -90, 70 + 22 * scenic_seed(i + 5) + (q % 2) * 3, 17, 9, 10 - 2 * abs(q - 1.0), "#ffffff"); }
    }
}

fn arrow(x: f64, y: f64, z: f64, lean: f64, color: const u8[:]) {
    push3(x, y, z, 0, 0, lean);
    rod3(-7, 0, 0, 0, 0, 0, 0.32, "#7a5030");
    shape3(CONE, 0.8, 0, 0, 1.4, 1.4, 2, "#dfe6f2", METAL, 0, 0, PI / 2);
    for q in 2 { shape3(BLOCK, -6.2, 0, 0, 2.2, if q == 0 { 0.2 } else { 1.7 }, if q == 0 { 1.7 } else { 0.2 }, color); }
    pop3();
}

export "true-hit" fn draw(time: f64, dt: f64, ph: f64, py: f64, hover: bool) {
    let twice = toggle("twice");
    let pick = clamp(number_control("shown", 75), 5.0, 95.0);
    let t = time % LOOP;
    let rolls = min((t * RATE) as i64, MAX_ROLLS);
    let picked = clamp(round(pick / 5.0) as i64 - 1, 0, BUCKETS - 1);

    // The rates first: how often attacks really hit, for every shown chance.
    var rates: f64[19] = [0.0; 19];
    for b in BUCKETS {
        let shown = (b + 1) * 0.05;
        var count = 0;
        for k in rolls {
            if hits(b, k, shown, twice) { count += 1; }
        }
        rates[b] = if rolls > 0 { count as f64 / rolls } else { shown };
    }
    let real = rates[picked];
    let promise = (picked + 1) * 0.05;

    scene3(time, 0.03 * sin(time * 0.3), 0.36, 0.92, "#4aa3e8", "#fdf0cf", 80, 40, 15, 340);
    field(time);
    for b in BUCKETS {
        let shown = (b + 1) * 0.05;
        let rate = rates[b];
        let x = tower_x(shown);
        let h = max(1.0, rate * TALL);
        let chosen = b == picked;
        let color = if rate > shown + 0.04 { "#43c26b" } else if rate < shown - 0.04 { "#ec4d5a" } else { "#4c9df0" };
        shape3(BLOCK, x, 10, h / 2 - 1, if chosen { 6.4 } else { 5.2 }, 6, h, "#efe4d2", GRAIN);
        shape3(BLOCK, x, 10, h - 2, if chosen { 6.9 } else { 5.7 }, 6.5, 1.6, color);
        for q in 3 { shape3(BLOCK, x - 2 + q * 2.0, 10, h, 1.1, 6.3, 1.6, color); }
        if h > 9 { shape3(BLOCK, x, 13.1, h - 6.5, 1.3, 0.3, 3, "#3f3a52"); }
        if chosen {
            rod3(x, 10, h, x, 10, h + 13, 0.4, "#ffffff");
            for q in 3 { shape3(BLOCK, x + 1.5 + q * 2.4, 10 + 0.5 * sin(time * 5 - q), h + 10.6, 2.5, 0.3, 4.4 - q * 0.9, "#ffd02e"); }
            shape3(BLOCK, x, 13.2, h / 2 - 1.6, 4.4, 0.4, max(0.5, h - 4), color);
        }
    }
    // The promise: towers that matched the shown chance would all touch the white rope.
    rod3(tower_x(0), 14.4, -1, tower_x(1), 14.4, TALL - 1, 0.34, "#ffffff", NEON);
    if twice {
        // What two rolls give in the long run.
        for i in 30 {
            let a = i / 30.0;
            let c = (i + 1) / 30.0;
            rod3(tower_x(a), 14.8, expected(a) * TALL - 1, tower_x(c), 14.8, expected(c) * TALL - 1, 0.5, "#ffc21f", NEON);
        }
    }

    // An archer tries the chosen chance over and over.
    let shot = floor(t / SHOT) as i64;
    let u = t / SHOT - shot;
    let pull = clamp(u / 0.35, 0.0, 1.0);
    push3(16, 48, 0, 0, 0, 0, 1.0);
    scout3(1.2, "#3f8f5a", "#f2c14f", true);
    for q in 8 {
        let a = -1.2 + q * 0.3;
        rod3(3 + 4 * cos(a), 0, 8 + 7 * sin(a), 3 + 4 * cos(a + 0.3), 0, 8 + 7 * sin(a + 0.3), 0.5, "#8a5230");
    }
    let nock = if u < 0.35 { 4.4 - 5 * pull } else { 4.4 };
    rod3(4.4, 0, 1.5, nock, 0, 8, 0.14, WHITE);
    rod3(4.4, 0, 14.5, nock, 0, 8, 0.14, WHITE);
    pop3();
    if u < 0.35 { arrow(16 + nock + 7, 48, 8, 0, "#ff5d6c"); }
    // The target.
    for q in 2 { rod3(137, 43 + q * 10, -1, 135, 48, 14, 0.8, "#7a5030"); }
    push3(134, 48, 8.4, 0, 0, -PI / 2);
    for q in 4 { shape3(DRUM, 0, 0, q * 0.35, 15 - q * 4, 15 - q * 4, 1.4, ["#f6f1e4", "#3b7fd0", "#e4474f", "#ffd02e"][q]); }
    pop3();
    var last_hit = false;
    var last_age = 9.0;
    for q in 9 {
        let k = shot - q;
        if k < 0 { continue; }
        let hit = hits(picked, k, promise, twice);
        let fly = (t / SHOT - k - 0.35) / 0.45;
        if fly < 0 { continue; }
        let side = (scenic_seed(k * 3 + 1) - 0.5) * 8;
        let high = (scenic_seed(k * 3 + 2) - 0.5) * 8;
        if hit {
            let f = min(fly, 1.0);
            arrow(24 + 108 * f, 48 + side * f * 0.8, 8 + (high * 0.8 + 0.4) * f + 9 * f * (1 - f), 0, "#43c26b");
        } else {
            // A miss sails past the target and sticks in the grass.
            let f = min(fly, 1.0);
            arrow(24 + (92 + 5 * scenic_seed(k)) * f, 48 + (9 + side) * f, 8 - 8.0 * f + 14 * f * (1 - f), 0.5 * f, "#ec4d5a");
        }
        if fly >= 1 && fly - 1 < last_age { last_age = fly - 1; last_hit = hit; }
    }
    finish3();

    if last_age < 1.6 {
        let x = screen3(0, 134, 48, 20);
        let y = screen3(1, 134, 48, 20) - 3 * last_age;
        label(if last_hit { "HIT" } else { "MISS" }, x + 0.4, y - 5.6, "#20304a", 6.4, 1.0);
        label(if last_hit { "HIT" } else { "MISS" }, x, y - 6, if last_hit { "#7dffa0" } else { "#ff7884" }, 6.4, 1.0);
    }

    opacity(0.86);
    round_rect(3, 78, 154, 19, 2.4, "#152238");
    round_rect(3, 3, if twice { 42.0 } else { 38.0 }, 9, 2.4, "#152238");
    opacity(1);
    label(if twice { "TWO ROLLS" } else { "ONE ROLL" }, 7, 5.4, SUN, 4.4);
    label("shown", 8, 80.6, "#aab9d6", 3.4);
    label_number(promise * 100, 0, 27, 86, WHITE, 8, 2.0);
    label("%", 27.6, 88, WHITE, 5);
    let tone = if real >= promise + 0.04 { "#5fe08a" } else if real <= promise - 0.04 { "#ff6e7a" } else { "#79b8ff" };
    label("real", 41, 80.6, "#aab9d6", 3.4);
    label_number(real * 100, 0, 60, 86, tone, 8, 2.0);
    label("%", 60.6, 88, tone, 5);
    // The last forty attacks at the chosen chance.
    label("last forty attacks", 153, 80.6, "#aab9d6", 3.0, 2.0);
    for n in 40 {
        let k = rolls - 1 - n;
        if k < 0 { continue; }
        let hit = hits(picked, k, promise, twice);
        round_rect(74 + (n % 20) * 3.98, 85 + (n / 20) * 5, 3.3, 4.2, 0.8, if hit { "#43c26b" } else { "#7c2f43" });
    }
}
