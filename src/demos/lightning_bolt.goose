namespace lightning_bolt_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A lightning bolt from one straight line. Split the line in the middle and push the middle
// point sideways by a random amount. Now there are two shorter lines: split each of those and
// push again, by a smaller amount because the lines are shorter. A few rounds make a jagged bolt.
// A fork is the same trick started from a point on the bolt, aimed away from it.
// The bolt's points are worked out here, then the graphics card draws a glow around the
// segments between them, one pixel at a time.

let BOLT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 head;       // time, points in the bolt, points in each fork, forks on
        vec4 strike;     // where the strike lands, and how far down the bolt has grown
        vec4 main_pts[33];   // the bolt's points, two to a vec4
        vec4 fork_pts[51];   // three forks of up to 33 points, 34 slots each
    };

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

    // Distance from point p to the segment a to b.
    float segment(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
        return length(pa - ba * h);
    }

    void main() {
        float time = head.x;
        int n_main = int(head.y);
        int n_fork = int(head.z);
        vec2 p = vec2(uv.x * 1.6, uv.y);
        vec2 ground = strike.xy;

        // Brightness over time: a bright flash, then a weaker one, then a last dim one.
        float age = strike.z;
        float flash = max(1.0 - smoothstep(0.0, 0.1, abs(age - 0.11)),
                      max(0.75 * (1.0 - smoothstep(0.0, 0.08, abs(age - 0.24))),
                          0.5 * (1.0 - smoothstep(0.0, 0.16, abs(age - 0.42)))));
        // After the flashes a dim line stays for a moment.
        flash = max(flash, 0.5 * smoothstep(0.1, 0.2, age) * exp(-(age - 0.2) * 1.2));
        float fade = exp(-age * 1.8);

        // Storm clouds that the flash lights up from inside.
        float cloud = 0.55 * noise(p * vec2(2.5, 5.0) + vec2(time * 0.04, 0.0)) + 0.45 * noise(p * vec2(6.0, 11.0) + 3.0);
        float height = 1.0 - clamp(p.y / 0.6, 0.0, 1.0);
        vec3 col = mix(vec3(0.025, 0.03, 0.055), vec3(0.1, 0.11, 0.17), cloud * (0.3 + height));
        col += vec3(0.3, 0.36, 0.6) * flash * fade * (0.15 + 0.7 * cloud) * (0.2 + 0.8 * height);
        // Dark hills and a few trees.
        float hill = 0.78 + 0.03 * sin(p.x * 5.0 + 1.0) + 0.02 * sin(p.x * 13.0);
        float tree_x = abs(fract(p.x * 14.0) - 0.5) * 2.0;
        float tree = hill - 0.06 * hash(vec2(floor(p.x * 14.0), 8.0)) * (1.0 - tree_x);
        if (p.y > tree) {
            col = vec3(0.012, 0.016, 0.025) + vec3(0.04, 0.05, 0.09) * flash * fade * (1.0 - clamp((p.y - hill) * 6.0, 0.0, 1.0));
        }

        // Distance to the nearest piece of the bolt. A bolt grows down from the cloud, so
        // anything below its tip is not lit yet.
        float reach = strike.w;
        float dist = 1e3;
        float dist_fork = 1e3;
        for (int i = 0; i < 64; i++) {
            if (i >= n_main - 1) break;
            vec4 a4 = main_pts[i / 2];
            vec4 b4 = main_pts[(i + 1) / 2];
            vec2 a = (i % 2 == 0) ? a4.xy : a4.zw;
            vec2 b = ((i + 1) % 2 == 0) ? b4.xy : b4.zw;
            if (a.y < reach) dist = min(dist, segment(p, a, b));
        }
        if (head.w > 0.5) {
            for (int f = 0; f < 3; f++) {
                for (int i = 0; i < 32; i++) {
                    if (i >= n_fork - 1) break;
                    int ia = f * 34 + i;
                    int ib = ia + 1;
                    vec4 a4 = fork_pts[ia / 2];
                    vec4 b4 = fork_pts[ib / 2];
                    vec2 a = (ia % 2 == 0) ? a4.xy : a4.zw;
                    vec2 b = (ib % 2 == 0) ? b4.xy : b4.zw;
                    if (a.y < reach) dist_fork = min(dist_fork, segment(p, a, b));
                }
            }
        }
        // Forks are thinner and dimmer than the main bolt.
        dist_fork *= 1.8;

        // Glow falls off with distance from the line. A narrow white core sits inside a wide blue glow.
        float intensity = flash * (0.25 + 0.75 * fade);
        float d = min(dist, dist_fork);
        float core = 1.0 - smoothstep(0.0012, 0.0035, d);
        float halo = 0.011 / (d + 0.011);
        vec3 light = vec3(0.45, 0.6, 1.0) * halo * halo * 0.9 + vec3(1.0) * core * 1.5;
        col += light * intensity;
        // The flash lights the ground around where the bolt lands.
        vec2 g = p - ground;
        col += vec3(0.25, 0.3, 0.5) * intensity * 0.5 / (1.0 + 40.0 * dot(g, g));

        col = col / (1.0 + col * 0.3);
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { head: float4, strike: float4, main_pts: float4[33], fork_pts: float4[51] }

var effect = gfx::Pipeline { 0 };
var built = false;

// A repeatable random number between 0 and 1 for a seed: the same seed always gives the same number.
fn rnd(seed: f64) -> f64 {
    let v = sin(seed * 12.9898) * 43758.5453;
    return v - floor(v);
}

var xs: f64[65] = [0.0; 65];
var ys: f64[65] = [0.0; 65];

// Make a bolt from (ax, ay) to (bx, by) in xs and ys and return how many points it has.
// Each round puts a new point in the middle of every segment and pushes it sideways by up to
// `bend` of that segment's length. Segments get shorter every round, so the pushes shrink too.
fn make_bolt(ax: f64, ay: f64, bx: f64, by: f64, seed: f64, levels: i64, bend: f64) -> i64 {
    xs[0] = ax;
    ys[0] = ay;
    xs[1] = bx;
    ys[1] = by;
    var count = 2;
    for round in levels {
        // Work from the back so the points can spread out in place: old point i moves to 2i.
        xs[2 * (count - 1)] = xs[count - 1];
        ys[2 * (count - 1)] = ys[count - 1];
        for n in 0..count - 1 {
            let i = count - 2 - n;
            let x0 = xs[i];
            let y0 = ys[i];
            let x1 = xs[2 * i + 2];
            let y1 = ys[2 * i + 2];
            let dx = x1 - x0;
            let dy = y1 - y0;
            let push = (rnd(seed + round * 31.0 + i * 1.7) - 0.5) * 2.0 * bend;
            // Sideways is at a right angle to the segment.
            xs[2 * i] = x0;
            ys[2 * i] = y0;
            xs[2 * i + 1] = (x0 + x1) * 0.5 - dy * push;
            ys[2 * i + 1] = (y0 + y1) * 0.5 + dx * push;
        }
        count = 2 * count - 1;
    }
    return count;
}

var main_x: f64[65] = [0.0; 65];
var main_y: f64[65] = [0.0; 65];

export "lightning-bolt" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BOLT);
        built = true;
    }
    let levels = floor(number_control("levels", 5) + 0.5);
    let forks = toggle("forks");

    // A new strike every 2.4 seconds, somewhere else each time.
    let period = 2.4;
    let index = floor(time / period);
    let age = time - index * period;
    let land_x = 0.35 + 0.9 * rnd(index * 7.1 + 1.0);
    let top_x = land_x + (rnd(index * 3.3 + 2.0) - 0.5) * 0.3;
    let land_y = 0.76;

    var pack = Numbers {
        float4 { time as f32, 0.0, 0.0, if forks { 1.0 } else { 0.0 } },
        float4 { land_x as f32, land_y as f32, age as f32, (-0.05 + age * 14.0 * land_y) as f32 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 33],
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 51],
    };

    let count = make_bolt(top_x, 0.0, land_x, land_y, index * 13.0 + 5.0, levels as i64, 0.22);
    for i in count {
        main_x[i] = xs[i];
        main_y[i] = ys[i];
    }
    pack.head.y = count as f32;
    for i in count {
        let slot = i / 2;
        if i % 2 == 0 {
            pack.main_pts[slot].x = main_x[i] as f32;
            pack.main_pts[slot].y = main_y[i] as f32;
        } else {
            pack.main_pts[slot].z = main_x[i] as f32;
            pack.main_pts[slot].w = main_y[i] as f32;
        }
    }

    // Three forks. Each leaves the bolt at one of its points and heads off to one side and down.
    // One fewer round of splitting than the bolt: they are smaller.
    let fork_levels = max(levels - 1, 0.0);
    var fork_count = 2;
    for f in 3 {
        let from = floor(count * (0.2 + 0.22 * f + 0.1 * rnd(index * 5.0 + f))) as i64;
        let sx = main_x[from];
        let sy = main_y[from];
        let side = if rnd(index * 9.0 + f * 4.0) > 0.5 { 1.0 } else { -1.0 };
        let ex = sx + side * (0.12 + 0.14 * rnd(index * 2.0 + f * 8.0));
        let ey = sy + 0.16 + 0.12 * rnd(index * 6.0 + f * 3.0);
        fork_count = make_bolt(sx, sy, ex, ey, index * 17.0 + f * 100.0, fork_levels as i64, 0.22);
        for i in fork_count {
            // Each fork takes 34 slots, so two points to a vec4 line up: a fork starts on an even one.
            let at = f * 34 + i;
            let slot = at / 2;
            if at % 2 == 0 {
                pack.fork_pts[slot].x = xs[i] as f32;
                pack.fork_pts[slot].y = ys[i] as f32;
            } else {
                pack.fork_pts[slot].z = xs[i] as f32;
                pack.fork_pts[slot].w = ys[i] as f32;
            }
        }
    }
    pack.head.z = fork_count as f32;
    fill_screen(effect, pack);
}
