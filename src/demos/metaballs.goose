namespace metaballs_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Blobby gel from plain circles. Every drop is a point with a bump of influence around it that
// fades to nothing at a set distance. For each pixel, add up the bumps of every drop. Where
// that total is above a threshold the pixel is gel. Two drops close together add their bumps,
// so the total between them stays high and they join. Pull them apart and the join thins and snaps.
// The drops are simulated here, on the CPU. The graphics card adds up the bumps for every pixel.

let GEL = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 head;         // time, threshold, show circles, number of drops
        vec4 drops[96];    // x, y, strength for each drop, in stage units
    };

    // How far a drop's bump reaches, in stage units. A lone drop shows up as a disc about
    // half this wide.
    const float REACH = 5.2;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // Distance to a thick line, for the ramp.
    float slab(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h);
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        float thr = head.y;
        int n = int(head.w);

        // A tiled lab wall, a ramp for the gel to run down and a floor.
        vec2 tile = fract(p / 10.0);
        float seam = max(smoothstep(0.93, 1.0, tile.x), smoothstep(0.93, 1.0, tile.y));
        vec3 col = mix(vec3(0.15, 0.17, 0.21), vec3(0.1, 0.115, 0.145), seam) * (1.1 - 0.35 * uv.y);
        float ramp = 1.0 - smoothstep(2.6, 3.4, slab(p, vec2(24.0, 33.0), vec2(112.0, 64.0)));
        col = mix(col, vec3(0.5, 0.53, 0.58) * (0.85 + 0.15 * noise(p * 0.5)), ramp);
        float floor_mask = 1.0 - smoothstep(0.0, 0.8, 91.0 - p.y);
        col = mix(col, vec3(0.38, 0.4, 0.44), floor_mask);
        // The nozzle the gel comes from.
        float nozzle = 1.0 - smoothstep(0.0, 0.8, max(abs(p.x - 29.0) - 5.0, abs(p.y - 5.0) - 4.0));
        col = mix(col, vec3(0.55, 0.58, 0.62), nozzle);

        // Add up every drop's bump. Each bump is (1 - d^2 / reach^2)^3: 1 at the middle, and
        // exactly 0 at the reach, with a smooth slope all the way. The slope is kept too, for shading.
        float total = 0.0;
        vec2 slope = vec2(0.0);
        float circles = 0.0;
        for (int i = 0; i < 96; i++) {
            if (i >= n) break;
            vec4 d = drops[i];
            vec2 off = p - d.xy;
            float q = dot(off, off) / (REACH * REACH);
            if (q < 1.0) {
                float k = (1.0 - q) * (1.0 - q) * (1.0 - q);
                total += k * d.z;
                slope += -6.0 * (1.0 - q) * (1.0 - q) * off / (REACH * REACH) * d.z;
            }
            // The plain circle each drop would be on its own.
            circles = max(circles, 1.0 - smoothstep(0.0, 0.06, length(off) - 2.35 * sqrt(d.z)));
        }

        if (head.z > 0.5) {
            // Just the circles: where the drops are, without the blending.
            vec3 disc = vec3(0.62, 0.3, 0.95);
            col = mix(col, disc * 0.9, circles * 0.9);
        } else {
            // Gel where the total passes the threshold. The edge is softened by the width of
            // one pixel so it stays smooth.
            float w = max(fwidth(total), 1e-4);
            float inside = smoothstep(thr - w, thr + w, total);
            // Shade it as a surface: the total is its height, so the slope tilts the normal.
            vec3 normal = normalize(vec3(-slope * 0.9, 1.0));
            vec3 sun = normalize(vec3(-0.5, -0.7, 0.8));
            float lit = clamp(dot(normal, sun), 0.0, 1.0);
            float thick = clamp((total - thr) / 1.4, 0.0, 1.0);
            vec3 gel = mix(vec3(0.62, 0.18, 0.85), vec3(0.35, 0.07, 0.6), thick);
            gel = gel * (0.55 + 0.75 * lit);
            float glint = pow(max(dot(reflect(-sun, normal), vec3(0.0, 0.0, 1.0)), 0.0), 36.0);
            gel += vec3(1.0, 0.9, 1.0) * glint * 0.8;
            // A lighter rim, like light passing through a thin edge.
            gel += vec3(0.55, 0.3, 0.9) * pow(1.0 - normal.z, 2.0) * 0.5;
            // A soft shadow from the gel onto what is behind it.
            float shade = smoothstep(thr * 0.35, thr, total) * (1.0 - inside) * 0.35;
            col *= 1.0 - shade;
            col = mix(col, gel, inside);
        }
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { head: float4, drops: float4[96] }

var effect = gfx::Pipeline { 0 };
var built = false;

// ---- the drops ----
const MAX: i64 = 96;
const STEP: f64 = 1.0 / 60.0;
const GRAVITY: f64 = 190.0;
const RADIUS: f64 = 2.3;       // how big a drop is for collisions
const LIFE: f64 = 3.6;         // seconds before a drop shrinks away
const PERIOD: f64 = 1.0 / 28.0;

var dx: f64[96] = [0.0; 96];
var dy: f64[96] = [0.0; 96];
var vx: f64[96] = [0.0; 96];
var vy: f64[96] = [0.0; 96];
var born: f64[96] = [-100.0; 96];
var made: i64 = 0;     // how many drops have ever been emitted
var tick: i64 = 0;     // how many steps have run

fn rnd(seed: f64) -> f64 {
    let v = sin(seed * 12.9898) * 43758.5453;
    return v - floor(v);
}

fn reset() {
    for i in MAX {
        born[i] = -100.0;
        dx[i] = 0.0;
        dy[i] = 0.0;
        vx[i] = 0.0;
        vy[i] = 0.0;
    }
    made = 0;
    tick = 0;
}

// Keep a drop out of a slanted slab, bouncing a little and rubbing off sideways speed.
fn collide_ramp(i: i64) {
    let ax = 24.0;
    let ay = 33.0;
    let bx = 112.0;
    let by = 64.0;
    let ex = bx - ax;
    let ey = by - ay;
    let len2 = ex * ex + ey * ey;
    var h = ((dx[i] - ax) * ex + (dy[i] - ay) * ey) / len2;
    h = clamp(h, 0.0, 1.0);
    let cx = ax + ex * h;
    let cy = ay + ey * h;
    let ox = dx[i] - cx;
    let oy = dy[i] - cy;
    let dist = sqrt(ox * ox + oy * oy) + 0.0001;
    let reach = RADIUS + 3.0;
    if dist < reach {
        let nx = ox / dist;
        let ny = oy / dist;
        dx[i] = cx + nx * reach;
        dy[i] = cy + ny * reach;
        let into = vx[i] * nx + vy[i] * ny;
        if into < 0 {
            vx[i] = vx[i] - 1.15 * into * nx;
            vy[i] = vy[i] - 1.15 * into * ny;
        }
        vx[i] = vx[i] * 0.995;
        vy[i] = vy[i] * 0.995;
    }
}

// A new drop leaves the nozzle on a steady beat. The stream sways a little over time.
fn emit(now: f64) {
    if now >= made * PERIOD {
        let slot = made % MAX;
        // The gel comes in globs: it runs for a while, then pauses.
        let gap = now % 2.4 > 1.7;
        let sway = sin(now * 0.6);
        if !gap {
            dx[slot] = 31.0;
            dy[slot] = 10.0;
            vx[slot] = 20.0 + 9.0 * sway + 3.0 * (rnd(made * 1.3) - 0.5);
            vy[slot] = 6.0 + 4.0 * (rnd(made * 2.1) - 0.5);
            born[slot] = now;
        }
        made = made + 1;
    }
}

fn world_step() {
    let now = tick * STEP;
    emit(now);
    for i in MAX {
        if born[i] > -50.0 && now - born[i] < LIFE {
            vy[i] = vy[i] + GRAVITY * STEP;
            dx[i] = dx[i] + vx[i] * STEP;
            dy[i] = dy[i] + vy[i] * STEP;
            collide_ramp(i);
            if dy[i] > 91.0 - RADIUS {
                dy[i] = 91.0 - RADIUS;
                vy[i] = vy[i] * -0.2;
                vx[i] = vx[i] * 0.93;
            }
            if dx[i] > 154.0 - RADIUS {
                dx[i] = 154.0 - RADIUS;
                vx[i] = vx[i] * -0.2;
            }
            if dx[i] < 6.0 + RADIUS {
                dx[i] = 6.0 + RADIUS;
                vx[i] = vx[i] * -0.2;
            }
        }
    }
    // Drops that touch push each other apart and pass a little speed between them, so a pile
    // spreads out and settles instead of sitting on one point.
    for i in MAX {
        if born[i] > -50.0 && now - born[i] < LIFE {
            for j in i + 1..MAX {
                if born[j] > -50.0 && now - born[j] < LIFE {
                    let ox = dx[j] - dx[i];
                    let oy = dy[j] - dy[i];
                    let d2 = ox * ox + oy * oy;
                    let min_d = RADIUS * 1.7;
                    if d2 < min_d * min_d && d2 > 0.0001 {
                        let d = sqrt(d2);
                        let push = (min_d - d) * 0.5;
                        let nx = ox / d;
                        let ny = oy / d;
                        dx[i] = dx[i] - nx * push;
                        dy[i] = dy[i] - ny * push;
                        dx[j] = dx[j] + nx * push;
                        dy[j] = dy[j] + ny * push;
                        let mx = (vx[i] + vx[j]) * 0.5;
                        let my = (vy[i] + vy[j]) * 0.5;
                        vx[i] = vx[i] * 0.9 + mx * 0.1;
                        vy[i] = vy[i] * 0.9 + my * 0.1;
                        vx[j] = vx[j] * 0.9 + mx * 0.1;
                        vy[j] = vy[j] * 0.9 + my * 0.1;
                    }
                }
            }
        }
    }
    tick = tick + 1;
}

export "metaballs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GEL);
        built = true;
        reset();
    }
    // Follow the timeline: start over if it jumped back, and catch up if it ran ahead.
    let target = time;
    if target < tick * STEP - 0.05 { reset(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 1500 } else { 120 };
    for n in min(behind, cap) { world_step(); }

    var pack = Numbers {
        float4 { time as f32, number_control("threshold", 0.5) as f32, if toggle("circles") { 1.0 } else { 0.0 }, 0.0 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 96],
    };
    // Each drop grows in as it leaves the nozzle and shrinks away at the end of its life.
    let now = tick * STEP;
    var count = 0;
    for i in MAX {
        let age = now - born[i];
        if born[i] > -50.0 && age < LIFE {
            let strength = min(age / 0.2, 1.0) * clamp((LIFE - age) / 0.6, 0.0, 1.0);
            pack.drops[count] = float4 { dx[i] as f32, dy[i] as f32, strength as f32, 0.0 };
            count = count + 1;
        }
    }
    pack.head.w = count as f32;
    fill_screen(effect, pack);
}
