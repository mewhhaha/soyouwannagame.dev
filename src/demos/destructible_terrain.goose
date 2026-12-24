namespace destructible_terrain_lesson;
import stage;
import kit;
import sideview;
import std;
import math;

// The level is a 160x100 bitmap mask: 1 is ground, 0 is air. Blasts carve circles out of the
// mask, physics reads the same mask, and the picture is built from it too: one cell is one small
// block of earth. Nothing else needs to know that the level changed.

let LOOP = 10.5;
let GRAV = 150.0;        // pixels per second squared, for shells
let SPEED = 140.0;       // muzzle speed
let BEDROCK = 95;        // the bottom rows are never erased
let SHOTS = [76.0, 94.0, 108.0, 139.0];   // where the autopilot aims, by x

var mask: u8[16000] = [0;16000];     // the level: 1 is ground, 0 is air
var burnt: u8[16000] = [0;16000];    // ground singed by a blast
var open_air: u8[16000] = [0;16000]; // air that connects to the sky; the rest is cave
var queue: i64[16000] = [0;16000];
var look: u8[16000] = [0;16000];     // what each cell is drawn as: grass, a band of earth, ash...
var pixels: u8[64000] = [0;64000];   // the mask view
var mask_dirty = true;

struct Blob {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, face: f64 = 1, hurt: f64 = 0, home: f64 = 0,
}
struct Shell { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false,
               tx: f64[8] = [0.0;8], ty: f64[8] = [0.0;8], tick: i64 = 0 }
struct Chunk { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, grass: bool = false }
struct Boom { x: f64 = 0, y: f64 = 0, r: f64 = 0, born: f64 = -99 }

struct World {
    me: Blob = Blob { home: 14 },
    foe: Blob = Blob { face: -1, home: 142 },
    shell: Shell = Shell {},
    chunks: Chunk[48] = [Chunk {}; 48],
    chunk_head: i64 = 0,
    booms: Boom[4] = [Boom {}; 4],
    boom_head: i64 = 0,
    elev: f64 = 0.5,         // how far the barrel is raised, in radians
    cool: f64 = 0,
}
var w = World {};

fn solid(x: i64, y: i64) -> bool {
    if x < 0 || x >= 160 || y < 0 || y >= 100 { return false; }
    return mask[y * 160 + x] != 0;
}

// ---- building and breaking the level ----

fn ground_top(x: f64) -> f64 {
    var top = 60.0 + 9.0 * sin(x * 0.035 + 0.6) + 5.0 * sin(x * 0.09 + 1.9) + 2.5 * sin(x * 0.21);
    top -= 20.0 * exp(-(x - 86.0) * (x - 86.0) / 300.0);
    // Flat ledges at both ends for the two worms.
    let flat = clamp((x - 24.0) / 14.0, 0.0, 1.0) * clamp((136.0 - x) / 14.0, 0.0, 1.0);
    return 64.0 * (1.0 - flat) + top * flat;
}

fn build_level() {
    for x in 160 {
        let top = floor(ground_top(x)) as i64;
        for y in 100 {
            mask[y * 160 + x] = if y >= top { 1 } else { 0 };
            burnt[y * 160 + x] = 0;
        }
    }
    // A sealed cave inside the hill: nothing shows until a shell opens it.
    for y in 100 {
        for x in 160 {
            if hypot(x - 92.0, y - 54.0) < 6.5 { mask[y * 160 + x] = 0; }
        }
    }
    mask_dirty = true;
}

// Mark the air that connects to the sky. Sealed air is drawn as a dark cave, not as sky.
fn find_sky() {
    var count = 0;
    for i in 16000 { open_air[i] = 0; }
    for x in 160 {
        if mask[x] == 0 { open_air[x] = 1; queue[count] = x; count += 1; }
    }
    var head = 0;
    while head < count {
        let i = queue[head];
        head += 1;
        let x = i % 160;
        let y = i / 160;
        for k in 4 {
            let nx = x + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = y + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if nx >= 0 && nx < 160 && ny >= 0 && ny < 100 {
                let j = ny * 160 + nx;
                if mask[j] == 0 && open_air[j] == 0 { open_air[j] = 1; queue[count] = j; count += 1; }
            }
        }
    }
    mask_dirty = true;
}

// Decide what every cell looks like, then join equal neighbours into bigger blocks.
fn paint_ground() {
    for x in 160 {
        var run = 0;
        var roof = false;       // is there ground above this cell?
        var grassy = false;
        for y in 100 {
            let i = y * 160 + x;
            if mask[i] == 0 { run = 0; look[i] = 0; continue; }
            if run == 0 { grassy = !roof; }
            roof = true;
            run += 1;
            let band = floor((y + 3 * sin(x * 0.07)) / 6.0) as i64;
            look[i] = if y >= BEDROCK { 7 }
                else if burnt[i] != 0 { 6 }
                else if grassy && run <= 2 { 1 }
                else if grassy && run <= 4 { 2 }
                else { (3 + band % 3) as u8 };
        }
    }
    find_slabs(look[..], 160, 100, 8);
    mask_dirty = false;
}

// Erase every pixel inside the circle. With `tiles` on, erase whole 8x8 tiles.
fn carve(cx: f64, cy: f64, r: f64, tiles: bool) {
    let x0 = max(floor(cx - r) as i64 - 9, 0);
    let x1 = min(ceil(cx + r) as i64 + 9, 159);
    let y0 = max(floor(cy - r) as i64 - 9, 0);
    let y1 = min(ceil(cy + r) as i64 + 9, BEDROCK - 1);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if mask[i] == 0 { continue; }
            var d = hypot(x + 0.5 - cx, y + 0.5 - cy);
            if tiles {
                let tx = (x / 8 * 8) as f64;
                let ty = (y / 8 * 8) as f64;
                d = hypot(clamp(cx, tx, tx + 8) - cx, clamp(cy, ty, ty + 8) - cy);
            }
            if d < r {
                mask[i] = 0;
                burnt[i] = 0;
            } else if !tiles && d < r + 2.8 {
                burnt[i] = 1;    // singed blast rim
            }
        }
    }
    mask_dirty = true;
}

fn spawn_chunks(cx: f64, cy: f64, r: f64) {
    for k in 14 {
        let a = k * 2.4 + w.chunk_head;
        let s = 25.0 + (k * 37 % 50);
        w.chunks[w.chunk_head] = Chunk { cx + cos(a) * r * 0.6, cy + sin(a) * r * 0.6,
            cos(a) * s, -abs(sin(a)) * s - 25.0, 0.95, k % 3 == 0 };
        w.chunk_head = (w.chunk_head + 1) % 48;
    }
}

fn explode(x: f64, y: f64, radius: f64, tiles: bool) {
    w.shell.live = false;
    carve(x, y, radius, tiles);
    find_sky();
    spawn_chunks(x, y, radius);
    w.booms[w.boom_head] = Boom { x, y, radius, sim_time() };
    w.boom_head = (w.boom_head + 1) % 4;
    knock(w.me, x, y, radius);
    knock(w.foe, x, y, radius);
}

fn knock(b: Blob&, x: f64, y: f64, radius: f64) {
    let d = hypot(b.x - x, b.y - 3.6 - y);
    if d < radius + 6.0 {
        b.vx = (b.x - x) / max(d, 1.0) * 70.0;
        b.vy = -85.0;
        b.hurt = 0.45;
    }
}

// ---- the worms ----

fn slide(b: Blob&, dx: f64) {
    let nx = b.x + dx;
    let col = floor(nx) as i64;
    let row = floor(b.y) as i64;
    var k = 0;
    while solid(col, row - 1 - k) && k < 4 { k += 1; }
    if k < 3 {
        b.x = nx;
        if k > 0 { b.y = (row - k) as f64; }
    } else {
        b.vx = 0;
    }
}

fn live_blob(b: Blob&, walk: f64) {
    let ground = b.vy >= 0 && solid(floor(b.x) as i64, floor(b.y) as i64);
    b.hurt = max(0.0, b.hurt - STEP);
    let drift = b.vx * STEP;
    if walk != 0 || drift != 0 { slide(b, walk * STEP + drift); }
    b.vx *= if ground { 0.93 } else { 0.995 };
    if ground {
        b.vy = 0;
    } else {
        b.vy += 300.0 * STEP;
        b.y += b.vy * STEP;
        if b.vy > 0 && solid(floor(b.x) as i64, floor(b.y) as i64) {
            b.y = floor(b.y);
            b.vy = 0;
        }
    }
    if b.y > 104.0 || b.x < -4.0 || b.x > 164.0 {
        b.x = b.home;
        b.y = ground_top(b.home);
        b.vx = 0;
        b.vy = 0;
    }
}

// ---- one fixed step ----

fn step(ctrl: Pad, radius: f64, tiles: bool) {
    w.cool = max(0.0, w.cool - STEP);
    w.elev = clamp(w.elev - ctrl.y * 1.4 * STEP, 0.1, 1.45);
    if ctrl.x != 0 { w.me.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    var me .= w.me;
    live_blob(me, ctrl.x * 22.0);
    var foe .= w.foe;
    live_blob(foe, 0.0);

    if ctrl.action_pressed && !w.shell.live && w.cool <= 0 {
        let dx = me.face * cos(w.elev);
        let dy = -sin(w.elev);
        w.shell = Shell { me.x + dx * 6.5, me.y - 4.8 + dy * 6.5, dx * SPEED, dy * SPEED, true };
        w.cool = 0.4;
    }
    if w.shell.live {
        var s .= w.shell;
        s.vy += GRAV * STEP;
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.tick += 1;
        if s.tick % 5 == 0 {
            for i in 7 {
                s.tx[7 - i] = s.tx[6 - i];
                s.ty[7 - i] = s.ty[6 - i];
            }
            s.tx[0] = s.x;
            s.ty[0] = s.y;
        }
        let hit_foe = hypot(s.x - foe.x, s.y - foe.y + 3.5) < 4.5;
        if solid(floor(s.x) as i64, floor(s.y) as i64) || hit_foe {
            explode(s.x, s.y, radius, tiles);
        } else if s.x < -3.0 || s.x > 163.0 || s.y > 104.0 {
            s.live = false;
        }
    }

    for i in 48 {
        var c .= w.chunks[i];
        if c.life > 0 {
            c.vy += 260.0 * STEP;
            c.x += c.vx * STEP;
            c.y += c.vy * STEP;
            c.life -= STEP;
        }
    }
}

fn replay(world: World) -> Input {
    let t = sim_time();
    var k = 0;
    if t >= 2.1 { k = 1; }
    if t >= 4.3 { k = 2; }
    if t >= 6.5 { k = 3; }
    let fire = 1.0 + 2.2 * k;
    var want = 0.5 * asin(clamp(GRAV * (SHOTS[k] - world.me.x - 6.0) / (SPEED * SPEED), -1.0, 1.0));
    if k >= 2 { want = PI / 2.0 - want; }
    var up = 0.0;
    if world.elev < want - 0.01 { up = -1.0; }
    if world.elev > want + 0.01 { up = 1.0; }
    return Input { y: up, action: t >= fire && t < fire + 0.1 };
}

let DEEP = 26.0;     // how far the land goes back
let LANE = -7.0;     // the worms and the shell move this far behind the front

fn island(time: f64) {
    side3(time, 0.2, "#3fb4ff", "#fff0d0");
    shape3(BLOCK, 80, -60, -6, 700, 420, 8, "#2cc0ea", WAVES);
    shape3(BALL, 30, -190, 52, 15, 15, 15, "#ffe88a", NEON);
    for i in 5 {
        let x = -20 + i * 48.0;
        shape3(BALL, x, -150, -8, 46, 24, 40 + 18 * scenic_seed(i + 3), if i % 2 == 0 { "#7ee0a0" } else { "#a0e87a" });
    }
    for i in 5 {
        let x = ((i * 47 + time * 2.2) % 230) - 34;
        for k in 3 { shape3(BALL, x + k * 9 - 9, -160, 52 + (i * 7 % 13), 17 - 5 * abs(k - 1.0), 9, 10 - 2 * abs(k - 1.0), "#ffffff"); }
    }
    // The back of the hill, seen through a hole or a sealed cave.
    for i in 40 {
        let x = i * 4 + 2.0;
        let z = high(ground_top(x)) - 3;
        shape3(CUBE, x, -DEEP - 1, z / 2, 4, 2, z, "#7a4a68", GRAIN);
    }
}

fn land(tiles: bool) {
    if mask_dirty { paint_ground(); }
    for n in slab_count {
        let b = slabs[n];
        let c = ["#000000", "#8cf060", "#4fc85a", "#f0a468", "#e08e58", "#f8b87c", "#5a3a5e", "#8a7cf0"][b.kind];
        let lip = if b.kind == 1 { 1.4 } else { 0.0 };
        shape3(CUBE, b.x + b.w / 2.0, -DEEP / 2 + lip / 2, high(b.y + b.h / 2.0), b.w, DEEP + lip, b.h, c, if b.kind > 2 && b.kind < 6 { GRAIN } else { 0.0 });
    }
    // Flowers and bushes on ground that has never been touched.
    for i in 26 {
        let x = 3 + i * 6 + (i * 5 % 4);
        let y = floor(ground_top(x as f64)) as i64;
        if !solid(x, y) || solid(x, y - 1) || burnt[y * 160 + x] != 0 { continue; }
        let z = high(y);
        let back = -13 - (i * 7 % 10) * 1.0;
        if i % 4 == 0 {
            pine3(x, back - 2, z, 0.55 + 0.25 * scenic_seed(i));
        } else {
            rod3(x, back, z, x, back, z + 2.6, 0.35, "#2f9a56");
            shape3(BALL, x, back, z + 3, 2.4, 2.4, 1.8, ["#ff8fc0", "#ffffff", "#ffd23c"][i % 3]);
        }
    }
}

// A worm: a stack of soft rings that squash as it moves, and a big face.
fn worm(b: Blob, me: bool) {
    let hurt = b.hurt > 0;
    let moving = abs(b.vx) > 2;
    let t = sim_time();
    let squash = 1 + 0.06 * sin(t * (if moving { 16.0 } else { 4.0 }) + b.home);
    let skin = if hurt && ((b.hurt * 24) as i64) % 2 == 0 { "#ffffff" } else if me { "#ff9fb8" } else { "#8fe08a" };
    push3(b.x, LANE, high(b.y), if b.face > 0 { 0.6 } else { PI - 0.6 }, 0, clamp(b.vx * b.face * 0.008, -0.6, 0.6), 1.12);
    shape3(BALL, -3.4, 0, 1.3, 5, 4.4, 2.8, skin);
    shape3(BALL, -0.8, 0, 2, 6, 5.8, 4.4 * squash, skin);
    shape3(BALL, 0, 0, 4.8 * squash, 5.6, 5.8, 4.8, skin);
    shape3(BALL, 0.6, 0, 8.6 * squash, 7, 7, 6.6, skin);
    let z = 9.2 * squash;
    for k in 2 {
        let side = k * 2 - 1.0;
        shape3(BALL, 3.2, side * 1.6, z, 2.2, 2.8, 3.4, "#ffffff");
        shape3(BALL, 4.2, side * 1.5, z - 0.1, 0.8, 1.3, 1.8, "#2a1c4a");
    }
    shape3(BALL, 4, 0, z - 2.6, 0.8, 1.8, if hurt { 1.8 } else { 0.7 }, "#8a2c50");
    if me {
        // A red headband with two tails.
        shape3(DRUM, 0.6, 0, z + 1.7, 6.7, 6.7, 1.4, "#ff3f4e");
        for k in 2 { rod3(-2.6, 0, z + 1.7, -6, k * 2 - 1.0, z + 1.6 + sin(t * 9 + k), 0.55, "#ff3f4e"); }
    } else {
        shape3(BALL, 0.2, 0, z + 1.9, 7.6, 7.8, 5, "#3f8cff", METAL);
        shape3(DRUM, 0.6, 0, z + 1.1, 8.4, 8.6, 0.8, "#2a6ae0");
    }
    pop3();
}

fn bazooka() {
    let m = w.me;
    let kick = clamp((w.cool - 0.2) / 0.2, 0.0, 1.0);
    let dx = m.face * cos(w.elev);
    let dz = sin(w.elev);
    push3(m.x - dx * kick * 2.4, LANE + 4.2, high(m.y - 4.8) - dz * kick * 2.4, 0, 0, atan2(-dz, dx));
    rod3(-4, 0, 0, 7, 0, 0, 1.5, "#ffb02e", METAL);
    shape3(DRUM, 6.6, 0, 0, 4.4, 4.4, 2, "#ff5f5c", METAL, 0, 0, PI / 2);
    shape3(DRUM, -4, 0, 0, 4.2, 4.2, 1.6, "#ff5f5c", METAL, 0, 0, PI / 2);
    shape3(BLOCK, 0, 0, -2, 1.4, 1.4, 3, "#5a3a5e");
    pop3();
    // Where it points.
    for k in 4 {
        let reach = 14 + k * 4.6;
        shape3(GEM, m.x + dx * reach, LANE, high(m.y - 4.8) + dz * reach, 1.7 - k * 0.2, 1.7 - k * 0.2, 1.7 - k * 0.2, "#fff0a0", NEON);
    }
}

fn blasts() {
    for i in 4 {
        let b = w.booms[i];
        let age = sim_time() - b.born;
        if age < 0 || age > 0.6 { continue; }
        let z = high(b.y);
        if age < 0.2 {
            let u = 1 - age / 0.2;
            side_light(b.x, 4, z, b.r * 3.4 * u);
            shape3(BALL, b.x, LANE, z, b.r * 2.3 * (0.5 + 0.5 * u), b.r * 1.6 * u, b.r * 2.3 * (0.5 + 0.5 * u), if u > 0.5 { "#fff4c0" } else { "#ffb52e" }, NEON);
        }
        let u = age / 0.6;
        for k in 12 {
            let a = k * 0.524 + b.born;
            let far = b.r * (0.6 + 0.9 * sqrt(u));
            let d = b.r * 0.62 * (1 - u) * (0.7 + 0.5 * scenic_seed(k));
            shape3(BALL, b.x + cos(a) * far, LANE + 4 * sin(k * 2.0), z + sin(a) * far + u * 7, d, d, d, if k % 3 == 0 { "#ffa03c" } else { "#fff0e0" });
        }
    }
}

export "destructible-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let radius = number_control("radius", 9);
    let tiles = toggle("tiles");
    let show_mask = toggle("mask");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        build_level();
        find_sky();
        w.me.x = w.me.home; w.me.y = floor(ground_top(w.me.home));
        w.foe.x = w.foe.home; w.foe.y = floor(ground_top(w.foe.home));
    }
    for i in steps {
        step(tick(replay(w)), radius, tiles);
    }
    let s = w.shell;

    if show_mask {
        // What the game itself sees: the mask, and nothing else.
        for i in 16000 {
            let on = mask[i] != 0;
            put_rgb(pixels[..], i % 160, i / 160, if on { 244.0 } else { 22.0 }, if on { 240.0 } else { 14.0 }, if on { 255.0 } else { 52.0 });
        }
        pixel_buffer(pixels[..], 160, 100);
        for b in [w.me, w.foe] { ring_w(b.x, b.y - 4.5, 4.5, "#8f7cff", 0.8); }
        if s.live {
            // The one cell the shell is reading.
            ring_w(floor(s.x) + 0.5, floor(s.y) + 0.5, 3.6, "#ff5f7c", 0.8);
            rect(floor(s.x), floor(s.y), 1, 1, "#ff1f3a");
        }
        return;
    }

    island(time);
    land(tiles);
    worm(w.foe, false);
    worm(w.me, true);
    bazooka();
    for c in w.chunks {
        if c.life > 0 {
            let d = 2.2 * min(1.0, c.life * 2.5);
            shape3(CUBE, c.x, LANE + 5 * sin(c.vx), high(c.y), d, d, d, if c.grass { "#8cf060" } else { "#e08e58" }, 0, c.life * 9, c.life * 7);
        }
    }
    if s.live {
        for i in 8 {
            if s.tx[i] != 0 {
                let d = 3.4 - i * 0.36;
                shape3(BALL, s.tx[i], LANE, high(s.ty[i]), d, d, d, "#ffffff");
            }
        }
        push3(s.x, LANE, high(s.y), 0, 0, atan2(s.vy, s.vx), 1.3);
        shape3(BALL, 0, 0, 0, 5.4, 3, 3, "#ff4f5e");
        shape3(CONE, -2.6, 0, 0, 3.4, 3.4, 2.6, "#ffd23c", 0, 0, 0, PI / 2);
        shape3(GEM, -4.6, 0, 0, 2, 2, 5, "#ffb52e", NEON, 0, 0, PI / 2);
        pop3();
    }
    blasts();
    finish_side3();
}
