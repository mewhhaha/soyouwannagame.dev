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

fn draw_tower(c: i64, ghost: bool, ok: bool) {
    let x = cell_x(c) * CS;
    let y = TOP + cell_y(c) * CS;
    if ghost {
        rect(x + 0.4, y + 0.4, CS - 0.8, CS - 0.8, if ok { "rgba(95,224,160,0.55)" } else { "rgba(255,77,94,0.65)" });
        return;
    }
    rect(x + 0.1, y + 0.1, CS - 0.2, CS - 0.2, "#34445f");
    rect(x + 0.7, y + 0.7, CS - 1.4, CS - 1.4, "#5d7399");
    ell(x + CS / 2, y + CS / 2, 1.0, 1.0, "#ffd36b");
}

export "mazing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let check = toggle("check");
    let gap = clamp(floor(60.0 / number_control("rate", 8.0)) as i64, 3, 40);
    let target = floor(t * 60.0) as i64;
    while ticks < target { sim_tick(check, gap); }

    draw_image("bg/reactor.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    rect(0, TOP, W, H - TOP, "#141d2c");
    for y in GH { for x in GW { if (x + y) % 2 == 0 { rect(x * CS, TOP + y * CS, CS, CS, "#17212f"); } } }
    // The way in and the way out.
    rect(0, TOP + (SPAWN / GW) * CS, CS, CS, "#7a5a1e");
    rect(W - CS, TOP + (EXIT / GW) * CS, CS, CS, "#1f6b4f");

    // The route a creep from the entrance would take right now.
    let has_path = dist[SPAWN] >= 0;
    if has_path && toggle("path") {
        var c = SPAWN;
        var walked = 0;
        while c != EXIT && walked < CELLS {
            rect(cell_x(c) * CS + 1.4, TOP + cell_y(c) * CS + 1.4, CS - 2.8, CS - 2.8, "rgba(111,224,192,0.55)");
            c = downhill(c);
            walked = walked + 1;
        }
    }
    for c in CELLS { if tower[c] == 1 { draw_tower(c, false, true); } }
    // Shots.
    for c in CELLS {
        if tower[c] == 1 && aim[c] >= 0 && ticks - aim_age[c] < 3 && calive[aim[c]] == 1 {
            line(centre_x(c), centre_y(c), creep_x(aim[c]), creep_y(aim[c]), "rgba(255,226,140,0.55)");
        }
    }
    for i in MAXC {
        if calive[i] == 0 { continue; }
        let x = creep_x(i);
        let y = creep_y(i);
        ell(x, y, 1.8, 1.8, "#ff7a5c");
        ell(x - 0.4, y - 0.5, 0.8, 0.8, "#ffc2a8");
        rect(x - 1.8, y - 3.4, 3.6 * chp[i] / 12.0, 0.8, "#6fe0b0");
    }

    // The pointer shows what a tower here would do.
    if hover {
        let gx = floor(px / CS) as i64;
        let gy = floor((py - TOP) / CS) as i64;
        if gx >= 0 && gy >= 0 && gx < GW && gy < GH {
            let c = gy * GW + gx;
            if tower[c] == 0 && c != SPAWN && c != EXIT {
                let ok = keeps_a_path(c);
                search(-1);
                draw_tower(c, true, ok || !check);
                label(if ok { "ok" } else { "blocks the path" }, clamp(px, 14.0, 146.0), py - 8.0, if ok { "#5fe0a0" } else { "#ff4d5e" }, 3.8, 1);
            }
        }
    }
    // A tower that was refused.
    if ticks - refused_tick < 180 && refused_cell >= 0 {
        let x = centre_x(refused_cell);
        let y = centre_y(refused_cell);
        let k = 1.0 - (ticks - refused_tick) / 180.0;
        opacity(0.4 + 0.6 * k);
        rect(x - 2.6, y - 2.6, 5.2, 5.2, "rgba(255,77,94,0.5)");
        line(x - 2.4, y - 2.4, x + 2.4, y + 2.4, "#ff4d5e");
        line(x - 2.4, y + 2.4, x + 2.4, y - 2.4, "#ff4d5e");
        opacity(1.0);
    }

    // The numbers.
    rect(0, 0, W, TOP - 1.0, "#0e1521");
    label("PATH", 3, 2, "#8fa3bd", 3.8);
    if has_path { label_number(dist[SPAWN], 0, 3, 6, "#6fe0c0", 6.0); } else { label("NONE", 3, 6, "#ff4d5e", 6.0); }
    label(if check { "TOWER CHECK ON" } else { "TOWER CHECK OFF" }, 80, 2, if check { "#6fe0c0" } else { "#ff4d5e" }, 4.2, 1);
    if !has_path { label("creeps are stuck", 80, 7, "#ff4d5e", 3.8, 1); }
    else if ticks - refused_tick < 180 { label("refused: it would seal the path", 80, 7, "#ffb3ba", 3.6, 1); }
    label("through", 157, 2, "#8fa3bd", 3.4, 2);
    label_number(escaped, 0, 157, 6, "#ff7a5c", 5.0, 2);
    label("stopped", 120, 2, "#8fa3bd", 3.4, 2);
    label_number(defeated, 0, 120, 6, "#ffe28a", 5.0, 2);
}
