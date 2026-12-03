namespace rubber_hose_film_lesson;
import stage;
import std;
import math;

// The cartoon is drawn flat into `clean` from shapes defined below, then film layers go on top.
var clean: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

struct Pix { r: f64 = 0, g: f64 = 0, b: f64 = 0 }

let LW = 1.5;
// Which of the three redrawn versions of every line is showing, and how far a redraw may stray (pixels).
var drawing = 0.0;
var boil_px = 0.0;

fn hash(x: f64, y: f64, z: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453;
    return s - floor(s);
}
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// The pen never lands in exactly the same place twice: every point of every shape gets its own
// offset for each of the three drawings.
fn jit(seed: f64, axis: f64) -> f64 { (hash(seed, drawing, axis) - 0.5) * 2 * boil_px }
fn width(seed: f64, lw: f64) -> f64 { lw * (1 + (hash(seed, drawing, 9) - 0.5) * 0.12 * boil_px) }

fn circle(x: f64, y: f64, cx: f64, cy: f64, r: f64, seed: f64) -> f64 {
    return hypot(x - cx - jit(seed, 1), y - cy - jit(seed, 2)) - r;
}
fn oval(x: f64, y: f64, cx: f64, cy: f64, rx: f64, ry: f64, seed: f64) -> f64 {
    return (hypot((x - cx - jit(seed, 1)) / rx, (y - cy - jit(seed, 2)) / ry) - 1) * min(rx, ry);
}
// A noodle: a capsule from a to b, each end redrawn on its own.
fn noodle(x: f64, y: f64, ax: f64, ay: f64, bx: f64, by: f64, r: f64, seed: f64) -> f64 {
    let px = ax + jit(seed, 1);
    let py = ay + jit(seed, 2);
    let qx = bx + jit(seed + 1, 1);
    let qy = by + jit(seed + 1, 2);
    let dx = qx - px;
    let dy = qy - py;
    let h = clamp(((x - px) * dx + (y - py) * dy) / (dx * dx + dy * dy), 0.0, 1.0);
    return hypot(x - px - dx * h, y - py - dy * h) - r;
}

// Ink the outline first, then lay the flat colour over the inside.
fn paint(p: Pix&, sd: f64, lw: f64, r: f64, g: f64, b: f64) {
    let line = clamp(0.5 - (sd - lw), 0.0, 1.0);
    p = Pix { mix_value(p.r, 18.0, line), mix_value(p.g, 14.0, line), mix_value(p.b, 16.0, line) };
    let fill = clamp(0.5 - sd, 0.0, 1.0);
    p = Pix { mix_value(p.r, r, fill), mix_value(p.g, g, fill), mix_value(p.b, b, fill) };
}
fn fill_only(p: Pix&, sd: f64, r: f64, g: f64, b: f64) {
    let fill = clamp(0.5 - sd, 0.0, 1.0);
    p = Pix { mix_value(p.r, r, fill), mix_value(p.g, g, fill), mix_value(p.b, b, fill) };
}

fn cloud(x: f64, y: f64, cx: f64, cy: f64, s: f64, seed: f64) -> f64 {
    return min(circle(x, y, cx - 7 * s, cy + 2 * s, 6 * s, seed), min(circle(x, y, cx, cy - 1 * s, 8 * s, seed + 1),
           min(circle(x, y, cx + 8 * s, cy + 2 * s, 6 * s, seed + 2), oval(x, y, cx, cy + 5 * s, 15 * s, 4 * s, seed + 3))));
}

fn shade(x: f64, y: f64, time: f64) -> Pix {
    // The hero steps on twos: a new pose twelve times a second.
    let t = floor(time * 12) / 12;
    let ph = t * 6.5;
    let bob = 2.5 * abs(sin(ph));
    let hb = bob * 1.3;
    var p = Pix { 150.0, 208.0, 232.0 };
    let bg = 1.0;

    // Backdrop: a sun with a face, two clouds, two hills and a strip of ground.
    paint(p, circle(x, y, 126, 24, 12, 1), bg, 255.0, 214.0, 70.0);
    fill_only(p, circle(x, y, 121.5, 21, 1.4, 2), 40.0, 30.0, 20.0);
    fill_only(p, circle(x, y, 131, 21, 1.4, 3), 40.0, 30.0, 20.0);
    let smile = max(abs(hypot(x - 126 - jit(4, 1), y - 24 - jit(4, 2)) - 6.5) - 0.7, 3.0 - (y - 24));
    fill_only(p, smile, 40.0, 30.0, 20.0);
    let drift = (time * 3) % 220;
    paint(p, cloud(x, y, 20 + drift - 40, 20, 1.0, 10), bg, 255.0, 255.0, 255.0);
    paint(p, cloud(x, y, (95 + drift) % 220 - 30, 52, 0.8, 20), bg, 255.0, 255.0, 255.0);
    paint(p, oval(x, y, 30, 100, 90, 34, 30), bg, 112.0, 188.0, 90.0);
    paint(p, oval(x, y, 150, 104, 74, 28, 31), bg, 84.0, 160.0, 72.0);
    paint(p, 87 - y + jit(32, 2), bg, 60.0, 134.0, 60.0);
    fill_only(p, oval(x, y, 80, 92, 24, 3.2, 33), 40.0, 100.0, 46.0);

    // The hero: ears, torso, shorts, legs and boots, arms, then the head with its face.
    paint(p, oval(x, y, 69 + 0.15 * sin(ph), 17 - hb, 4.4, 8.5, 40), LW, 242.0, 142.0, 60.0);
    fill_only(p, oval(x, y, 69, 18 - hb, 2.0, 5.5, 46), 255.0, 160.0, 170.0);
    paint(p, oval(x, y, 91 - 0.15 * sin(ph), 17 - hb, 4.4, 8.5, 41), LW, 242.0, 142.0, 60.0);
    fill_only(p, oval(x, y, 91, 18 - hb, 2.0, 5.5, 47), 255.0, 160.0, 170.0);
    paint(p, oval(x, y, 80, 60 - bob, 8.5, 9.5, 42), LW, 28.0, 24.0, 30.0);
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        let s = sin(ph + i * PI);
        let lift = 7 * max(0.0, s);
        let hx = 80 + side * 4.5;
        let fx = hx + side * 3 + 4 * cos(ph + i * PI);
        let fy = 88 - lift;
        let hy = 72 - bob;
        let kx = (hx + fx) / 2 + side * 4;
        let ky = (hy + fy) / 2 - 1;
        fill_only(p, noodle(x, y, hx, hy, kx, ky, 2.1, 50 + i * 4), 20.0, 17.0, 20.0);
        fill_only(p, noodle(x, y, kx, ky, fx, fy - 1, 2.1, 52 + i * 4), 20.0, 17.0, 20.0);
        paint(p, oval(x, y, fx + side * 2.5, fy + 1.5, 8.5, 4.4, 60 + i), LW, 150.0, 96.0, 60.0);
    }
    paint(p, oval(x, y, 80, 67 - bob, 10.5, 6, 43), LW, 52.0, 150.0, 160.0);
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        let a = sin(ph + i * PI + PI);
        let sx = 80 + side * 8;
        let sy = 55 - bob;
        let hx = sx + side * (10 + 2 * a);
        let hy = 63 - bob - 8 * a;
        let ex = sx + side * 9;
        let ey = 61 - bob - 2 * a;
        fill_only(p, noodle(x, y, sx, sy, ex, ey, 1.9, 70 + i * 4), 20.0, 17.0, 20.0);
        fill_only(p, noodle(x, y, ex, ey, hx, hy, 1.9, 72 + i * 4), 20.0, 17.0, 20.0);
        paint(p, circle(x, y, hx + side * 1, hy - 1, 4.6, 74 + i), LW, 255.0, 255.0, 255.0);
        fill_only(p, circle(x, y, hx + side * 1 + jit(75 + i, 1), hy - 5.6 + jit(75 + i, 2), 0.0, 77), 255.0, 255.0, 255.0);
    }
    paint(p, circle(x, y, 80, 36 - hb, 16.5, 80), LW, 242.0, 142.0, 60.0);
    paint(p, oval(x, y, 80, 43 - hb, 10.5, 7.5, 81), LW * 0.8, 255.0, 238.0, 205.0);
    fill_only(p, oval(x, y, 80, 39.5 - hb, 3.4, 2.3, 82), 24.0, 20.0, 24.0);
    paint(p, oval(x, y, 80, 46.5 - hb, 3.8, 2.4, 83), LW * 0.7, 150.0, 40.0, 48.0);
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        let ex = 80 + side * 6.8;
        let ey = 30 - hb;
        paint(p, oval(x, y, ex, ey, 5.0, 6.4, 90 + i), LW * 0.9, 255.0, 255.0, 255.0);
        // The pupil is a black disc with a pie slice cut out of it, looking up and ahead.
        let pxc = ex + jit(90 + i, 1) + 0.6;
        let pyc = ey + jit(90 + i, 2) + 1.2;
        let d = hypot(x - pxc, y - pyc);
        let ang = atan2(y - pyc, x - pxc);
        if d < 2.9 && abs(ang + 0.8) > 0.45 {
            p = Pix { 18.0, 14.0, 16.0 };
        } else if d < 2.9 { p = Pix { 255.0, 255.0, 255.0 }; }
    }
    return p;
}

fn colour(x: f64, y: f64, c: i64) -> f64 {
    let fx = clamp(x, 0.0, 158.999);
    let fy = clamp(y, 0.0, 98.999);
    let x0 = floor(fx) as i64;
    let y0 = floor(fy) as i64;
    let tx = fx - x0;
    let ty = fy - y0;
    let i = (y0 * 160 + x0) * 4 + c;
    return mix_value(mix_value(clean[i], clean[i + 4], tx), mix_value(clean[i + 640], clean[i + 644], tx), ty) / 255;
}

export "rubber-hose-film" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let boil = number_control("boil", 1.0);
    let grain = number_control("grain", 1.0);
    let tint = toggle("tint");
    let dust = toggle("dust");
    let vignette = toggle("vignette");
    let bloom = toggle("bloom");
    // The pen strays up to a pixel and a half at full boil. Eight times a second the drawing
    // changes, cycling through three versions.
    boil_px = boil * 0.75;
    drawing = floor(time * 8) % 3;
    for y in 100 {
        for x in 160 {
            let p = shade(x + 0.5, y + 0.5, time);
            put_rgb(clean[..], x, y, p.r, p.g, p.b);
        }
    }
    // Film runs at 24 frames a second, and every frame has its own grain and dust.
    let frame = floor(time * 24);
    let held = floor(time * 12);
    let cx = if hover { px } else { 80.0 };
    let cy = if hover { py } else { 50.0 };
    for y in 100 {
        for x in 160 {
            var cr = colour(x, y, 0);
            var cg = colour(x, y, 1);
            var cb = colour(x, y, 2);
            if bloom {
                // A slight blur, and light spills off the bright areas.
                var br = 0.0;
                var bg = 0.0;
                var bb = 0.0;
                for k in 12 {
                    let a = k * PI / 6;
                    let rad = if k % 2 == 0 { 2.5 } else { 5.0 };
                    br += colour(x + rad * cos(a), y + rad * sin(a), 0);
                    bg += colour(x + rad * cos(a), y + rad * sin(a), 1);
                    bb += colour(x + rad * cos(a), y + rad * sin(a), 2);
                }
                br /= 12;
                bg /= 12;
                bb /= 12;
                let spill = max(0.0, 0.3 * br + 0.59 * bg + 0.11 * bb - 0.55) * 0.9;
                cr = mix_value(cr, br, 0.45) + spill;
                cg = mix_value(cg, bg, 0.45) + spill * 0.95;
                cb = mix_value(cb, bb, 0.45) + spill * 0.8;
            }
            if tint {
                // Faded print: drain most of the colour toward warm sepia and lift the blacks.
                let l = 0.3 * cr + 0.59 * cg + 0.11 * cb;
                cr = 0.07 + 0.88 * mix_value(cr, l * 1.18, 0.45);
                cg = 0.06 + 0.88 * mix_value(cg, l * 0.98, 0.45);
                cb = 0.04 + 0.88 * mix_value(cb, l * 0.72, 0.45);
            }
            if grain > 0 {
                let g = (hash(x, y, frame) - 0.5) * 0.2 * grain;
                let flicker = 1 + (hash(frame, 7, 1) - 0.5) * 0.12 * grain;
                cr = (cr + g) * flicker;
                cg = (cg + g) * flicker;
                cb = (cb + g) * flicker;
            }
            if dust {
                for s in 2 {
                    let sxp = hash(held, s, 11) * 160;
                    let top = hash(held, s, 12) * 50;
                    let reach = 30 + hash(held, s, 13) * 70;
                    if hash(held, s, 14) < 0.7 && abs(x - sxp - 2 * sin(y / 17.0 + s)) < 0.6 && y > top && y < top + reach {
                        cr = cr * 0.5 + 0.5;
                        cg = cg * 0.5 + 0.5;
                        cb = cb * 0.5 + 0.45;
                    }
                }
                for s in 8 {
                    let fx = hash(held, s, 21) * 160;
                    let fy = hash(held, s, 22) * 100;
                    let fr = 0.8 + hash(held, s, 23) * 1.4;
                    if hypot(x - fx, y - fy) < fr {
                        let v = if hash(held, s, 24) < 0.7 { 0.08 } else { 0.97 };
                        cr = mix_value(cr, v, 0.85);
                        cg = mix_value(cg, v, 0.85);
                        cb = mix_value(cb, v, 0.85);
                    }
                }
            }
            if vignette {
                let v = 1 - 0.8 * smoothstep(0.4, 1.2, hypot((x - cx) / 100, (y - cy) / 70));
                cr *= v;
                cg *= v;
                cb *= v;
            }
            put_rgb(pixels[..], x, y, cr * 255, cg * 255, cb * 255);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
