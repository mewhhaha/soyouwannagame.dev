namespace smart_loot_lesson;
import stage;
import std;
import math;

// Twelve crates break in a row while a simulated player loses health and ammo between them.
// Plain loot rolls a table. Smart loot looks at how far each bar is below its target and rolls
// in proportion to that. Everything is worked out from the time, so scrubbing is safe.

let CRATES = 12;
let FIRST = 2.0;       // when the first crate opens
let GAP = 2.6;         // seconds between crates
let LOOP = FIRST + GAP * CRATES + 1.0;
let HEALTH_GIFT = 35.0;
let AMMO_GIFT = 40.0;

// What the player loses before each crate: the same story in both modes.
let HURT = [20.0, 5.0, 0.0, 20.0, 40.0, 0.0, 30.0, 0.0, 40.0, 20.0, 10.0, 40.0];
let SHOT = [5.0, 5.0, 20.0, 0.0, 0.0, 20.0, 10.0, 5.0, 10.0, 5.0, 5.0, 20.0];

// Level just before each crate opens and just after: health in 0..11, ammo in 12..23.
var before: f64[24] = [0.0; 24];
var after: f64[24] = [0.0; 24];
var kind: i64[12] = [0; 12];       // 0 = nothing, 1 = health, 2 = ammo
var verdict: i64[12] = [0; 12];    // 0 = nothing, 1 = it was needed, 2 = wasted

// A repeatable "random" number for crate i: both modes roll the same dice.
fn dice(i: i64) -> f64 {
    var s = (i * 7919 + 104729 + 29) % 2147483648;
    s = (s * 1103515245 + 12345) % 2147483648;
    s = (s * 1103515245 + 12345) % 2147483648;
    return ((s / 65536) % 32768) / 32768.0;
}

// The trick. How short is each bar of its target, from 0 to 1? Roll in proportion to that.
// When nothing is short, the crate holds only scrap.
fn smart_pick(health: f64, ammo: f64, target: f64, roll: f64) -> i64 {
    let need_h = max(0.0, target - health) / target;
    let need_a = max(0.0, target - ammo) / target;
    let total = need_h + need_a;
    if total < 0.15 { return 0; }
    if roll * total < need_h { return 1; }
    return 2;
}

// The plain way: a fixed table, 40% health, 40% ammo, 20% scrap.
fn plain_pick(roll: f64) -> i64 {
    if roll < 0.4 { return 1; }
    if roll < 0.8 { return 2; }
    return 0;
}

fn play_out(smart: bool, target: f64) {
    var health = 90.0;
    var ammo = 90.0;
    for i in CRATES {
        health = max(health - HURT[i], 3.0);
        ammo = max(ammo - SHOT[i], 3.0);
        before[i] = health;
        before[12 + i] = ammo;
        let pick = if smart { smart_pick(health, ammo, target, dice(i)) } else { plain_pick(dice(i)) };
        kind[i] = pick;
        verdict[i] = 0;
        if pick == 1 {
            verdict[i] = if health < target { 1 } else { 2 };
            health = min(100.0, health + HEALTH_GIFT);
        }
        if pick == 2 {
            verdict[i] = if ammo < target { 1 } else { 2 };
            ammo = min(100.0, ammo + AMMO_GIFT);
        }
        after[i] = health;
        after[12 + i] = ammo;
    }
}

fn crate_time(i: i64) -> f64 { FIRST + GAP * i }

// The bar's level at time t: it drains in the second before a crate and refills just after.
fn level(which: i64, t: f64) -> f64 {
    var rest = 90.0;
    for i in CRATES {
        let ti = crate_time(i);
        if t < ti - 1.4 { return rest; }
        if t < ti - 0.2 { return mix_value(rest, before[which * 12 + i], ease_in_out((t - ti + 1.4) / 1.2)); }
        if t < ti + 0.5 { return before[which * 12 + i]; }
        if t < ti + 0.9 { return mix_value(before[which * 12 + i], after[which * 12 + i], ease_in_out((t - ti - 0.5) / 0.4)); }
        rest = after[which * 12 + i];
    }
    return rest;
}

fn reward(k: i64) {
    if k == 1 {
        shape3(DRUM,0,0,0,10,10,15,"#10d9ed",NEON);
        for j in 2 {
            shape3(DRUM,0,0,j*15-7.5,11,11,2.4,"#ec4949",METAL);
        }
        shape3(BLOCK,0,5,0,2.7,1,8,"#ffffff",NEON);
        shape3(BLOCK,0,5,0,8,1,2.7,"#ffffff",NEON);
    } else if k == 2 {
        for j in 3 {
            let x = 5*j-5;
            shape3(DRUM,x,0,-1.5,4.7,4.7,11,"#ffaa23",METAL);
            shape3(CONE,x,0,6,4.2,4.2,6,"#ff6c30",METAL);
            shape3(DRUM,x,0,-6,5,5,1.3,"#ffdb4d",METAL);
        }
    } else {
        for j in 8 {
            let a = j*PI/4;
            shape3(BLOCK,5.6*cos(a),0,5.6*sin(a),5,4,4.5,"#9ba6bc",METAL,0,0,-a);
        }
    }
}

fn chest(t: f64, age: f64, k: i64) {
    let settle = ease_in_out(clamp((1.4-age)/0.28,0,1));
    let open = ease_in_out(clamp(age/0.32,0,1))*settle;
    let shine = ["#a6b0d1","#0eeeff","#ffba21"];
    scene3(t,0,0.44,1,"#122137","#473544",80,50,5,360);
    for i in 12 {
        shape3(BLOCK,i*16,50,-2,15.8,310,4,"#394460",METAL);
        shape3(BLOCK,i*16,-12,29,15.7,10,60,"#283146",GRAIN);
        shape3(BLOCK,i*16,-6,12,11,1,1,"#65ccff",NEON);
    }
    for i in 9 {
        shape3(BLOCK,10+i*20,72,0.1,10,3,0.1,"#f49b26",0,0.48);
    }
    shape3(DRUM,33,50,1,60,60,2,"#212638",METAL);
    hoop3(33,50,2.2,27,0.7,"#ff9637",NEON);
    let shake = if age > -0.34 && age < 0 { 0.6*sin(t*74) } else { 0.0 };
    push3(33+shake,50,2,-0.27);
    shape3(ROUND,0,0,8,37,22,16,"#c74c1d");
    shape3(BLOCK,0,0,16,34,19,1,if open == 0 { "#202734" } else { shine[k] },NEON);
    for j in 2 {
        let x = 27*j-13.5;
        shape3(BLOCK,x,0,8,5,23,17,"#29334b",METAL);
        shape3(BLOCK,x,11.7,9,2,0.7,8,"#ffc652",NEON);
    }
    shape3(ROUND,0,11,12,8,3,7,"#242b3f",METAL);
    shape3(BLOCK,0,12.6,12,4,0.4,1.6,"#fffacf",NEON);
    push3(0,-11,16.5,0,open*1.93);
    shape3(ROUND,0,11,3,38,23,6,"#ff8222");
    shape3(BLOCK,0,11,0,34,20,1,"#3e4255");
    for j in 2 { shape3(BLOCK,27*j-13.5,11,3,5,23.5,6.6,"#29334b",METAL); }
    pop3();
    pop3();
    if age > 0.1 && settle > 0 {
        let lift = ease_in_out(clamp((age-0.1)/0.38,0,1))*settle;
        light3(33,50,24,36*settle);
        push3(33,54,18+18*lift+sin(t*6),0.42*sin(age*6),0,0,lift);
        reward(k);
        pop3();
        for j in 22 {
            let a = j*2.4;
            let f = (age*1.46+scenic_seed(j))%1.0;
            let r = 1.7*(1-f)*settle;
            shape3(GEM,33+21*cos(a),50+11*sin(a),19+f*30,r,r,2*r,shine[k],NEON);
        }
    }
    finish3();
}

fn bar(y: f64, name: const u8[:], value: f64, target: f64, colour: const u8[:], is_health: bool) {
    let x0 = 75.0;
    let w = 76.0;
    let low = value < target;
    let accent = if is_health && value < 28.0 { "#ff5454" } else { colour };

    // Half-Life 2 HEV orange label & crisp value
    label(name, x0, y - 6.6, "#ffae2b", 3.9);
    label_number(value, 0, x0 + w, y - 7.1, accent, 4.6, 2);

    // Segmented HEV gauge trough
    round_rect(x0 - 1.2, y - 1.2, w + 2.4, 10.4, 2.0, "rgba(6,8,12,0.88)");
    round_rect(x0, y, w, 8.0, 1.3, "#1b1d24");

    // Segmented glowing HEV cells (16 discrete blocks, classic Source engine HUD vibe)
    let fill_w = w * clamp(value / 100.0, 0.0, 1.0);
    if fill_w > 0.5 {
        round_rect(x0, y, fill_w, 8.0, 1.2, accent);
        opacity(0.32);
        rect(x0, y, fill_w, 2.6, "#ffffff");
        opacity(1.0);
    }
    // Segment dividers
    for s in 1..16 {
        rect(x0 + (s as f64) * (w / 16.0) - 0.35, y, 0.7, 8.0, "rgba(12,14,20,0.75)");
    }

    // Glowing Target threshold line
    let tx = x0 + w * target / 100.0;
    line_w(tx, y - 2.6, tx, y + 10.6, "#ffffff", 1.05);
    if low {
        additive(true);
        radial_glow(tx, y + 4.0, 4.0, "rgba(255,190,60,0.45)", "rgba(255,190,60,0.0)");
        additive(false);
    }
}

export "smart-loot" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smart = toggle("smart");
    let target = number_control("target", 60);
    play_out(smart, target);
    let t = time % LOOP;
    let i = clamp(floor((t - FIRST + 1.2) / GAP), 0.0, CRATES - 1.0) as i64;
    let ti = crate_time(i);
    let health = level(0, t);
    let ammo = level(1, t);

    let age = t-ti;
    chest(t,age,kind[i]);
    round_rect(69.5, 16.0, 87.0, 50.0, 3.5, "rgba(11,13,19,0.82)");
    box(70.0, 16.5, 86.0, 49.0, "rgba(255,174,43,0.32)");
    // Subtle HEV amber accent bar on top of HUD card
    rect(73.0, 16.0, 22.0, 1.1, "#ffae2b");

    // Bottom history dock backdrop
    rect(0, 70.5, 160, 29.5, "rgba(10,12,18,0.86)");
    line_w(0, 70.5, 160, 70.5, "rgba(255,174,43,0.4)", 0.8);

    if age > 0 && age < 1.15 {
        let word = if kind[i] == 1 { "MEDKIT VIAL" } else if kind[i] == 2 { "AMMO PACK" } else { "SCRAP" };
        let col = if verdict[i] == 2 { "#ff5d6c" } else if kind[i] == 1 { "#38f2ff" } else if kind[i] == 2 { "#ffbe3b" } else { "#9ea6ba" };
        round_rect(8.0, 58.5, 48.0, 8.5, 2.5, "rgba(10,12,18,0.84)");
        label(word, 32.0, 60.8, col, 4.0, 1);
    }

    // Sleek Half-Life 2 orange HEV Health & Ammo gauges
    bar(27.0, "SUIT HEALTH", health, target, "#38e8ff", true);
    bar(48.0, "AMMO RESERVE", ammo, target, "#ffae2b", false);
    let tx = 75.0 + 76.0 * target / 100.0;
    round_rect(tx - 13.0, 58.2, 26.0, 6.2, 1.8, "rgba(255,174,43,0.18)");
    label("TARGET", tx, 59.6, "#ffe4a8", 3.4, 1);

    // Count totals up to current playback time
    var useful = 0;
    var wasted = 0;
    var done = 0;
    for k in CRATES {
        if t < crate_time(k) + 0.3 { continue; }
        done += 1;
        if verdict[k] == 1 { useful += 1; }
        if verdict[k] == 2 { wasted += 1; }
    }

    // The last six crates and how each one landed
    for j in 6 {
        let k = done - 6 + j;
        let x = 6.0 + 25.0 * (j as f64);
        if k < 0 {
            round_rect(x, 74.5, 22.0, 15.0, 2.2, "rgba(24,28,42,0.5)");
            continue;
        }
        let v = verdict[k];
        let edge = if v == 1 { "#3ed598" } else if v == 2 { "#ff5d6c" } else { "#555c78" };
        round_rect(x, 74.5, 22.0, 15.0, 2.2, "rgba(20,24,36,0.92)");
        box(x, 74.5, 22.0, 15.0, edge);
        draw_frame("sprites/supplies.svg",kind[k],0,3,1,x+5.5,76.5,11,11);
        if v == 2 {
            line_w(x + 2.5, 76.5, x + 19.5, 87.5, "#ff4d5e", 1.3);
            line_w(x + 2.5, 87.5, x + 19.5, 76.5, "#ff4d5e", 1.3);
        }
        label(if v == 1 { "needed" } else if v == 2 { "wasted" } else { "scrap" }, x + 11.0, 91.5, edge, 3.6, 1);
    }

    // Top telemetry pills: NEEDED | MODE | WASTED
    round_rect(3.5, 2.5, 42.0, 9.5, 2.5, "rgba(10,12,18,0.84)");
    label("NEEDED", 6.5, 5.2, "#3ed598", 3.9);
    label_number(useful, 0, 42.5, 4.6, "#3ed598", 4.8, 2);

    round_rect(54.0, 2.5, 52.0, 9.5, 2.5, "rgba(10,12,18,0.84)");
    label(if smart { "SMART RESUPPLY" } else { "PLAIN TABLE" }, 80.0, 5.2, if smart { "#ffae2b" } else { "#c4cad9" }, 3.8, 1);

    round_rect(114.5, 2.5, 42.0, 9.5, 2.5, "rgba(10,12,18,0.84)");
    label("WASTED", 141.0, 5.2, "#ff5d6c", 3.9, 2);
    label_number(wasted, 0, 153.5, 4.6, "#ff5d6c", 4.8, 2);
}
