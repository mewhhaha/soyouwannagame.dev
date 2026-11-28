namespace boids_lesson;
import stage;
import math;
import std;

struct Fish { pos: f64[3], vel: f64[3] }
const count = 36;
var school: Fish[36] = [Fish { pos: [0.0;3], vel: [0.0;3] };36];
var tick = -1;

fn initialize() {
    for i in count {
        let a = i * 2.4;
        school[i] = Fish {
            pos: [sin(a) * (10 + i % 20), sin(i * 1.37) * 15, cos(a) * 23],
            vel: [12 * cos(a), 4 * sin(i * 0.8), -12 * sin(a)]
        };
    }
    tick = 0;
}

fn step(separate: bool, align: bool, cohere: bool) {
    // Read a snapshot so every fish sees its neighbours at the same instant.
    let previous = school;
    for fish, i in previous {
        var away = [0.0;3];
        var headings = [0.0;3];
        var offsets = [0.0;3];
        var neighbours = 0;
        for other, j in previous {
            if i == j { continue; }
            let delta = other.pos - fish.pos;
            let d2 = delta[0]*delta[0] + delta[1]*delta[1] + delta[2]*delta[2];
            if d2 > 21 * 21 { continue; }
            neighbours += 1;
            headings += other.vel;
            offsets += delta;
            if d2 < 9 * 9 {
                for axis in 3 { away[axis] -= delta[axis] / max(0.1, d2); }
            }
        }
        var v = fish.vel;
        let bounds = [38.0, 19.0, 31.0];
        for axis in 3 {
            let p = fish.pos[axis];
            var force = (clamp(p, -bounds[axis], bounds[axis]) - p) * 3.2;
            if separate { force += away[axis] * 78; }
            if neighbours > 0 {
                if align { force += (headings[axis] / neighbours - v[axis]) * 1.35; }
                if cohere { force += offsets[axis] / neighbours * 0.8; }
            }
            v[axis] += force / 30;
        }
        let speed = max(0.001, sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2]));
        for axis in 3 {
            v[axis] *= clamp(speed, 10.0, 20.0) / speed;
            school[i].pos[axis] += v[axis] / 30;
        }
        school[i].vel = v;
    }
    tick += 1;
}

// Rotate around the school, then divide by camera depth for perspective.
fn project(pos: f64[3], cs: f64, sn: f64) -> f64[3] {
    let depth = 106 + pos[0]*sn + pos[2]*cs;
    let scale = 130 / max(25.0, depth);
    return [80 + (pos[0]*cs - pos[2]*sn)*scale, 50 - pos[1]*scale, scale];
}

// Draw the outward face of a triangular facet on the fish's convex body.
fn facet(a: f64[3], b: f64[3], c: f64[3], colour: const u8[:]) {
    let winding = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
    if winding > 0 { quad(a[0], a[1], b[0], b[1], c[0], c[1], a[0], a[1], colour); }
}

var water: u8[64000] = [0;64000];
var water_ready = false;
fn draw_water() {
    if !water_ready {
        for y in 100 {
            for x in 160 {
                let depth = y / 100.0;
                let ray = max(0.0, sin(x * 0.18 + y * 0.075) + sin(x * 0.061 + y * 0.025) - 0.45);
                let light = (1 - depth) * (1 - depth) * (0.7 + 0.3 * ray);
                let reef = y > 92 + 5 * sin(x * 0.08) - 0.0017 * (x - 82) * (x - 82);
                if reef { put_rgb(water[..], x, y, 12, 50, 59); }
                else { put_rgb(water[..], x, y, 15 + 30 * light, 61 + 96 * light, 75 + 83 * light); }
            }
        }
        water_ready = true;
    }
    pixel_buffer(water[..], 160, 100);
}

export "boids" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let target = floor(time * 30) as i64;
    if tick < 0 || target < tick { initialize(); }
    let separate = toggle("separation");
    let align = toggle("alignment");
    let cohere = toggle("cohesion");
    while tick < target { step(separate, align, cohere); }
    let angle = if hover { (px / 160 - 0.5) * 2 * PI } else { time * 0.12 + 0.25 };
    let cs = cos(angle);
    let sn = sin(angle);
    draw_water();
    for i in 8 {
        let x = (i * 31 + 6 * sin(time + i)) % 170;
        let y = 99 - (time * 7 + i * 21) % 100;
        ring(x, y, 1.2, "#438598");
    }
    // Painter's order, far to near.
    var order: i64[36] = [0;36];
    var positions: f64[3][36] = [[0.0;3];36];
    for fish, i in school {
        positions[i] = project(fish.pos, cs, sn);
        var slot = i;
        while slot > 0 && positions[order[slot - 1]][2] > positions[i][2] {
            order[slot] = order[slot - 1];
            slot -= 1;
        }
        order[slot] = i;
    }
    for i in order {
        let fish = school[i];
        let v = fish.vel;
        let speed = sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2]);
        let f = [v[0]/speed, v[1]/speed, v[2]/speed];
        let flat = max(0.001, sqrt(f[0]*f[0] + f[2]*f[2]));
        let side = [-f[2]/flat, 0.0, f[0]/flat];
        let up = [-f[1]*f[0]/flat, flat, -f[1]*f[2]/flat];
        // A ring of four vertices around the spine gives the body its thickness.
        let nose = project(fish.pos + f * [5.0;3], cs, sn);
        let tail = project(fish.pos - f * [4.0;3], cs, sn);
        let top = project(fish.pos + up * [2.0;3], cs, sn);
        let belly = project(fish.pos - up * [1.7;3], cs, sn);
        let left = project(fish.pos + side * [1.3;3], cs, sn);
        let right = project(fish.pos - side * [1.3;3], cs, sn);
        let wag = sin(time * 13 + i) * 1.1;
        let fin = fish.pos - f * [6.6;3] + side * [wag;3];
        let tip = project(fin + up * [1.9;3], cs, sn);
        let base = project(fin - up * [1.9;3], cs, sn);
        quad(tail[0], tail[1], tip[0], tip[1], base[0], base[1], tail[0], tail[1], "#ffae64");
        facet(nose, left, top, "#e3f4cc");
        facet(nose, belly, left, "#75aeb6");
        facet(nose, right, belly, "#83bac0");
        facet(nose, top, right, "#b9e5cf");
        facet(tail, top, left, "#a3cfb7");
        facet(tail, left, belly, "#608e9d");
        facet(tail, belly, right, "#74a4ae");
        facet(tail, right, top, "#8dc5ba");
    }
}
