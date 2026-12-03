namespace destructible_terrain_lesson;
import stage;
import kit;
import std;
import math;

// The level is a bitmap: one byte per pixel, 1 for ground and 0 for air. There are no tiles
// and no polygons. A shell that lands erases a circle of that bitmap, and everything that
// needs to know "is there ground here?" reads the same bitmap. The picture is just the bitmap
// painted with colours each frame.

let LOOP = 10.5;
let GRAV = 150.0;        // pixels per second squared, for shells
let SPEED = 140.0;       // muzzle speed
let BEDROCK = 95;        // the bottom rows are never erased
let SHOTS = [76.0, 94.0, 108.0, 139.0];   // where the autopilot aims, by x

var mask: u8[16000] = [0;16000];     // the level: 1 is ground, 0 is air
var burnt: u8[16000] = [0;16000];    // ground singed by a blast, only for the paint
var open_air: u8[16000] = [0;16000];  // air that connects to the sky; the rest is cave
var queue: i64[16000] = [0;16000];
var pixels: u8[64000] = [0;64000];
var hills: f64[160] = [0.0;160];     // far hills behind the level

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
    var top = 60 + 9 * sin(x * 0.035 + 0.6) + 5 * sin(x * 0.09 + 1.9) + 2.5 * sin(x * 0.21);
    top -= 20 * exp(-(x - 86) * (x - 86) / 300);
    // Flat ledges at both ends for the two blobs.
    let flat = clamp((x - 24) / 14, 0.0, 1.0) * clamp((136 - x) / 14, 0.0, 1.0);
    return 64 * (1 - flat) + top * flat;
}

fn build_level() {
    for x in 160 {
        let top = floor(ground_top(x)) as i64;
        hills[x] = 46 + 9 * sin(x * 0.05 + 2.0) + 5 * sin(x * 0.13);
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
}

// Mark the air that connects to the sky. Sealed air is drawn as a dark cave, not as sky. It only
// needs redoing when the bitmap changes, so it runs after a blast.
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
}

// Erase every pixel inside the circle. This is the whole trick. With `tiles` on, the same blast
// can only remove whole 8 by 8 squares of ground, which is what a tile map does.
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
                // The distance from the blast to the nearest corner of this pixel's tile.
                let tx = (x / 8 * 8) as f64;
                let ty = (y / 8 * 8) as f64;
                d = hypot(clamp(cx, tx, tx + 8) - cx, clamp(cy, ty, ty + 8) - cy);
            }
            if d < r {
                mask[i] = 0;
                burnt[i] = 0;
            } else if !tiles && d < r + 2.5 {
                burnt[i] = 1;    // singed edge
            }
        }
    }
}

fn spawn_chunks(cx: f64, cy: f64, r: f64) {
    for k in 14 {
        let a = k * 2.4 + w.chunk_head;
        let s = 25 + (k * 37 % 50);
        w.chunks[w.chunk_head] = Chunk { cx + cos(a) * r * 0.6, cy + sin(a) * r * 0.6,
            cos(a) * s, -abs(sin(a)) * s - 25, 0.9, k % 3 == 0 };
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
    // Anyone close enough gets thrown.
    knock(w.me, x, y, radius);
    knock(w.foe, x, y, radius);
}

fn knock(b: Blob&, x: f64, y: f64, radius: f64) {
    let d = hypot(b.x - x, b.y - 3.6 - y);
    if d < radius + 6 {
        b.vx = (b.x - x) / max(d, 1.0) * 70;
        b.vy = -85;
        b.hurt = 0.4;
    }
}

// ---- the blobs ----

// Move sideways. A step up to three pixels tall is climbed, anything taller is a wall.
fn slide(b: Blob&, dx: f64) {
    let nx = b.x + dx;
    let col = floor(nx) as i64;
    let row = floor(b.y) as i64;
    var k = 0;
    while solid(col, row - 1 - k) && k < 4 { k += 1; }
    if k < 3 {
        b.x = nx;
        if k > 0 { b.y = row - k; }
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
        // No ground under the feet: fall, and land on the first ground we reach.
        b.vy += 300 * STEP;
        b.y += b.vy * STEP;
        if b.vy > 0 && solid(floor(b.x) as i64, floor(b.y) as i64) {
            b.y = floor(b.y);
            b.vy = 0;
        }
    }
    if b.y > 104 || b.x < -4 || b.x > 164 {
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
    live_blob(me, ctrl.x * 22);
    var foe .= w.foe;
    live_blob(foe, 0.0);

    if ctrl.action_pressed && !w.shell.live && w.cool <= 0 {
        // The shell leaves the muzzle along the barrel.
        let dx = me.face * cos(w.elev);
        let dy = -sin(w.elev);
        w.shell = Shell { me.x + dx * 6, me.y - 4.5 + dy * 6, dx * SPEED, dy * SPEED, true };
        w.cool = 0.4;
    }
    if w.shell.live {
        var s .= w.shell;
        s.vy += GRAV * STEP;
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.tick += 1;
        if s.tick % 6 == 0 {
            for i in 7 {
                s.tx[7 - i] = s.tx[6 - i];
                s.ty[7 - i] = s.ty[6 - i];
            }
            s.tx[0] = s.x;
            s.ty[0] = s.y;
        }
        let hit_foe = hypot(s.x - foe.x, s.y - foe.y + 3.5) < 4.2;
        if solid(floor(s.x) as i64, floor(s.y) as i64) || hit_foe {
            explode(s.x, s.y, radius, tiles);
        } else if s.x < -3 || s.x > 163 || s.y > 104 {
            s.live = false;
        }
    }

    for i in 48 {
        var c .= w.chunks[i];
        if c.life > 0 {
            c.vy += 260 * STEP;
            c.x += c.vx * STEP;
            c.y += c.vy * STEP;
            c.life -= STEP;
        }
    }
}

// Nobody playing: raise the barrel to each target in turn and fire. The first two dig into the
// hill, the last two lob over it, one into the cave and one at the other blob.
fn replay(world: World) -> Input {
    let t = sim_time();
    var k = 0;
    if t >= 2.1 { k = 1; }
    if t >= 4.3 { k = 2; }
    if t >= 6.5 { k = 3; }
    let fire = 1.0 + 2.2 * k;
    // The angle that lands the shell on the target. The last two shots lob over the hill.
    var want = 0.5 * asin(clamp(GRAV * (SHOTS[k] - world.me.x - 6) / (SPEED * SPEED), -1.0, 1.0));
    if k >= 2 { want = PI / 2 - want; }
    var up = 0.0;
    if world.elev < want - 0.01 { up = -1.0; }
    if world.elev > want + 0.01 { up = 1.0; }
    return Input { y: up, action: t >= fire && t < fire + 0.1 };
}

// ---- painting ----

fn grain(x: i64, y: i64) -> i64 { return (x * 7919 + y * 104729 + x * y * 31) % 97; }

fn paint(show_mask: bool) {
    for x in 160 {
        var run = 0;     // pixels of ground since the last air pixel above
        var covered = false;   // true once this column has had ground, so lower air is a cave
        var grassy = false;    // does this stretch of ground start under open sky?
        for y in 100 {
            let i = y * 160 + x;
            if mask[i] == 0 {
                run = 0;
                if show_mask {
                    put_rgb(pixels[..], x, y, 14, 16, 30);
                    continue;
                }
                // Air sealed off from the sky is a cave: dark, with no sky behind it.
                if open_air[i] == 0 {
                    let dark = if grain(x, y) < 12 { 50 } else { 62 };
                    put_rgb(pixels[..], x, y, dark, dark * 0.72, dark * 0.8);
                    continue;
                }
                let t = y / 100.0;
                var r = mix_value(70, 252, t * t);
                var g = mix_value(112, 196, t * t);
                var b = mix_value(226, 176, t * t);
                if y >= hills[x] {
                    r = r * 0.74; g = g * 0.78; b = b * 0.9;
                }
                let sun = hypot(x - 128.0, y - 20.0);
                if sun < 7 { r = 255; g = 238; b = 168; }
                else if sun < 14 { let k = (14 - sun) / 7 * 0.35; r = mix_value(r, 255, k); g = mix_value(g, 238, k); b = mix_value(b, 190, k); }
                put_rgb(pixels[..], x, y, r, g, b);
                continue;
            }
            if run == 0 { grassy = !covered; }
            let d = if grassy { run } else { 5 };
            run += 1;
            covered = true;
            if show_mask {
                put_rgb(pixels[..], x, y, 238, 240, 250);
                continue;
            }
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            let sp = grain(x, y);
            if y >= BEDROCK {
                r = 62; g = 66; b = 96;
                if sp < 14 { r = 82; g = 86; b = 118; }
            } else if d == 0 {
                r = 150; g = 232; b = 96;
            } else if d < 3 {
                r = 86; g = 184; b = 74;
            } else if d < 5 {
                r = 118; g = 130; b = 70;
            } else {
                let deep = 1 - clamp((y - 40) / 90.0, 0.0, 0.4);
                r = 152 * deep; g = 100 * deep; b = 70 * deep;
                if sp < 9 { r *= 0.8; g *= 0.8; b *= 0.8; }
                if sp > 90 { r += 22; g += 18; b += 14; }
            }
            // Outline: ground that touches air at the side or below is drawn darker.
            if y < BEDROCK && (!solid(x - 1, y) || !solid(x + 1, y) || !solid(x, y + 1)) && d > 0 {
                r *= 0.66; g *= 0.62; b *= 0.62;
            }
            if burnt[i] != 0 {
                r = mix_value(r, 34, 0.6); g = mix_value(g, 26, 0.6); b = mix_value(b, 28, 0.6);
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}

fn draw_blob(b: Blob, body: const u8[:], belly: const u8[:], cannon: bool) {
    let flash = b.hurt > 0 && ((b.hurt * 24) as i64) % 2 == 0;
    let cx = b.x;
    let cy = b.y - 3.6;
    ell(cx, b.y - 0.4, 3.8, 1.0, "#00000044");
    if cannon {
        let dx = b.face * cos(w.elev);
        let dy = -sin(w.elev);
        let bx = cx + dx * 6.5;
        let by = cy - 0.8 + dy * 6.5;
        quad(cx - dy * 1.3, cy - 0.8 + dx * 1.3, bx - dy * 1.1, by + dx * 1.1,
             bx + dy * 1.1, by - dx * 1.1, cx + dy * 1.3, cy - 0.8 - dx * 1.3, "#2b2d44");
    }
    ell(cx, cy, 3.5, 3.5, if flash { "#ffffff" } else { body });
    ell(cx, cy + 1.2, 2.4, 2.0, if flash { "#ffffff" } else { belly });
    let blink = (sim_time() + b.home * 0.13) % 2.4 < 0.12;
    let ex = b.face * 1.2;
    if !blink && !flash {
        rect(cx + ex - 1.6, cy - 1.8, 1.4, 1.9, WHITE);
        rect(cx + ex + 0.4, cy - 1.8, 1.4, 1.9, WHITE);
        rect(cx + ex - 1.6 + (b.face + 1) / 2 * 0.6, cy - 1.2, 0.8, 1.2, INK);
        rect(cx + ex + 0.4 + (b.face + 1) / 2 * 0.6, cy - 1.2, 0.8, 1.2, INK);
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

    paint(show_mask);

    // Chunks of earth thrown up by blasts.
    for i in 48 {
        let c = w.chunks[i];
        if c.life > 0 {
            opacity(clamp(c.life * 3, 0.0, 1.0));
            rect(c.x, c.y, 1.4, 1.4, if c.grass { "#5ec45a" } else { "#9a6348" });
        }
    }
    opacity(1);

    draw_blob(w.foe, "#6fa8ff", "#c2dcff", false);
    draw_blob(w.me, "#ff769d", "#ffc7d6", true);

    // Dots along the barrel show where it points.
    for k in 3 {
        let reach = 13 + k * 4.5;
        opacity(0.75 - k * 0.2);
        rect(w.me.x + w.me.face * cos(w.elev) * reach - 0.5, w.me.y - 4.4 - sin(w.elev) * reach - 0.5, 1.2, 1.2, WHITE);
    }
    opacity(1);

    let s = w.shell;
    if s.live {
        for i in 8 {
            if s.tx[i] != 0 {
                opacity(0.5 - i * 0.06);
                ell(s.tx[i], s.ty[i], 0.9, 0.9, WHITE);
            }
        }
        opacity(1);
        ell(s.x, s.y, 1.6, 1.6, SUN);
        ell(s.x, s.y, 0.8, 0.8, WHITE);
    }

    // The flash of a blast, then a ring that grows and fades.
    for i in 4 {
        let b = w.booms[i];
        let age = sim_time() - b.born;
        if age >= 0 && age < 0.45 {
            if age < 0.1 {
                opacity(1 - age / 0.1);
                ell(b.x, b.y, b.r * 1.15, b.r * 1.15, "#fff3b0");
            }
            opacity(0.8 * (1 - age / 0.45));
            ring(b.x, b.y, b.r + age * 22, SUN);
            opacity(1);
        }
    }
    // In the mask view, mark exactly where a shell is reading the bitmap.
    if show_mask && s.live { rect(floor(s.x), floor(s.y), 1, 1, RED); }
}
