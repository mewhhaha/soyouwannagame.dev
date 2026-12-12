namespace river_life_lesson;
import brook;
import stage;
import math;
import std;
import vec;

// The school follows a moving feeding spot. Each fish also keeps a little
// personal space. A splash temporarily takes priority over both instincts.
struct Fish { x: f64, z: f64, u: f64, v: f64, phase: f64, heading: f64 }
var koi = [Fish { 0, 0, 0, 0, 0, 0 }; 8];
var tick = -1;
var pool = false;
var splash_x = 0.0;
var splash_z = 0.0;
var age = 10.0;
var pointed = false;

fn start() {
    for i in 8 {
        let a = i*2.40;
        koi[i] = Fish { 1.5*cos(a), 1.75*sin(a), 0.7*cos(a), -0.8, 2*a, atan2(-0.8, 0.7*cos(a)) };
    }
    age = 10;
    pointed = false;
    tick = 0;
}

fn step(group: f64, avoid: bool) {
    let t = tick/60.0;
    var next = koi;
    // Read the old positions throughout. Swapping the arrays at the end
    // keeps the last fish from seeing an extra step of motion.
    for i in 8 {
        var f = koi[i];
        let a = t*0.72+i*2.4*(1-group);
        var ax = 0.98*sin(a)-f.x;
        var az = 1.77*cos(a)-f.z;
        for j in 8 {
            if i == j { continue; }
            let other = koi[j];
            let dx = f.x-other.x;
            let dz = f.z-other.z;
            let r2 = dx*dx+dz*dz;
            let spread = max(0, 1.65-r2)/(0.02+r2);
            ax += 1.38*spread*dx+group*0.22*(other.u-f.u);
            az += 1.38*spread*dz+group*0.22*(other.v-f.v);
        }
        let dx = f.x-splash_x;
        let dz = f.z-splash_z;
        let alarm = if avoid { 16*max(0, 1-age*1.35)/(0.29+dx*dx+dz*dz) } else { 0.0 };
        ax += dx*alarm-5.0*max(0, brook::bank(f.x, f.z)+1.4)*clamp(f.x, -1, 1);
        az += dz*alarm-3.0*max(0, abs(f.z)-2.9)*clamp(f.z, -1, 1);
        f.u += 0.041*ax;
        f.v += 0.041*az;
        let speed = hypot(f.u, f.v);
        let limit = min(0.976, (1.27+0.16*sin(i*3.1)+min(2.7, alarm))/max(0.001, speed));
        f.u *= limit;
        f.v *= limit;
        f.x += f.u/60;
        f.z += f.v/60;
        // Limit the turn rate so a startled fish never flips in a frame.
        let turn = atan2(f.v, f.u)-f.heading;
        f.heading += clamp(atan2(sin(turn), cos(turn)), -0.146, 0.146);
        f.phase += (4+3.9*speed)/60;
        next[i] = f;
    }
    koi = next;
    age += 1.0/60;
    tick += 1;
}

export "river-life" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !brook::begin("meshes/lotus.bin") { return; }
    if !pool {
        for j in 72 {
            for i in 96 {
                let x = (i-47.5)/4;
                let z = (j-35.5)/4;
                let bed = brook::bed_at(x, z);
                brook::cell(j*96+i, bed, -bed, 0, 0.24);
            }
        }
        pool = true;
    }
    let t = time%16.0;
    brook::camera(number_control("angle", -23)+4*sin(t*PI/8), 0.94, 10.4, 0);
    let goal = floor(t*60+0.001) as i64;
    let group = number_control("school", 0.8);
    let avoid = toggle("flee");
    if tick < 0 || goal < tick { start(); }
    let x, z = brook::pick(px, py, 0);
    if hover && (!pointed || hypot(x-splash_x, z-splash_z) > 0.62) {
        splash_x = x;
        splash_z = z;
        age = 0;
    }
    pointed = hover;
    while tick < goal {
        if !hover && (tick == 204 || tick == 636) {
            splash_x = if tick == 204 { 0.6 } else { -0.38 };
            splash_z = if tick == 204 { -0.68 } else { 1.02 };
            age = 0;
        }
        step(group, avoid);
    }
    let swim = toggle("tails");
    for i in 8 {
        let f = koi[i];
        let flick = if swim { 0.69+0.26*hypot(f.u, f.v) } else { 0.0 };
        brook::actor(i, f.x, f.z, f.heading, 1.04+0.19*cos(i*2.5), f.phase, flick, -0.31+0.048*cos(4*i+t*2));
    }
    brook::render(0, t, t*0.24, float4 { splash_x as f32, splash_z as f32, (age*1.9) as f32, max(0, 1-age*0.47) as f32 }, float4 { 0, 0, 0, 0 });
}
