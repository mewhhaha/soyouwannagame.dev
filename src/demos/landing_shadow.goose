namespace landing_shadow_lesson;
import stage;
import diorama;
import std;
import math;
import vec;

let HALF = 10.0;      // platforms are 20 × 20
let HOP = 1.5;        // seconds per hop: stand, then fly
let FLIGHT = 0.95;
let ARC = 14.0;       // how far each jump bows above a straight line

struct Platform { x: f64, z: f64, top: f64 }
let PLATFORMS = [Platform { x: -48, z: 8, top: 6 }, Platform { x: 0, z: 62, top: 24 },
                 Platform { x: 6, z: 14, top: 4 }, Platform { x: 48, z: 40, top: 14 }];
let ROUTE = [0, 1, 3, 2];
// Where the hero is `t` seconds into the loop, and how fast it is rising.
fn hero_at(t: f64) -> f64[3], f64 {
    let leg = floor(t / HOP) as i64 % 4;
    let a = PLATFORMS[ROUTE[leg]];
    let b = PLATFORMS[ROUTE[(leg + 1) % 4]];
    let u = clamp((t % HOP - (HOP - FLIGHT)) / FLIGHT, 0.0, 1.0);
    let y = mix_value(a.top, b.top, u) + ARC * 4 * u * (1 - u);
    let rising = if u > 0 && u < 1 { (b.top - a.top + ARC * 4 * (1 - 2 * u)) / FLIGHT } else { 0.0 };
    return [mix_value(a.x, b.x, u), y, mix_value(a.z, b.z, u)], rising;
}

// The landing shadow's one question: looking straight down from the hero, what is the
// highest surface? Returns that platform, or -1 for the ground.
fn surface_below(p: f64[3]) -> i64 {
    var best = -1;
    for s, i in PLATFORMS {
        let under = abs(p[0] - s.x) <= HALF && abs(p[2] - s.z) <= HALF && s.top <= p[1] + 0.01;
        if under && (best < 0 || s.top > PLATFORMS[best].top) { best = i; }
    }
    return best;
}

export "landing-shadow" fn draw(time: f64,dt: f64,px: f64,py: f64,hover: bool) {
    if !diorama::begin(diorama::GARDEN,"meshes/garden.png") { return; }
    let t = time % (4*HOP);
    let p,rising = hero_at(t);
    let leg = floor(t/HOP) as i64;
    let a = PLATFORMS[ROUTE[leg]];
    let b = PLATFORMS[ROUTE[(leg+1)%4]];
    let heading = atan2(a.z-b.z,b.x-a.x);
    let stride = clamp((t%HOP-HOP+FLIGHT)/FLIGHT,0.0,1.0);
    let squash = -0.22*max(0.0,1.0-(t%HOP)/0.14)+0.06*rising/60;
    diorama::actor_at(p[0],32-p[2],heading,0,1.07,squash,sin(stride*PI),p[1]);

    // Shade only the surface directly below the feet. Its edges clip the
    // disc automatically because other fragments have a different height.
    if toggle("shadow") {
        let below = surface_below(p);
        let top = if below<0 { 0.0 } else { PLATFORMS[below].top };
        let r = 6.5*clamp(1.0-(p[1]-top)/80,0.45,1.0);
        diorama::disc = float4 { p[0] as f32,(32-p[2]) as f32,top as f32,r as f32 };
    }
    let angle = number_control("orbit",0.0)*PI/180+0.18*sin(time*0.7);
    diorama::render(diorama::GARDEN,time,0,12,0,angle,0.45,154,0.62);
    diorama::finish();
}
