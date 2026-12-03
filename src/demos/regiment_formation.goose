namespace regiment_formation_lesson;
import stage;
import std;
import math;

// The ground is a flat field in "ground units" (x across, y into the screen).
// The camera looks at it from an angle, so the screen is the ground squashed in depth.
let TILT = 0.62;
let TOP = 30.0;
let DT = 1.0 / 30.0;
let LOOP = 36.0;   // the battle starts over every 36 seconds
let SP = 6.5;      // space between neighbouring soldiers
let PER = 20;      // soldiers in each regiment
let WALK = 10.0;   // how fast a regiment marches
let MAN_MAX = 21.0; // the fastest any single soldier can run

// The regiment is the only thing that is ordered about.
struct Regiment { x: f64, y: f64, h: f64, wp: i64, moving: bool, wheeling: bool, about: bool, px: f64, py: f64 }
// A soldier only knows his slot: which rank, and how far from the centre line.
struct Man { x: f64, y: f64, vx: f64, vy: f64, rank: i64, lat: f64, phase: f64, face: f64, alive: bool, bearer: bool }
struct Mark { x: f64, y: f64, h: f64, tick: i64 }

var regs: Regiment[3] = [Regiment { x: 0.0, y: 0.0, h: 0.0, wp: 0, moving: false, wheeling: false, about: false, px: 0.0, py: 0.0 }; 3];
var men: Man[60] = [Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: 0.0, phase: 0.0, face: 0.0, alive: true, bearer: false }; 60];
var dead: Mark[24] = [Mark { x: 0.0, y: 0.0, h: 0.0, tick: -1 }; 24];
var puffs: Mark[8] = [Mark { x: 0.0, y: 0.0, h: 0.0, tick: -1000 }; 8];
var dead_n = 0;
var puff_n = 0;
var tick = -1;
var loop_no = -1;
var files_now = 0;

fn colour(r: i64) -> const u8[:] { return match r { 0 => "#d6453d", 1 => "#3d6fd6", _ => "#e2b53a" }; }
fn colour_dark(r: i64) -> const u8[:] { return match r { 0 => "#8c2a2a", 1 => "#27468f", _ => "#a37b1c" }; }

// Waypoints, written as where the front centre of the block should arrive.
fn wp_count(r: i64) -> i64 { return if r == 2 { 2 } else { 4 }; }
fn wp_x(r: i64, i: i64) -> f64 {
    let xs = match r {
        0 => [40.0, 40.0, 22.0, 22.0],
        1 => [122.0, 122.0, 140.0, 140.0],
        _ => [80.0, 80.0, 80.0, 80.0],
    };
    return xs[i];
}
fn wp_y(r: i64, i: i64) -> f64 {
    let ys = match r {
        0 => [26.0, 80.0, 80.0, 26.0],
        1 => [26.0, 80.0, 80.0, 26.0],
        _ => [42.0, 82.0, 42.0, 82.0],
    };
    return ys[i];
}

// Scripted cannon shots: when they land, which regiment, which soldier.
fn shot_count() -> i64 { return 11; }
fn shot_time(k: i64) -> f64 {
    let t = [5.0, 5.6, 10.0, 14.0, 14.5, 19.0, 19.6, 24.0, 24.4, 28.0, 31.0];
    return t[k];
}
fn shot_reg(k: i64) -> i64 {
    let r = [2, 2, 0, 1, 1, 2, 2, 0, 0, 1, 0];
    return r[k];
}
fn shot_man(k: i64) -> i64 {
    let m = [0, 4, 1, 3, 0, 1, 3, 0, 4, 4, 3];
    return m[k];
}

fn sx(x: f64) -> f64 { return x; }
fn sy(y: f64) -> f64 { return TOP + y * TILT; }

fn ranks_of(r: i64) -> i64 {
    var top = 0;
    for i in PER {
        let m = men[r * PER + i];
        if m.alive && m.rank > top { top = m.rank; }
    }
    return top + 1;
}

// The ground position of a slot: the regiment's position, plus the slot's offset
// turned to the regiment's facing.
fn slot_x(g: Regiment, m: Man) -> f64 {
    return g.x - cos(g.h) * m.rank * SP - sin(g.h) * m.lat * SP;
}
fn slot_y(g: Regiment, m: Man) -> f64 {
    return g.y - sin(g.h) * m.rank * SP + cos(g.h) * m.lat * SP;
}

// Hand out the slots, rank by rank, to whoever is still alive. The standard bearer takes the front centre.
fn assign(r: i64, files: i64) {
    var order: i64[20] = [0; 20];
    var n = 0;
    for i in PER {
        let m = men[r * PER + i];
        if !m.alive || m.bearer { continue; }
        // stay in the order they stood in, so nobody swaps places
        var slot = n;
        while slot > 0 {
            let other = men[r * PER + order[slot - 1]];
            if other.rank * 1000.0 + other.lat <= m.rank * 1000.0 + m.lat { break; }
            order[slot] = order[slot - 1];
            slot -= 1;
        }
        order[slot] = i;
        n += 1;
    }
    var total = n;
    for i in PER { if men[r * PER + i].alive && men[r * PER + i].bearer { total += 1; } }
    var k = 0;
    var next = 0;
    for step in total {
        var who = -1;
        if step == min(files / 2, total - 1) {
            for i in PER { if men[r * PER + i].alive && men[r * PER + i].bearer { who = i; } }
        }
        if who < 0 {
            who = order[next];
            next += 1;
        }
        let rank = step / files;
        let in_rank = min(files, total - rank * files);
        var m = men[r * PER + who];
        m.rank = rank;
        m.lat = (step % files) - (in_rank - 1) / 2.0;
        men[r * PER + who] = m;
    }
}

fn initialize(files: i64) {
    for r in 3 {
        regs[r] = Regiment { x: wp_x(r, 0), y: wp_y(r, 0), h: 0.0, wp: 0, moving: false, wheeling: false, about: false, px: 0.0, py: 0.0 };
        if r == 0 { regs[r].x = 22.0; regs[r].y = 26.0; regs[r].h = 0.0; regs[r].wp = 0; }
        if r == 1 { regs[r].x = 140.0; regs[r].y = 26.0; regs[r].h = PI; regs[r].wp = 0; }
        if r == 2 { regs[r].x = 80.0; regs[r].y = 82.0; regs[r].h = -PI / 2; regs[r].wp = 0; }
        for i in PER {
            men[r * PER + i] = Man { x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, rank: 0, lat: i as f64, phase: i * 1.7 + r, face: regs[r].h, alive: true, bearer: i == 2 };
        }
        assign(r, files);
        for i in PER {
            var m = men[r * PER + i];
            m.x = slot_x(regs[r], m);
            m.y = slot_y(regs[r], m);
            men[r * PER + i] = m;
        }
    }
    files_now = files;
    for i in 24 { dead[i].tick = -1; }
    for i in 8 { puffs[i].tick = -1000; }
    dead_n = 0;
    puff_n = 0;
    tick = 0;
}

// A soldier falls. Everyone behind him in the same file steps up one rank.
fn fall(r: i64, i: i64) {
    var m = men[r * PER + i];
    if !m.alive { return; }
    m.alive = false;
    men[r * PER + i] = m;
    dead[dead_n % 24] = Mark { x: m.x, y: m.y, h: regs[r].h, tick: tick };
    dead_n += 1;
    puffs[puff_n % 8] = Mark { x: m.x, y: m.y, h: r as f64, tick: tick };
    puff_n += 1;
    for j in PER {
        var o = men[r * PER + j];
        if o.alive && abs(o.lat - m.lat) < 0.01 && o.rank > m.rank {
            o.rank = o.rank - 1;
            men[r * PER + j] = o;
        }
    }
}

// Orders only ever move the regiment: wheel, march or about-face.
fn move_regiment(r: i64, files: i64, ordered: i64, gx: f64, gy: f64) {
    var g = regs[r];
    let hovered = r == ordered;
    var tx = wp_x(r, g.wp);
    var ty = wp_y(r, g.wp);
    if hovered { tx = gx; ty = gy; }
    if !hovered && hypot(tx - g.x, ty - g.y) < 3.0 {
        g.wp = (g.wp + 1) % wp_count(r);
        tx = wp_x(r, g.wp);
        ty = wp_y(r, g.wp);
    }
    g.moving = false;
    g.wheeling = false;
    if hypot(tx - g.x, ty - g.y) >= 3.0 {
        let diff = angle_delta(g.h, atan2(ty - g.y, tx - g.x));
        let ranks = ranks_of(r);
        let half_width = (files - 1) / 2.0 * SP;
        // The outer rear man walks furthest when the block wheels. He may only walk at the
        // regiment's speed, so that sets how fast the whole block may turn.
        let outer = hypot(files * SP, ranks_of(r) * SP);
        let omega = 12.0 / outer;
        g.moving = true;
        if abs(diff) > 2.4 { g.about = true; }
        if abs(diff) < 0.05 { g.about = false; }
        if g.about {
            // About-face: turn on the spot around the middle of the block.
            let depth = (ranks - 1) * SP / 2.0;
            let cx = g.x - cos(g.h) * depth;
            let cy = g.y - sin(g.h) * depth;
            g.h = g.h + clamp(diff, -2.0 * DT, 2.0 * DT);
            g.x = cx + cos(g.h) * depth;
            g.y = cy + sin(g.h) * depth;
            g.wheeling = false;
        } else {
            if abs(diff) > 0.05 {
                // Wheel: the block pivots about the front corner on the side it turns towards.
                let side = if diff > 0.0 { 1.0 } else { -1.0 };
                let turn = clamp(diff, -omega * DT, omega * DT);
                let pivot_x = g.x - sin(g.h) * side * half_width;
                let pivot_y = g.y + cos(g.h) * side * half_width;
                let ox = g.x - pivot_x;
                let oy = g.y - pivot_y;
                g.x = pivot_x + ox * cos(turn) - oy * sin(turn);
                g.y = pivot_y + ox * sin(turn) + oy * cos(turn);
                g.h = g.h + turn;
                g.px = pivot_x;
                g.py = pivot_y;
                g.wheeling = true;
            } else {
                g.x = g.x + cos(g.h) * WALK * DT;
                g.y = g.y + sin(g.h) * WALK * DT;
                g.h = g.h + diff * 3.0 * DT;
            }
        }
    }
    regs[r] = g;
}

fn move_men(r: i64, chase: bool, t: f64) {
    let g = regs[r];
    for i in PER {
        var m = men[r * PER + i];
        if !m.alive { continue; }
        let goal_x = slot_x(g, m);
        let goal_y = slot_y(g, m);
        if chase {
            // Each man aims for his slot, a little unsteadily, at a capped speed, with some lag.
            let jx = 0.35 * sin(t * 3.1 + i * 1.9 + r);
            let jy = 0.35 * sin(t * 2.3 + i * 2.7 + r * 2);
            var wx = (goal_x + jx - m.x) * 7.0;
            var wy = (goal_y + jy - m.y) * 7.0;
            let want = hypot(wx, wy);
            if want > MAN_MAX { wx = wx * MAN_MAX / want; wy = wy * MAN_MAX / want; }
            let ease = min(1.0, 12.0 * DT);
            m.vx = m.vx + (wx - m.vx) * ease;
            m.vy = m.vy + (wy - m.vy) * ease;
            m.x = m.x + m.vx * DT;
            m.y = m.y + m.vy * DT;
        } else {
            // Glued to the slot: no lag, no walking, the block is one rigid tile.
            m.vx = (goal_x - m.x) / DT;
            m.vy = (goal_y - m.y) / DT;
            m.x = goal_x;
            m.y = goal_y;
        }
        let speed = hypot(m.vx, m.vy);
        // He faces the way he walks; when standing still he faces as the regiment does.
        var look = g.h;
        if chase && speed > 2.5 { look = atan2(m.vy, m.vx); }
        m.face = m.face + angle_delta(m.face, look) * min(1.0, 8.0 * DT);
        var stride = speed;
        if g.moving && chase { stride = max(speed, 9.0); }
        if g.moving && !chase { stride = 9.0; }
        m.phase = m.phase + stride * DT * 0.9;
        men[r * PER + i] = m;
    }
}

fn step(chase: bool, files: i64, hover: bool, gx: f64, gy: f64) {
    tick += 1;
    let t = tick * DT;
    if files != files_now {
        for r in 3 { assign(r, files); }
        files_now = files;
    }
    for k in shot_count() {
        if floor(shot_time(k) * 30 + 0.5) as i64 == tick { fall(shot_reg(k), shot_man(k)); }
    }
    // The pointer is an order for the nearest regiment.
    var ordered = -1;
    if hover {
        var best = 1.0e9;
        for r in 3 {
            let d = hypot(regs[r].x - gx, regs[r].y - gy);
            if d < best { best = d; ordered = r; }
        }
    }
    for r in 3 {
        move_regiment(r, files, ordered, gx, gy);
        move_men(r, chase, t);
    }
}

// ---- drawing ----

fn scenery() {
    rect(0.0, 0.0, 160.0, 12.0, "#8fbbe0");
    rect(0.0, 12.0, 160.0, 10.0, "#a6cbe8");
    rect(0.0, 22.0, 160.0, 10.0, "#bdd9ee");
    ell(24.0, 8.0, 12.0, 2.4, "#e9f2fa");
    ell(112.0, 15.0, 15.0, 2.6, "#e9f2fa");
    ell(30.0, 31.0, 54.0, 5.0, "#7d9fa0");
    ell(128.0, 31.0, 48.0, 4.0, "#6f9396");
    rect(0.0, TOP, 160.0, 70.0, "#5e9347");
    for band in 8 {
        rect(0.0, TOP + band * 9.0, 160.0, 4.5, "#66994d");
    }
    let tx = [8.0, 20.0, 66.0, 90.0, 140.0, 152.0];
    for i in 6 {
        rect(tx[i] - 0.6, TOP - 3.0, 1.2, 4.0, "#5a3f2a");
        ell(tx[i], TOP - 6.0, 3.4, 4.0, "#2f6b3a");
        ell(tx[i] - 0.8, TOP - 7.0, 1.8, 2.0, "#3b8248");
    }
}

fn draw_man(m: Man, r: i64, time: f64) {
    let x = sx(m.x);
    let y = sy(m.y);
    let dx = cos(m.face);
    let dy = sin(m.face);
    let step_a = max(0.0, sin(m.phase));
    let step_b = max(0.0, -sin(m.phase));
    ell(x, y, 2.2, 0.9, "#3f6e38");
    // The drawing follows the walking direction: face and spear point where he goes.
    let tip_x = x + dx * 4.6;
    let tip_y = y - 3.8 + dy * 2.6 - 1.2;
    if dy < 0.0 { line(x, y - 3.6, tip_x, tip_y, "#d9dbe6"); }
    rect(x - 1.4, y - 2.0 - step_a, 1.0, 2.0 + step_a, "#3a2e2a");
    rect(x + 0.4, y - 2.0 - step_b, 1.0, 2.0 + step_b, "#3a2e2a");
    rect(x - 1.8, y - 5.4, 3.6, 3.6, colour(r));
    rect(x - 1.8, y - 3.2, 3.6, 0.7, colour_dark(r));
    rect(x - 1.2, y - 7.4, 2.4, 2.2, "#aab0c4");
    if dy > -0.35 { rect(x - 0.7 + dx * 0.7, y - 6.6, 1.4, 1.1, "#e8b78e"); }
    if dy >= 0.0 { line(x, y - 3.6, tip_x, tip_y, "#d9dbe6"); }
    if m.bearer {
        let top = y - 17.0;
        let wave = sin(time * 5.0) * 0.8;
        line(x + 1.8, y - 3.0, x + 1.8, top, "#5a4630");
        quad(x + 1.8, top, x + 8.8, top + 0.6 + wave, x + 8.8, top + 5.6 + wave, x + 1.8, top + 5.0, colour(r));
        quad(x + 1.8, top + 1.8, x + 8.8, top + 2.4 + wave, x + 8.8, top + 3.8 + wave, x + 1.8, top + 3.2, "#f3f4ff");
        rect(x + 1.2, top - 1.0, 1.2, 1.2, "#ffda83");
    }
}

fn draw_fallen(d: Mark) {
    if d.tick < 0 { return; }
    let x = sx(d.x);
    let y = sy(d.y);
    ell(x, y, 3.0, 0.9, "#3f6e38");
    rect(x - 2.0, y - 1.6, 4.0, 1.6, "#8f95ad");
    rect(x - 3.0, y - 1.6, 1.2, 1.2, "#e8b78e");
}

export "regiment-formation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let chase = toggle("chase");
    let show = toggle("slots");
    let files = clamp(number_control("files", 5.0), 3.0, 8.0) as i64;
    let sim = time % LOOP;
    let which = floor(time / LOOP) as i64;
    let target = floor(sim * 30) as i64;
    if tick < 0 || target < tick || which != loop_no || files_now == 0 {
        initialize(files);
        loop_no = which;
    }
    let gx = px;
    let gy = (py - TOP) / TILT;
    var spins = 0;
    while tick < target && spins < 1200 {
        step(chase, files, hover && target - tick <= 2, gx, gy);
        spins += 1;
    }

    scenery();
    for d in dead { draw_fallen(d); }

    // Faint marks show where each slot is; the line shows how far its man lags behind it.
    if show {
        for r in 3 {
            let g = regs[r];
            for i in PER {
                let m = men[r * PER + i];
                if !m.alive { continue; }
                let gxs = sx(slot_x(g, m));
                let gys = sy(slot_y(g, m));
                let lag = hypot(gxs - sx(m.x), gys - sy(m.y));
                if lag > 1.2 { line(sx(m.x), sy(m.y), gxs, gys, colour(r), 1.0, 1.0); }
                rect(gxs - 1.0, gys - 0.4, 2.0, 0.8, "#f3f4ff");
            }
            if g.wheeling { ring(sx(g.px), sy(g.py), 1.8, "#ffffff"); }
        }
    }

    // Depth sort the soldiers: the ones lower on screen are nearer and are drawn last.
    var order: i64[60] = [0; 60];
    var n = 0;
    for k in 60 {
        if !men[k].alive { continue; }
        var slot = n;
        while slot > 0 && men[order[slot - 1]].y > men[k].y {
            order[slot] = order[slot - 1];
            slot -= 1;
        }
        order[slot] = k;
        n += 1;
    }
    for j in n {
        let k = order[j];
        draw_man(men[k], k / PER, time);
    }

    // Cannon shots arrive from above and land on the man they were aimed at.
    let now = tick * DT;
    for k in shot_count() {
        let lead = shot_time(k) - now;
        if lead > 0.0 && lead < 0.7 {
            let victim = men[shot_reg(k) * PER + shot_man(k)];
            if victim.alive {
                let u = 1.0 - lead / 0.7;
                let bx = sx(victim.x) + 34.0 * (1.0 - u);
                let by = sy(victim.y) - 3.0 - 70.0 * (1.0 - u) * (1.0 - u);
                ell(bx, by, 1.5, 1.5, "#1d1d26");
                ell(bx - 0.4, by - 0.5, 0.5, 0.5, "#8f95ad");
                line(bx, by, bx + 5.0, by - 4.0, "#f3f4ff", 1.0, 1.0);
            }
        }
    }
    for p in puffs {
        let age = tick - p.tick;
        if age >= 0 && age < 20 {
            let u = age / 20.0;
            opacity(1.0 - u);
            ell(sx(p.x), sy(p.y) - 2.0, 2.0 + 5.0 * u, 1.5 + 3.0 * u, "#d6c9a8");
            opacity(1.0);
        }
    }

    // The pointer is the order: a flag on the ground, and a line from the regiment that heard it.
    if hover {
        var near = 0;
        var best = 1.0e9;
        for r in 3 {
            let d = hypot(regs[r].x - gx, regs[r].y - gy);
            if d < best { best = d; near = r; }
        }
        line(sx(regs[near].x), sy(regs[near].y), px, py, colour(near), 2.0, 2.0);
        line(px, py, px, py - 7.0, "#f3f4ff");
        quad(px, py - 7.0, px + 5.0, py - 5.5, px, py - 4.0, px, py - 7.0, colour(near));
        ring(px, py, 2.0, "#f3f4ff");
    }
}
