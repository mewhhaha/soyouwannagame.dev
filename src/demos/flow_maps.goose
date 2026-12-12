namespace flow_maps_lesson;
import brook;
import stage;
import std;
import math;
import vec;

// The flow map is a small texture built once, independent of the camera.
// Each stone steers the current and places its own mesh in the same spot.
struct Stone { x: f64, z: f64, radius: f64 }
let rocks = [Stone { -5.13, 0.72, 0.61 }, Stone { -1.30, 0.92, 0.92 }, Stone { 3.64, -1.54, 0.78 }];
let CYCLE = 1.7;
var built = false;

fn channel(x: f64) -> f64 { return -1.53*sin(x*0.58); }
fn half_width(x: f64) -> f64 { return 2.21+0.27*cos(0.91*x+0.16); }

fn velocity(x: f64, z: f64, across: f64) -> f64, f64 {
    // Follow the bend and slow down near the banks.
    let slope = -1.53*0.58*cos(0.58*x)-across*0.27*0.91*sin(0.91*x+0.16);
    let speed = 0.28+1.24*max(0, 1-across*across);
    let u = speed/sqrt(1+slope*slope);
    let v = slope*u;
    var dx = u;
    var dz = v;
    for i in 3 {
        let stone = rocks[i];
        let rx = x-stone.x;
        let rz = z-stone.z;
        let r2 = rx*rx+rz*rz;
        if r2 <= stone.radius*stone.radius { return 0.0, 0.0; }
        // Subtract the current pointing into the rock and boost the
        // tangent. The correction weakens with distance from the centre.
        let k = stone.radius*stone.radius/r2;
        let radial = (rx*u+rz*v)/r2;
        dx += k*(u-2*rx*radial);
        dz += k*(v-2*rz*radial);
    }
    return dx, dz;
}

fn build_map() {
    for i in 3 {
        let rock = rocks[i];
        brook::stone(i, rock.x, rock.z, rock.radius);
    }
    for j in brook::H {
        for i in brook::W {
            let x = (i-47.5)/4;
            let z = (j-35.5)/4;
            let across = (z-channel(x))/half_width(x);
            let edge = (abs(across)-1)*half_width(x);
            let gravel = 0.058*sin(x*2+z*4.31)+0.048*cos(x*5.2-z*1.1)+0.046*sin(6.7*z+x);
            let bed = clamp(edge*0.94, -1.28+0.14*sin(z+x), 0.44+0.074*edge)+gravel;
            let u, v = velocity(x, z, across);
            // Red stores the X velocity, green stores Z. Neutral is 128.
            brook::cell(j*brook::W+i, bed, -bed, u, v);
        }
    }
}

export "flow-maps" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !brook::begin("meshes/meadow.bin") { return; }
    if !built {
        build_map();
        built = true;
    }
    brook::camera(number_control("angle", -9), 0.90, 14.8, 0.12);

    // Every 1.7 seconds a copy snaps back upstream. Fade it out exactly
    // then and show the other copy, which is halfway through its journey.
    let a = (time/CYCLE)%1.0;
    let b = (a+0.5)%1.0;
    let weight = if toggle("blend") { 1-abs(2*a-1) } else { 1.0 };
    let drift = number_control("speed", 0.85);
    let layers = float4 { (a*drift) as f32, (b*drift) as f32, weight as f32, 0 };
    let display = float4 { 0, if toggle("arrows") { 1 } else { 0 }, 0, 0 };
    brook::render(3, time, 0, layers, display);
}
