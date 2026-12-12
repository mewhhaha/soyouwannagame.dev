namespace dynamic_river_flow_lesson;
import brook;
import stage;
import math;
import std;
import vec;

// Approximate a boulder by a circle in a uniform current. The correction
// cancels the normal component at the circle and dies away as 1 / r².
// This is an instantaneous flow field. It does not simulate stored water.
fn velocity(dx: f64, dz: f64, radius: f64, rate: f64) -> f64, f64 {
    let d2 = dx*dx+dz*dz;
    if d2 < radius*radius { return 0.0, 0.0; }
    let k = radius*radius/(d2*d2);
    return -rate*2*dx*dz*k, rate*(1+(dx*dx-dz*dz)*k);
}

struct Leaf { x: f64, z: f64, spin: f64 }
var leaves = [Leaf { 0, 0, 0 }; 24];
var tick = -1;
var distance = 0.0;
var last_x = 0.0;
var last_z = 0.0;
var last_r = 0.0;
var last_rate = 0.0;

fn restart() {
    for i in 24 {
        leaves[i] = Leaf { 2.08*sin(i*2.39+0.12), i/2.0-6, i*0.66 };
    }
    tick = 0;
    distance = 0;
    last_x = 100;
}

// A moving obstacle can sweep over a leaf between steps. Put it back on
// the rim before sampling the field. A midpoint sample reduces drift.
fn transport(x: f64, z: f64, r: f64, rate: f64, dt: f64) {
    for i in 24 {
        var p = leaves[i];
        let angle = atan2(p.z-z, p.x-x);
        if hypot(p.x-x, p.z-z) < r+0.076 {
            p.x = x+(r+0.076)*cos(angle);
            p.z = z+(r+0.076)*sin(angle);
        }
        let u, v = velocity(p.x-x, p.z-z, r, rate);
        let a, b = velocity(p.x-x+u*dt*0.5, p.z-z+v*dt*0.5, r, rate);
        p.x += dt*a;
        p.z += dt*b;
        p.spin += dt*(0.6*b-2*a);
        if p.z > 6 || brook::bank(p.x, p.z) > -0.18 {
            p.z = -6;
            p.x = 2.1*sin(i*2.4+0.9*distance);
        }
        leaves[i] = p;
    }
    distance += dt*rate;
}

export "dynamic-river-flow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !brook::begin("meshes/rapids.bin") { return; }
    let t = time%12.0;
    brook::camera(number_control("angle", 32), 0.86, 12.1, 0.02);
    let rate = number_control("current", 1.3);
    let radius = number_control("radius", 1.05);
    let track = toggle("drift");
    var x = if track { 1.42*sin(t*PI/6) } else { 0.0 };
    var z = if track { -0.47*cos(t*PI/3) } else { 0.0 };
    if hover {
        let a, b = brook::pick(px, py, 0);
        z = clamp(b, -2.36, 2.36);
        let mid = 0.48*sin(z*0.83);
        x = mid+clamp(a-mid, radius-3.03, 3.03-radius);
    }
    let goal = floor(t*60+0.0001) as i64;
    if tick < 0 || goal < tick { restart(); }
    while tick < goal {
        tick += 1;
        let phase = tick*PI/360;
        if track && !hover {
            transport(1.42*sin(phase), -0.47*cos(2*phase), radius, rate, 1.0/60);
        } else {
            transport(x, z, radius, rate, 1.0/60);
        }
    }
    // The banks are static. Only the velocity texture changes as we move.
    if x != last_x || z != last_z || radius != last_r || rate != last_rate {
        for j in brook::H {
            for i in brook::W {
                let a = (i-47.5)/4;
                let b = (j-35.5)/4;
                let k = j*brook::W+i;
                if last_r == 0 {
                    let bed = brook::bed_at(a, b);
                    brook::set_bed(k, bed, -bed);
                }
                let u, v = velocity(a-x, b-z, radius, rate);
                brook::set_velocity(k, u, v);
            }
        }
        last_rate = rate;
        transport(x, z, radius, rate, 0);
        last_x = x;
        last_z = z;
        last_r = radius;
    }
    for i in 24 {
        let p = leaves[i];
        brook::leaf(i, p.x, p.z, p.spin);
    }
    // The thin paths in the water shader are contours of the stream
    // function x * (1 - radius² / distance²). Arrows show local velocity.
    let rock = float4 { x as f32, z as f32, radius as f32, 0 };
    let display = float4 { if toggle("paths") { 1 } else { 0 }, if toggle("vectors") { 1 } else { 0 }, 0, 0 };
    brook::render(1, t, distance, rock, display);
}
