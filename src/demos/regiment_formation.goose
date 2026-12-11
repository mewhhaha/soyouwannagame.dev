namespace regiment_formation_lesson;
import stage;
import std;
import math;

// Warhammer: Dark Omen regiment formation marching, wheeling & closing ranks:
// Orders move only the regiment (position, facing, ranks and files). Every soldier owns
// a slot and marches toward it with capped speed, lag and slight jitter, so blocks ripple
// organically as they wheel, about-face, and step up to fill fallen gaps.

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

fn colour(r: i64) -> const u8[:] { return match r { 0 => "#c83232", 1 => "#2e5ec8", _ => "#dca628" }; }
fn colour_dark(r: i64) -> const u8[:] { return match r { 0 => "#7d1c22", 1 => "#1b3a84", _ => "#966c14" }; }
fn colour_hi(r: i64) -> const u8[:] { return match r { 0 => "#ec5a56", 1 => "#588af0", _ => "#f6cc54" }; }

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
    dead[dead_n % 24] = Mark { x: m.x, y: m.y, h: r as f64, tick: tick };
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

// ---- Warhammer: Dark Omen sunlit medieval fantasy meadow & ranked infantry ----

fn draw_pine(x: f64, y: f64, s: f64) {
    // Ground cast shadow
    ell(x + 1.4 * s, y + 0.6 * s, 3.6 * s, 1.3 * s, "rgba(22, 46, 20, 0.36)");
    // Trunk
    rect(x - 0.65 * s, y - 3.6 * s, 1.3 * s, 3.8 * s, "#4f3622");
    // Three tiered Old World spruce bough crowns (shaded east, sunlit west!)
    tri(x - 4.2 * s, y - 2.4 * s, x, y - 8.2 * s, x + 4.2 * s, y - 2.4 * s, "#1f4e2a");
    tri(x - 3.5 * s, y - 5.2 * s, x, y - 10.8 * s, x + 3.5 * s, y - 5.2 * s, "#266033");
    tri(x - 2.4 * s, y - 7.8 * s, x, y - 12.6 * s, x + 2.4 * s, y - 7.8 * s, "#31763d");
    // Sunlit left bough edge
    tri(x - 3.6 * s, y - 2.6 * s, x, y - 8.0 * s, x - 0.2 * s, y - 2.6 * s, "#3c8848");
    tri(x - 2.2 * s, y - 7.8 * s, x, y - 12.5 * s, x - 0.1 * s, y - 7.8 * s, "#52a256");
}

fn scenery() {
    // 1. Sunlit Old World fantasy sky & warm horizon mist
    grad_rect(0.0, 0.0, 160.0, 32.0, "#558bc4", "#d6e6dc", false);
    radial_glow(34.0, 12.0, 44.0, "rgba(255, 246, 210, 0.42)", "rgba(255, 246, 210, 0.0)");

    // Soft sunlit cumulus clouds
    ell(26.0, 9.0, 14.0, 3.0, "#d7e4ef");
    ell(24.0, 8.0, 11.0, 2.5, "#f4f8fc");
    ell(33.0, 8.6, 8.5, 2.0, "#f4f8fc");
    ell(112.0, 13.0, 18.0, 3.4, "#d2e0ec");
    ell(109.0, 12.0, 14.0, 2.8, "#f2f6fb");
    ell(121.0, 12.6, 10.0, 2.2, "#eef4fa");

    // 2. Distant hazy Old World mountain ridges along the horizon
    tri(-8.0, 31.0, 22.0, 17.0, 56.0, 31.0, "#7f99ac");
    tri(-8.0, 31.0, 22.0, 17.0, 24.0, 31.0, "#9ab2c2");
    tri(38.0, 31.0, 68.0, 20.0, 100.0, 31.0, "#7590a4");
    tri(94.0, 31.0, 132.0, 15.0, 172.0, 31.0, "#7a94a8");
    tri(94.0, 31.0, 132.0, 15.0, 134.0, 31.0, "#98b0c0");

    // Distant rolling green meadow foothills
    ell(28.0, 32.0, 58.0, 7.2, "#638c52");
    ell(124.0, 32.0, 60.0, 6.8, "#568049");
    ell(78.0, 33.0, 46.0, 5.2, "#6c9754");

    // 3. Rich sunlit medieval meadow with rolling hill contours & dappled sunlight
    grad_rect(0.0, TOP, 160.0, 70.0, "#5c9242", "#3e6c2d", false);

    // Sweeping rolling hill contour swells across the valley
    opacity(0.32);
    ell(36.0, 44.0, 62.0, 11.0, "#79ad4c");
    ell(128.0, 56.0, 68.0, 13.0, "#73a848");
    ell(52.0, 76.0, 74.0, 15.0, "#2f5724");
    ell(136.0, 88.0, 64.0, 12.0, "#6fa346");
    opacity(1.0);

    // Warm dappled sunlight pools filtering through clouds onto the grass
    radial_glow(32.0, 52.0, 30.0, "rgba(220, 236, 120, 0.22)", "rgba(220, 236, 120, 0.0)");
    radial_glow(118.0, 48.0, 34.0, "rgba(220, 236, 120, 0.20)", "rgba(220, 236, 120, 0.0)");
    radial_glow(78.0, 82.0, 36.0, "rgba(216, 232, 118, 0.16)", "rgba(216, 232, 118, 0.0)");

    // 4. Winding sunlit dirt battlefield road curving from the horizon pass across the meadow
    for s in 0..16 {
        let u0 = s / 16.0;
        let u1 = (s + 1) / 16.0;
        let y0 = TOP + u0 * 70.0;
        let y1 = TOP + u1 * 70.0;
        let cx0 = 78.0 + 16.0 * sin(u0 * 4.2 + 0.3) - 10.0 * u0;
        let cx1 = 78.0 + 16.0 * sin(u1 * 4.2 + 0.3) - 10.0 * u1;
        let w0 = 2.6 + u0 * 7.2;
        let w1 = 2.6 + u1 * 7.2;
        // Soft sandy border & warm ochre wagon road surface
        quad(cx0 - w0 - 1.1, y0, cx0 + w0 + 1.1, y0, cx1 + w1 + 1.1, y1, cx1 - w1 - 1.1, y1, "#847c48");
        quad(cx0 - w0, y0, cx0 + w0, y0, cx1 + w1, y1, cx1 - w1, y1, "#b89966");
        // Sunlit center crown & subtle darker wagon wheel ruts
        quad(cx0 - w0 * 0.45, y0, cx0 + w0 * 0.45, y0, cx1 + w1 * 0.45, y1, cx1 - w1 * 0.45, y1, "#c7aa76");
        line_w(cx0 - w0 * 0.5, y0, cx1 - w1 * 0.5, y1, "rgba(116, 86, 48, 0.45)", 0.55);
        line_w(cx0 + w0 * 0.5, y0, cx1 + w1 * 0.5, y1, "rgba(116, 86, 48, 0.45)", 0.55);
    }

    // Subtle meadow wildflower & grass blade tufts
    for f in 0..18 {
        let fx = ((f * 47 + 13) % 152) as f64 + 4.0;
        let fy = 36.0 + ((f * 29 + 7) % 58) as f64;
        ell(fx, fy, 0.55, 0.4, if f % 3 == 0 { "#f7ec9c" } else { "#88be5c" });
    }

    // 5. Lush Old World pine groves framing the ridge & battlefield flanks
    let gx = [6.0, 12.0, 19.0, 26.0, 56.0, 63.0, 94.0, 102.0, 134.0, 141.0, 148.0, 154.0];
    let gs = [0.95, 1.15, 0.85, 0.72, 0.78, 0.92, 0.82, 0.70, 0.85, 1.05, 1.15, 0.90];
    for i in 12 {
        draw_pine(gx[i], TOP + 1.2 + (i % 2) * 1.4, gs[i]);
    }
    // Two foreground flank pine clusters at edges
    draw_pine(5.0, 52.0, 1.05);
    draw_pine(155.0, 56.0, 1.08);
}

fn draw_pike(x: f64, y: f64, dx: f64, dy: f64) {
    let tip_x = x + dx * 6.8;
    let tip_y = y - 4.4 + dy * 3.4 - 2.0;
    // Ashwood pike shaft
    line_w(x - dx * 1.6, y - 2.6 - dy * 0.8, tip_x, tip_y, "#5c3f26", 0.65);
    // Glinting silver steel spearhead tip!
    let px = tip_x - x;
    let py = tip_y - (y - 3.6);
    let len = max(hypot(px, py), 0.001);
    let ux = px / len;
    let uy = py / len;
    let nx = -uy * 0.85;
    let ny = ux * 0.85;
    tri(tip_x + ux * 2.1, tip_y + uy * 2.1, tip_x - ux * 0.4 + nx, tip_y - uy * 0.4 + ny, tip_x - ux * 0.4 - nx, tip_y - uy * 0.4 - ny, "#eef4ff");
    ell(tip_x + ux * 0.8, tip_y + uy * 0.8, 0.55, 0.55, "#ffffff");
}

fn draw_man(m: Man, r: i64, time: f64) {
    let x = sx(m.x);
    let y = sy(m.y);
    let dx = cos(m.face);
    let dy = sin(m.face);
    let step_a = max(0.0, sin(m.phase));
    let step_b = max(0.0, -sin(m.phase));

    // Soft elliptical ground shadow
    ell(x + 0.4, y + 0.3, 2.6, 1.05, "rgba(18, 36, 16, 0.44)");

    // Pike drawn behind soldier when marching away
    if dy < 0.0 { draw_pike(x, y, dx, dy); }

    // Striding legs & leather boots
    rect(x - 1.45, y - 2.2 - step_a * 0.9, 1.05, 2.2 + step_a * 0.9, "#362822");
    rect(x + 0.40, y - 2.2 - step_b * 0.9, 1.05, 2.2 + step_b * 0.9, "#362822");

    // Armored regimental surcoat, steel breastplate highlight & war belt
    round_rect(x - 1.9, y - 5.8, 3.8, 3.8, 0.7, colour(r));
    rect(x - 1.5, y - 5.6, 1.5, 2.4, colour_hi(r));
    rect(x - 1.9, y - 3.3, 3.8, 0.75, "#3a2a20");
    rect(x - 0.45, y - 3.3, 0.9, 0.75, "#e6c35a");

    // Heraldic Heater Shield carried on the soldier's flank
    let sh_x = x - dx * 0.5 - dy * 1.9;
    let sh_y = y - 4.1 + dx * 0.4;
    quad(sh_x - 1.45, sh_y - 1.5, sh_x + 1.45, sh_y - 1.5, sh_x + 1.15, sh_y + 0.8, sh_x - 1.15, sh_y + 0.8, "#c2cad8");
    tri(sh_x - 1.15, sh_y + 0.8, sh_x + 1.15, sh_y + 0.8, sh_x, sh_y + 2.1, "#c2cad8");
    quad(sh_x - 1.05, sh_y - 1.15, sh_x + 1.05, sh_y - 1.15, sh_x + 0.82, sh_y + 0.65, sh_x - 0.82, sh_y + 0.65, colour_dark(r));
    line_w(sh_x - 0.9, sh_y - 0.9, sh_x + 0.7, sh_y + 0.8, "#f3f4ff", 0.55);

    // Steel Kettle / Morion Helmet with sunlit specular glint & warm face
    ell(x, y - 6.7, 1.45, 1.25, "#788296");
    if dy > -0.35 {
        ell(x + dx * 0.5, y - 6.1, 0.95, 0.75, "#e8b990");
    }
    ell(x, y - 7.1, 1.75, 0.85, "#a6b0c4");
    ell(x - 0.45, y - 7.5, 0.75, 0.42, "#eef4ff");

    // Pike drawn in front when marching toward viewer
    if dy >= 0.0 { draw_pike(x, y, dx, dy); }

    // Waving multi-segment regimental war standard!
    if m.bearer {
        let px_pole = x + 1.9;
        let top = y - 18.5;
        line_w(px_pole, y - 2.6, px_pole, top - 1.2, "#5c4228", 0.8);
        // Gilded lance finial
        tri(px_pole, top - 2.8, px_pole - 0.9, top - 0.8, px_pole + 0.9, top - 0.8, "#ffe06e");

        // 3-segment undulating heraldic banner with swallowtail pennant notch!
        let bh = 5.6;
        let w1 = sin(time * 5.6 + r * 1.4) * 0.75;
        let w2 = sin(time * 5.6 + r * 1.4 - 1.1) * 1.15;
        let w3 = sin(time * 5.6 + r * 1.4 - 2.2) * 1.45;
        let x0 = px_pole;
        let x1 = px_pole + 2.8;
        let x2 = px_pole + 5.6;
        let x3 = px_pole + 8.6;
        let y0 = top;
        let y1 = top + 0.3 + w1;
        let y2 = top + 0.6 + w2;
        let y3 = top + 0.9 + w3;
        // Cloth segments with subtle wind-fold shading
        quad(x0, y0, x1, y1, x1, y1 + bh, x0, y0 + bh, colour(r));
        quad(x1, y1, x2, y2, x2, y2 + bh, x1, y1 + bh, colour_hi(r));
        // Swallowtail tip
        quad(x2, y2, x3, y3, x3 - 1.5, y3 + bh * 0.5, x2, y2 + bh * 0.5, colour(r));
        quad(x2, y2 + bh * 0.5, x3 - 1.5, y3 + bh * 0.5, x3, y3 + bh, x2, y2 + bh, colour_dark(r));
        // Crisp cream heraldic horizontal stripe & emblem cross
        quad(x0, y0 + 2.1, x1, y1 + 2.1, x1, y1 + 3.4, x0, y0 + 3.4, "#f5f4e8");
        quad(x1, y1 + 2.1, x2, y2 + 2.1, x2, y2 + 3.4, x1, y1 + 3.4, "#ffffff");
        quad(x0 + 1.5, y0 + 0.4, x0 + 2.5, y0 + 0.5 + w1 * 0.5, x0 + 2.5, y0 + bh - 0.3 + w1 * 0.5, x0 + 1.5, y0 + bh - 0.4, "#f5f4e8");
    }
}

fn draw_fallen(d: Mark) {
    if d.tick < 0 { return; }
    let x = sx(d.x);
    let y = sy(d.y);
    let r = d.h as i64;
    ell(x, y + 0.3, 3.2, 1.1, "rgba(22, 42, 18, 0.44)");
    round_rect(x - 2.3, y - 1.4, 4.4, 1.6, 0.5, colour_dark(r));
    ell(x - 2.4, y - 0.7, 1.0, 0.85, "#8e98ae");
    ell(x + 1.8, y - 0.4, 1.5, 0.8, "#c2cad8");
    ell(x + 1.8, y - 0.4, 1.0, 0.5, colour(r));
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

    // Faint tactical slot markers & wheeling pivot indicator
    if show {
        for r in 3 {
            let g = regs[r];
            for i in PER {
                let m = men[r * PER + i];
                if !m.alive { continue; }
                let gxs = sx(slot_x(g, m));
                let gys = sy(slot_y(g, m));
                let lag = hypot(gxs - sx(m.x), gys - sy(m.y));
                if lag > 1.2 { line_w(sx(m.x), sy(m.y), gxs, gys, colour_hi(r), 0.65, 1.2, 1.2); }
                ell(gxs, gys, 1.15, 0.5, "rgba(248, 250, 255, 0.78)");
            }
            if g.wheeling {
                ring_w(sx(g.px), sy(g.py), 2.2, "#ffe26a", 0.9);
            }
        }
    }

    // Depth sort the soldiers: nearer ranks lower on screen are drawn last.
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

    // Incoming cannonballs arcing across the battlefield with fiery ember trails
    let now = tick * DT;
    for k in shot_count() {
        let lead = shot_time(k) - now;
        if lead > 0.0 && lead < 0.7 {
            let victim = men[shot_reg(k) * PER + shot_man(k)];
            if victim.alive {
                let u = 1.0 - lead / 0.7;
                let bx = sx(victim.x) + 34.0 * (1.0 - u);
                let by = sy(victim.y) - 3.0 - 70.0 * (1.0 - u) * (1.0 - u);
                line_w(bx, by, bx + 7.5, by - 6.0, "rgba(245, 240, 224, 0.58)", 0.9, 1.4, 1.2);
                radial_glow(bx, by, 3.6, "rgba(255, 160, 60, 0.55)", "rgba(255, 120, 40, 0.0)");
                ell(bx, by, 1.55, 1.55, "#1d1e26");
                ell(bx - 0.45, by - 0.5, 0.55, 0.55, "#9da6bc");
            }
        }
    }

    // Layered billowing battle smoke & earth blast clouds on impact
    for p in puffs {
        let age = tick - p.tick;
        if age >= 0 && age < 20 {
            let u = age / 20.0;
            let px_c = sx(p.x);
            let py_c = sy(p.y) - 2.0 - u * 3.5;
            if u < 0.28 {
                opacity(1.0 - u / 0.28);
                radial_glow(px_c, py_c + 1.0, 5.5, "rgba(255, 196, 82, 0.92)", "rgba(255, 90, 20, 0.0)");
            }
            opacity(0.85 * (1.0 - u));
            ell(px_c - 1.5 * u, py_c, 2.2 + 4.8 * u, 1.6 + 3.2 * u, "#cfc6b0");
            ell(px_c + 2.2 * u, py_c - 1.0 * u, 1.8 + 4.0 * u, 1.4 + 2.6 * u, "#e6e0cf");
            opacity(1.0);
        }
    }

    // Tactical pointer march order: dashed line, target ring & fluttering rally pennant
    if hover {
        var near = 0;
        var best = 1.0e9;
        for r in 3 {
            let d = hypot(regs[r].x - gx, regs[r].y - gy);
            if d < best { best = d; near = r; }
        }
        line_w(sx(regs[near].x), sy(regs[near].y), px, py, colour_hi(near), 0.9, 2.2, 2.0);
        ring_w(px, py, 2.4, "#fff6d6", 0.85);
        line_w(px, py, px, py - 8.5, "#f5f4e8", 0.8);
        let fw = sin(time * 7.0) * 0.5;
        quad(px, py - 8.5, px + 5.8, py - 6.8 + fw, px + 4.8, py - 5.4 + fw, px, py - 5.0, colour(near));
    }
}
