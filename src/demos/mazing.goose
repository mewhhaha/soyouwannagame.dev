namespace mazing_lesson;
import stage;
import std;
import math;

// Towers are walls. Every time one is placed, a breadth first search from the exit numbers
// every cell with its distance to the exit, and the creeps walk downhill on those numbers.
// Before a tower is accepted, the same search runs with that cell blocked: if the entrance
// can no longer reach the exit, the tower is refused. Builders use this to make mazes.

let GW = 32;
let GH = 17;
let CELLS = 544;
let CS = 5.0;               // size of a cell in stage units
let TOP = 13.0;             // the top strip holds the numbers
let SPAWN = 8 * 32;         // entrance cell: left edge, middle row
let EXIT = 8 * 32 + 31;     // exit cell: right edge, middle row
let MAXC = 40;
let MAXP = 120;
let LOOP = 34.0;
let CREEP_STEP = 0.09;      // cells per tick
let FIRST_BUILD = 40;       // tick of the first tower

var tower: u8[544] = [0; 544];
var dist: i64[544] = [-1; 544];      // steps to the exit, or -1 when the exit cannot be reached
var queue: i64[544] = [0; 544];

// creeps
var cc: i64[40] = [0; 40];           // cell the creep is leaving
var cn: i64[40] = [0; 40];           // cell it is walking to
var cp: f64[40] = [0.0; 40];         // progress from one to the other, 0 to 1
var chp: f64[40] = [0.0; 40];
var calive: u8[40] = [0; 40];
var aim: i64[544] = [-1; 544];       // which creep each tower fired at last
var aim_age: i64[544] = [0; 544];

// what the builder will do, in order
var plan: i64[120] = [0; 120];
var plan_try: u8[120] = [0; 120];
var plan_n = 0;
var plan_i = 0;
var next_build = 0;

var ticks = 0;
var last_time = -1.0;
var escaped = 0;
var defeated = 0;
var spawned = 0;
var refused_cell = -1;
var refused_tick = -1000;
var sealed_tick = -1000;

fn cell_x(c: i64) -> i64 { c % GW }
fn cell_y(c: i64) -> i64 { c / GW }
fn centre_x(c: i64) -> f64 { (c % GW) * CS + CS / 2 }
fn centre_y(c: i64) -> f64 { TOP + (c / GW) * CS + CS / 2 }

// ---- the search ----

// Number every cell with its distance to the exit. `extra` is a cell to treat as a tower, or -1.
fn search(extra: i64) {
    for i in CELLS { dist[i] = -1; }
    var head = 0;
    var tail = 1;
    queue[0] = EXIT;
    dist[EXIT] = 0;
    while head < tail {
        let c = queue[head];
        head = head + 1;
        let x = cell_x(c);
        let y = cell_y(c);
        for d in 4 {
            let nx = x + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
            let ny = y + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
            if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
            let n = ny * GW + nx;
            if tower[n] == 0 && n != extra && dist[n] < 0 {
                dist[n] = dist[c] + 1;
                queue[tail] = n;
                tail = tail + 1;
            }
        }
    }
}

// Would a tower here leave the entrance, and every creep already on the map, a way to the exit?
// The search it runs leaves the numbers for the map with the tower in place.
fn keeps_a_path(c: i64) -> bool {
    search(c);
    if dist[SPAWN] < 0 { return false; }
    for i in MAXC {
        if calive[i] == 1 && dist[cc[i]] < 0 { return false; }
    }
    return true;
}

fn creep_in_the_way(c: i64) -> bool {
    for i in MAXC {
        if calive[i] == 1 && (cc[i] == c || cn[i] == c) { return true; }
    }
    return false;
}

// Try to build. Returns 0 when it is built, 1 when it is refused, 2 when a creep is standing there.
fn place(c: i64, check: bool) -> i64 {
    if tower[c] == 1 || c == SPAWN || c == EXIT { return 1; }
    if creep_in_the_way(c) { return 2; }
    if check && !keeps_a_path(c) {
        search(-1);
        return 1;
    }
    tower[c] = 1;
    search(-1);
    return 0;
}

// ---- the builder ----

fn make_plan() {
    plan_n = 0;
    // Five walls across the map. Each has one doorway, at the bottom then the top and so on,
    // so the way through snakes from side to side.
    for w in 5 {
        let col = 6 + 5 * w;
        let door = if w % 2 == 0 { GH - 1 } else { 0 };
        for row in GH {
            if row == door { continue; }
            plan[plan_n] = row * GW + col;
            plan_try[plan_n] = 0;
            plan_n = plan_n + 1;
        }
        // After the third wall and the last wall, someone tries to close the doorway.
        if w == 2 || w == 4 {
            plan[plan_n] = door * GW + col;
            plan_try[plan_n] = 1;
            plan_n = plan_n + 1;
        }
    }
}

// ---- stepping ----

fn restart() {
    for i in CELLS { tower[i] = 0; aim[i] = -1; aim_age[i] = 0; }
    for i in MAXC { calive[i] = 0; }
    search(-1);
    make_plan();
    plan_i = 0;
    next_build = FIRST_BUILD;
    ticks = 0;
    escaped = 0;
    defeated = 0;
    spawned = 0;
    refused_cell = -1;
    refused_tick = -1000;
    sealed_tick = -1000;
}

// Pick the cell next to this one with the smallest number.
fn downhill(c: i64) -> i64 {
    if dist[c] <= 0 { return c; }
    let x = cell_x(c);
    let y = cell_y(c);
    var best = c;
    var best_d = dist[c];
    for d in 4 {
        let nx = x + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
        let ny = y + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
        if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
        let n = ny * GW + nx;
        if dist[n] >= 0 && dist[n] < best_d { best_d = dist[n]; best = n; }
    }
    return best;
}

fn sim_tick(check: bool, gap: i64) {
    // The builder places the next tower.
    if plan_i < plan_n && ticks >= next_build {
        let c = plan[plan_i];
        let result = place(c, check);
        if result != 2 {
            if result == 1 { refused_cell = c; refused_tick = ticks; }
            if result == 0 && plan_try[plan_i] == 1 && dist[SPAWN] < 0 { sealed_tick = ticks; }
            plan_i = plan_i + 1;
            next_build = ticks + gap;
        }
    }
    // A creep leaves the entrance every so often.
    if ticks % 44 == 20 {
        var slot = -1;
        for i in MAXC { if calive[i] == 0 && slot < 0 { slot = i; } }
        if slot >= 0 {
            calive[slot] = 1;
            cc[slot] = SPAWN; cn[slot] = SPAWN; cp[slot] = 0.0;
            chp[slot] = 12.0;
            spawned = spawned + 1;
        }
    }
    for i in MAXC {
        if calive[i] == 0 { continue; }
        if cn[i] == cc[i] {
            // Standing on a cell: look for the way on. With no path it waits.
            cn[i] = downhill(cc[i]);
            cp[i] = 0.0;
        }
        if cn[i] != cc[i] {
            cp[i] = cp[i] + CREEP_STEP;
            if cp[i] >= 1.0 {
                cc[i] = cn[i];
                cp[i] = 0.0;
                if cc[i] == EXIT { calive[i] = 0; escaped = escaped + 1; }
            }
        }
    }
    // Towers hit the nearest creep in reach.
    for t in CELLS {
        if tower[t] == 0 { continue; }
        var best = -1;
        var best_d = 17.0 * 17.0;
        let tx = centre_x(t);
        let ty = centre_y(t);
        for i in MAXC {
            if calive[i] == 0 { continue; }
            let px = centre_x(cc[i]) + (centre_x(cn[i]) - centre_x(cc[i])) * cp[i];
            let py = centre_y(cc[i]) + (centre_y(cn[i]) - centre_y(cc[i])) * cp[i];
            let d2 = (px - tx) * (px - tx) + (py - ty) * (py - ty);
            if d2 < best_d { best_d = d2; best = i; }
        }
        if best >= 0 {
            chp[best] = chp[best] - 0.014;
            aim[t] = best;
            aim_age[t] = ticks;
            if chp[best] <= 0.0 { calive[best] = 0; defeated = defeated + 1; }
        }
    }
    ticks = ticks + 1;
}

// ---- drawing ----

fn creep_x(i: i64) -> f64 { centre_x(cc[i]) + (centre_x(cn[i]) - centre_x(cc[i])) * cp[i] }
fn creep_y(i: i64) -> f64 { centre_y(cc[i]) + (centre_y(cn[i]) - centre_y(cc[i])) * cp[i] }

// A sugar cube with a pepper pot on top. The pot turns to the ant it fired at last.
fn turret(c: i64, t: f64) {
    let x = centre_x(c);
    let y = centre_y(c);
    let i = aim[c];
    var a = t + 0.27 * c;
    if i >= 0 && ticks - aim_age[c] < 3 && calive[i] == 1 {
        let u = creep_x(i);
        let v = creep_y(i);
        a = atan2(v - y, u - x);
        // A pinch of pepper on its way.
        let f = (ticks + c) % 12 / 12.0;
        for k in 2 {
            let g = clamp(f - k * 0.12, 0.0, 1.0);
            shape3(GEM, mix_value(x, u, g), mix_value(y, v, g), 7 - 5 * g + 6 * g * (1 - g), 0.9, 0.9, 0.9, "#4a2c2a");
        }
    }
    shape3(ROUND, x, y, 1.9, 4.7, 4.7, 3.8, "#ffffff");
    push3(x, y, 4, a);
    shape3(DRUM, 0, 0, 1.4, 3.2, 3.2, 2.8, if c / GW % 2 == 0 { "#2f8fe0" } else { "#28a3a0" });
    shape3(ROCK, 0, 0, 3.2, 3, 3, 1.9, "#ffcf4a");
    shape3(GEM, 1.8, 0, 2.2, 2, 1.1, 1.1, "#5a3a2a");
    pop3();
}

fn ant(x: f64, y: f64, a: f64, t: f64) {
    push3(x, y, 0, a, 0, 0, 0.95);
    shape3(ROCK, -2.1, 0, 1.5, 2.9, 2.2, 2.2, "#7a1f28");
    shape3(ROCK, 0, 0, 1.4, 1.7, 1.5, 1.5, "#a32c34");
    shape3(ROCK, 1.7, 0, 1.7, 2.1, 2, 1.9, "#8f2530");
    for e in 2 { shape3(GEM, 2.3, e * 1.2 - 0.6, 2.3, 0.7, 0.7, 0.9, "#ffffff"); }
    for k in 3 {
        for s in 2 {
            let step = 0.5 * sin(t * 22 + k * 2 + s * PI);
            shape3(GEM, k * 0.8 - 0.8 + step, s * 3.2 - 1.6, 0.8, 0.45, 2.6, 0.45, "#4a1420", 0, (k - 1.0) * (s * 2 - 1.0) * -0.5);
        }
    }
    pop3();
}

fn cake(x: f64, y: f64, t: f64) {
    push3(x, y, 0);
    shape3(DRUM, 0, 0, 0.4, 17, 17, 0.8, "#dff1ff", METAL);
    shape3(DRUM, 0, 0, 3, 13, 13, 4.6, "#ffb9d4");
    shape3(DRUM, 0, 0, 5.6, 13.6, 13.6, 1.2, "#fff6ea");
    shape3(DRUM, 0, 0, 8, 9, 9, 4, "#ffb9d4");
    shape3(DRUM, 0, 0, 10.2, 9.6, 9.6, 1.2, "#fff6ea");
    for k in 8 { shape3(ROCK, 5.4 * cos(k * PI / 4), 5.4 * sin(k * PI / 4), 6.8, 1.8, 1.8, 1.8, "#e8304a"); }
    rod3(0, 0, 10, 0, 0, 14.6, 0.5, "#6fd0ff");
    shape3(GEM, 0, 0, 16, 1.6, 1.6, 2.8 + 0.4 * sin(t * 17), "#ffd23c", NEON);
    pop3();
}

fn picnic(t: f64) {
    shape3(BLOCK, 85, 55, -4, 420, 260, 4, "#79c25c", GRAIN);
    // Gingham: pale stripes one way, pale stripes the other, and a strong square where they cross.
    shape3(BLOCK, 80, TOP + 42.5, -1, 168, 93, 2, "#fff8ee");
    for i in 16 { shape3(BLOCK, 7.5 + i * 10.0, TOP + 42.5, -0.97, 5, 85, 2, "#ffc4bd"); }
    for r in 8 { shape3(BLOCK, 80, TOP + 7.5 + r * 10.0, -0.96, 160, 5, 2, "#ffc4bd"); }
    for r in 8 { for i in 16 { shape3(BLOCK, 7.5 + i * 10.0, TOP + 7.5 + r * 10.0, -0.92, 5, 5, 2, "#f58a86"); } }
    for i in 26 {
        let side = i % 2 * 2 - 1.0;
        shape3(ROCK, 80 + side * (90 + 14 * scenic_seed(i)), 4 + 100 * scenic_seed(i + 40), 0.5, 4, 4, 5, if i % 3 == 0 { "#ffe45c" } else { "#5aa948" });
    }
    // The nest.
    shape3(CONE, -8, centre_y(SPAWN), 2, 18, 18, 8, "#a5703f", GRAIN);
    shape3(DRUM, -2.4, centre_y(SPAWN), 1.6, 5, 5, 3, "#3b2016");
}

export "mazing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let check = toggle("check");
    let gap = clamp(floor(60.0 / number_control("rate", 8.0)) as i64, 3, 40);
    let target = floor(t * 60.0) as i64;
    while ticks < target { sim_tick(check, gap); }

    scene3(time, 0, 1.08, 0.89, "#8fd0f5", "#d4f0c4", 81, 50, 0, 420);
    picnic(time);
    cake(167, centre_y(EXIT), time);
    for c in CELLS { if tower[c] == 1 { turret(c, t); } }

    // The route an ant from the nest would take right now, laid out in crumbs.
    let has_path = dist[SPAWN] >= 0;
    if has_path && toggle("path") {
        var c = SPAWN;
        var walked = 0;
        while c != EXIT && walked < CELLS {
            let to = downhill(c);
            let f = (time * 3) % 1.0;
            shape3(ROCK, centre_x(c), centre_y(c), 1.2, 1.9, 1.9, 0.9, "#ffb52e", 0, c);
            if walked % 6 == floor(time * 3) as i64 % 6 { shape3(ROCK, mix_value(centre_x(c), centre_x(to), f), mix_value(centre_y(c), centre_y(to), f), 1.4, 2.8, 2.8, 1.2, "#fff0a0", NEON); }
            c = to;
            walked = walked + 1;
        }
    }
    for i in MAXC {
        if calive[i] == 0 { continue; }
        ant(creep_x(i), creep_y(i), atan2(centre_y(cn[i]) - centre_y(cc[i]), centre_x(cn[i]) - centre_x(cc[i])), t + i);
    }

    // The pointer shows what a tower here would do.
    var verdict = 0;
    if hover {
        let gx = floor(pick3(0, px, py, 1) / CS) as i64;
        let gy = floor((pick3(1, px, py, 1) - TOP) / CS) as i64;
        if gx >= 0 && gy >= 0 && gx < GW && gy < GH {
            let c = gy * GW + gx;
            if tower[c] == 0 && c != SPAWN && c != EXIT {
                verdict = if keeps_a_path(c) { 1 } else { 2 };
                search(-1);
                shape3(ROUND, centre_x(c), centre_y(c), 2.4, 5, 5, 4.6, if verdict == 1 { "#3fdc84" } else { "#ff4d5e" }, NEON);
            }
        }
    }
    // A tower that was refused.
    let refused = refused_cell >= 0 && ticks - refused_tick < 180;
    if refused {
        let x = centre_x(refused_cell);
        let y = centre_y(refused_cell);
        let lift = 3 + 1.4 * abs(sin(t * 6));
        for s in 2 { rod3(x - 3.4, y - 3.4 + s * 6.8, lift, x + 3.4, y + 3.4 - s * 6.8, lift, 0.9, "#ff3d55", NEON); }
    }
    finish3();
    for i in MAXC {
        if calive[i] == 0 { continue; }
        let x = screen3(0, creep_x(i), creep_y(i), 5);
        let y = screen3(1, creep_x(i), creep_y(i), 5) - 1.6;
        round_rect(x - 2.6, y, 5.2, 1.3, 0.6, "#3b2030");
        round_rect(x - 2.4, y + 0.2, max(0.9, 4.8 * chp[i] / 12), 0.9, 0.4, "#5fe88c");
    }
    if verdict > 0 {
        let wide = if verdict == 1 { 12.0 } else { 46.0 };
        let x = clamp(px, wide / 2 + 2, 158 - wide / 2);
        round_rect(x - wide / 2, py - 12, wide, 6.6, 2, if verdict == 1 { "#1f7a4c" } else { "#a3223a" });
        label(if verdict == 1 { "ok" } else { "blocks the path" }, x, py - 10.8, "#ffffff", 4, 1);
    }

    // The numbers.
    round_rect(3, 3, 154, 9.4, 3, "rgba(70,28,48,0.92)");
    label("PATH", 8, 5.6, "#ffc9b8", 4.2);
    if has_path { label_number(dist[SPAWN], 0, 21, 4.9, "#ffd35c", 5.6); } else { label("NONE", 21, 4.9, "#ff8b96", 5.6); }
    let alert = !has_path || refused;
    label(if !has_path { "THE ANTS ARE STUCK" } else if refused { "REFUSED: SEALS THE PATH" } else if check { "TOWER CHECK ON" } else { "TOWER CHECK OFF" },
          72, 5.6, if alert { "#ff9aa6" } else if check { "#9ff0c0" } else { "#ffb070" }, 4, 1);
    label("SNEEZED", 109, 5.8, "#ffc9b8", 3.6);
    label_number(defeated, 0, 131, 5.2, "#ffffff", 5, 2);
    label("ATE", 137, 5.8, "#ffc9b8", 3.6);
    label_number(escaped, 0, 153, 5.2, "#ffffff", 5, 2);
}
