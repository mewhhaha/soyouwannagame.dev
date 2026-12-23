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
// segments between them and lets that same light fall on the clouds, the castle and the sea.

let BOLT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 head;           // time, points in the bolt, points in each fork, forks on
        vec4 strike;         // where the strike lands, its age, how far down it has grown
        vec4 cloud_end;      // where the bolt leaves the cloud, brightness now, slow afterglow
        vec4 main_pts[33];   // the bolt's points, two to a vec4
        vec4 fork_pts[36];   // four forks of up to 17 points, 18 slots each
    };

    const float SEA = 0.775;    // the waterline, measured down from the top of the picture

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
    float billow(vec2 p) {
        float sum = 0.0, size = 0.5;
        for (int i = 0; i < 5; i++) {
            sum += size * noise(p);
            p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.1;
            size *= 0.5;
        }
        return sum;
    }

    // ---- the bolt ----
    // How far p is from the segment a to b, and how far along it the nearest spot is.
    vec2 segment(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
        return vec2(length(pa - ba * h), h);
    }
    vec2 main_at(int i) { vec4 v = main_pts[i / 2]; return i % 2 == 0 ? v.xy : v.zw; }
    vec2 fork_at(int i) { vec4 v = fork_pts[i / 2]; return i % 2 == 0 ? v.xy : v.zw; }

    // The bolt's light at p: a hard white core inside a blue glow that falls off with distance.
    vec3 bolt(vec2 p) {
        float power = cloud_end.z;
        if (power < 0.004) return vec3(0.0);
        // A bolt grows down from the cloud, so anything below its tip is not lit yet.
        float reach = strike.w;
        int n_main = int(head.y), n_fork = int(head.z);
        float d = 10.0, thin = 10.0;
        for (int i = 0; i < 64; i++) {
            if (i >= n_main - 1) break;
            vec2 a = main_at(i);
            if (a.y < reach) d = min(d, segment(p, a, main_at(i + 1)).x);
        }
        if (head.w > 0.5) {
            for (int f = 0; f < 4; f++) {
                for (int i = 0; i < 16; i++) {
                    if (i >= n_fork - 1) break;
                    vec2 a = fork_at(f * 18 + i);
                    if (a.y > reach) break;
                    vec2 s = segment(p, a, fork_at(f * 18 + i + 1));
                    // A fork starts thinner than the bolt and tapers to nothing at its tip.
                    float along = (float(i) + s.y) / float(n_fork - 1);
                    thin = min(thin, s.x + 0.0012 + 0.006 * along * along);
                }
            }
        }
        float core = smoothstep(0.0045, 0.0015, d) + 0.75 * smoothstep(0.0040, 0.0012, thin);
        float glow = 0.010 / (d + 0.010) + 0.0035 / (thin + 0.0035);
        float haze = 0.05 / (d + 0.05);
        return (vec3(0.42, 0.56, 1.0) * glow * glow * 1.25 + vec3(0.30, 0.24, 0.75) * haze * haze * 0.55
                + vec3(1.0, 0.98, 1.0) * core * 2.6) * power;
    }

    // ---- the castle ----
    float box(vec2 p, vec2 at, vec2 size) {
        vec2 d = abs(p - at) - size;
        return max(d.x, d.y);
    }
    // A pointed roof: tip at the top, w wide on each side at the bottom.
    float roof(vec2 p, vec2 tip, float h, float w) {
        return max(abs(p.x - tip.x) * h / w - (p.y - tip.y), p.y - tip.y - h) * 0.35;
    }
    // A tower with battlements or a roof standing on it.
    float tower(vec2 p, float x, float top, float w, float spire) {
        float d = box(p, vec2(x, 0.5 * (top + 0.80)), vec2(w, 0.5 * (0.80 - top)));
        d = min(d, box(p, vec2(x, top + 0.006), vec2(w + 0.006, 0.008)));
        if (spire > 0.0) return min(d, roof(p, vec2(x, top - spire), spire, w + 0.009));
        float notch = abs(fract((p.x - x) / 0.013 + 0.25) - 0.5) - 0.25;
        return min(d, max(box(p, vec2(x, top - 0.007), vec2(w + 0.006, 0.007)), notch * 0.013));
    }
    // Below zero inside the castle or the rock it stands on.
    float castle(vec2 p) {
        if (p.x < 0.55 || p.y < 0.28) return 0.2;
        float d = tower(p, 1.115, 0.475, 0.030, 0.105);
        d = min(d, tower(p, 1.040, 0.555, 0.022, 0.070));
        d = min(d, tower(p, 1.205, 0.525, 0.024, 0.080));
        d = min(d, tower(p, 0.965, 0.615, 0.021, 0.0));
        d = min(d, tower(p, 1.285, 0.590, 0.026, 0.0));
        d = min(d, tower(p, 1.080, 0.535, 0.010, 0.060));
        d = min(d, tower(p, 1.165, 0.560, 0.045, 0.0));
        d = min(d, tower(p, 1.010, 0.630, 0.075, 0.0));
        d = min(d, box(p, vec2(1.115, 0.37), vec2(0.0012, 0.018)));
        // The crag, and the arched bridge out to it from the right.
        float rough = 0.045 * (noise(p * vec2(34.0, 9.0)) - 0.5) + 0.018 * noise(p * 60.0);
        float crag = abs(p.x - 1.12) - 0.21 - (p.y - 0.665) * 0.75 + rough;
        d = min(d, max(crag, 0.655 + 0.25 * max(0.0, abs(p.x - 1.12) - 0.13) + rough * 0.5 - p.y));
        float arch = length(vec2((fract((p.x - 1.33) / 0.075) - 0.5) * 0.075, p.y - 0.728) * vec2(1.0, 0.62)) - 0.028;
        d = min(d, max(box(p, vec2(1.48, 0.74), vec2(0.18, 0.055)), -max(arch, -(p.y - 0.70) * 0.2)));
        return d;
    }
    float window(vec2 p, vec2 at) { return smoothstep(0.0025, 0.0, box(p, at, vec2(0.0024, 0.0065))); }

    // Everything above the waterline. The sea looks this up a second time, upside down.
    vec3 above(vec2 p) {
        float time = head.x;
        float power = cloud_end.z, after = cloud_end.w;
        // Storm clouds, flattened toward the horizon. Folding the noise with itself piles them up.
        float near = 0.32 / (0.95 - p.y);
        vec2 q = vec2((p.x - 0.8) * near * 5.2 + time * 0.045, near * 5.4);
        vec2 fold = vec2(noise(q * 1.3 + time * 0.03), noise(q * 1.3 + 9.0));
        float mass = billow(q + fold * 0.75);
        // The same clouds a step closer to the flash. Where they are thinner on that side, light gets in.
        vec2 toward = cloud_end.xy + vec2(0.0, 0.10) - p;
        float dist = length(toward);
        float facing = mass - billow(q + fold * 0.75 + toward / (dist + 0.3) * vec2(0.26, -0.26));
        float thick = smoothstep(0.28, 0.72, mass);
        vec3 col = mix(vec3(0.030, 0.042, 0.085), vec3(0.006, 0.009, 0.022), thick);
        // A cold break in the clouds near the horizon keeps the castle readable between strikes.
        float gap = exp(-pow((p.y - 0.70) / 0.13, 2.0)) * (0.55 + 0.45 * noise(vec2(q.x * 0.7, 2.0)));
        col += vec3(0.045, 0.105, 0.145) * gap * (1.15 - 0.6 * thick);
        vec3 lit = mix(vec3(0.34, 0.30, 0.78), vec3(0.62, 0.74, 1.0), smoothstep(0.7, 0.0, dist));
        float spread = 1.0 / (1.0 + dist * dist * 9.0);
        col += lit * after * spread * (0.10 + 0.95 * clamp(0.22 + facing * 5.5, 0.0, 1.6) * (0.35 + thick));
        // Far-off lightning flickers deep inside the clouds between strikes.
        float tick = floor(time * 1.7);
        float far_on = step(0.62, hash(vec2(tick, 4.0))) * exp(-fract(time * 1.7) * 5.0) * (0.6 + 0.4 * sin(time * 90.0));
        float far_d = length((p - vec2(1.6 * hash(vec2(tick, 8.0)), 0.30)) * vec2(1.0, 1.7));
        col += vec3(0.20, 0.16, 0.42) * far_on * exp(-far_d * 5.0) * clamp(0.4 + facing * 4.0, 0.0, 1.0);

        col += bolt(p);

        float d = castle(p);
        // Haze from the bolt washes over the outline of the castle.
        float skin = smoothstep(0.0012, -0.0012, d);
        if (skin > 0.0) {
            vec2 beam = strike.xy - vec2(0.0, 0.08) - p;
            vec3 stone = vec3(0.007, 0.010, 0.019) + vec3(0.016, 0.03, 0.04) * smoothstep(0.62, 0.78, p.y);
            float brick = 0.6 + 0.8 * noise(p * vec2(190.0, 120.0));
            // The edge that faces the bolt catches the light.
            float slope = castle(p + normalize(beam) * 0.006) - d;
            float rim = smoothstep(-0.012, -0.001, d) * clamp(slope * 190.0, 0.0, 1.0);
            float close = 1.0 / (1.0 + dot(beam, beam) * 16.0);
            stone += vec3(0.38, 0.46, 0.85) * after * close * (rim * 1.5 + 0.13 * brick);
            // A few windows with a fire behind them.
            float hearth = window(p, vec2(1.115, 0.512)) + window(p, vec2(1.106, 0.560)) + window(p, vec2(1.124, 0.560))
                + window(p, vec2(1.040, 0.590)) + window(p, vec2(1.205, 0.560)) + window(p, vec2(1.198, 0.603))
                + window(p, vec2(1.150, 0.600)) + window(p, vec2(1.180, 0.600)) + window(p, vec2(0.965, 0.645))
                + window(p, vec2(1.285, 0.628)) + window(p, vec2(1.075, 0.640)) + window(p, vec2(1.055, 0.640));
            stone += vec3(1.0, 0.46, 0.12) * hearth * (1.1 + 0.25 * sin(time * 9.0 + p.x * 80.0));
            col = mix(col, stone, skin);
            // Sparks where the strike lands.
            col += vec3(0.7, 0.8, 1.0) * power * 0.00035 / (dot(p - strike.xy, p - strike.xy) + 0.0003);
        }
        return col;
    }

    // Slanted streaks of rain at one distance. Each column falls at its own pace.
    float rain(vec2 p, float size, float speed) {
        p = vec2(p.x + p.y * 0.17, p.y) * size;
        float column = floor(p.x * 9.0);
        float y = p.y * 0.9 - head.x * speed * (0.8 + 0.4 * hash(vec2(column, 2.0))) + 9.0 * hash(vec2(column, size));
        float on = step(0.72, hash(vec2(column, floor(y))));
        float across = abs(fract(p.x * 9.0) - 0.5);
        return on * smoothstep(0.10, 0.0, across) * smoothstep(0.0, 0.5, fract(y)) * smoothstep(1.0, 0.9, fract(y));
    }

    void main() {
        float time = head.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        vec3 col;
        if (p.y < SEA) {
            col = above(p);
        } else {
            // The sea mirrors the sky. Waves are taller toward you, and each one bends the view.
            float depth = (p.y - SEA) / (1.0 - SEA);
            float z = 1.0 / (depth + 0.055);
            vec2 w = vec2((p.x - 0.8) * z * 2.6, z * 3.1 + time * 0.55);
            float swell = noise(w * vec2(0.55, 1.0) + time * 0.2);
            float chop = noise(w * vec2(1.7, 3.1) - time * vec2(0.3, 0.7)) + 0.5 * noise(w * vec2(3.9, 7.0) + time);
            float tilt = (swell - 0.5) * 0.9 + (chop - 0.75) * 0.8;
            vec2 m = vec2(p.x + tilt * 0.020 * (0.4 + depth), 2.0 * SEA - p.y - abs(tilt) * 0.10 * (0.25 + depth));
            m.y = clamp(m.y, 0.0, SEA - 0.002);
            float shine = mix(0.82, 0.38, sqrt(depth));
            col = above(m) * shine * (0.72 + 0.55 * smoothstep(-0.25, 0.35, tilt)) + vec3(0.002, 0.007, 0.012);
            // White water along the foot of the rock.
            float shore = p.y - SEA - 0.010 * noise(vec2(p.x * 60.0, time * 1.5));
            float foam = smoothstep(0.06, 0.0, abs(p.x - 1.12) - 0.27 - 0.05 * chop) * smoothstep(0.012, 0.0, abs(shore)) * smoothstep(0.35, 0.8, noise(vec2(p.x * 90.0 - time * 2.0, p.y * 160.0)));
            col += vec3(0.07, 0.11, 0.15) * foam * (0.4 + chop) * (0.6 + 3.0 * cloud_end.w);
            // Crests catch the flash.
            col += vec3(0.30, 0.38, 0.65) * cloud_end.w * smoothstep(0.32, 0.62, tilt) * 0.35 / (1.0 + 5.0 * abs(p.x - strike.x));
        }
        // Rain near and far, brightest while the flash lights it.
        float wet = rain(p, 1.7, 5.0) * 0.6 + rain(p + 3.0, 3.1, 6.0) * 0.45 + rain(p + 7.0, 5.0, 7.0) * 0.3;
        col += vec3(0.32, 0.42, 0.62) * wet * (0.055 + 0.34 * cloud_end.w);
        // The camera flinches: a strong flash lifts everything for a moment.
        col += vec3(0.012, 0.015, 0.035) * cloud_end.z;

        vec2 c = uv - 0.5;
        col *= 1.12 - 0.9 * dot(c, c);
        col = 1.0 - exp(-col * 1.7);
        col = pow(col, vec3(0.86));
        color = vec4(col + (hash(gl_FragCoord.xy + 17.0) - 0.5) / 200.0, 1.0);
    }
    """);

struct Numbers { head: float4, strike: float4, cloud_end: float4, main_pts: float4[33], fork_pts: float4[36] }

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

// Two points fit in each float4 the graphics card reads.
fn put_point(slot: float4&, second: bool, x: f64, y: f64) {
    if second { slot.z = x as f32; slot.w = y as f32; } else { slot.x = x as f32; slot.y = y as f32; }
}

// Brightness over time: a bright flash, a weaker one, then a last dim one.
fn blink(age: f64, at: f64, width: f64) -> f64 { return max(0.0, 1.0 - abs(age - at) / width); }

let PERIOD = 2.4;
let ROD_X = 1.115;    // the tip of the castle's tallest spire
let ROD_Y = 0.355;
var main_x: f64[65] = [0.0; 65];
var main_y: f64[65] = [0.0; 65];
var aimed = -1.0;     // where the pointer was when this strike began
var aimed_index = -1.0;

export "lightning-bolt" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BOLT);
        built = true;
    }
    let levels = floor(number_control("levels", 5) + 0.5);
    let forks = toggle("forks");

    // A new strike every 2.4 seconds. The pointer aims it. Otherwise it hits the castle's spire
    // two times out of three and the open sea the third time.
    let index = floor(time / PERIOD);
    let age = time - index * PERIOD;
    if index != aimed_index {
        aimed = if hover { px / 100 } else { -1.0 };
        aimed_index = index;
    }
    var land_x = if aimed >= 0 { aimed } else if index % 3 == 2 { 0.22 + 0.4 * rnd(index * 7.1 + 1.0) } else { ROD_X };
    var land_y = 0.79;
    // Lightning prefers the highest point around, so a near miss jumps to the spire.
    if abs(land_x - ROD_X) < 0.17 { land_x = ROD_X; land_y = ROD_Y; }
    let lean = (0.22 + 0.24 * rnd(index * 3.3 + 2.0)) * (if land_x > 0.8 { -1.0 } else { 1.0 });
    let top_x = land_x + lean;

    // The first flash is the brightest. A dim line and lit clouds stay behind for a moment.
    var flash = max(blink(age, 0.10, 0.11), max(0.7 * blink(age, 0.25, 0.09), 0.5 * blink(age, 0.43, 0.16)));
    if age > 0.12 { flash = max(flash, 0.42 * exp(-(age - 0.12) * 2.6)); }
    let after = max(flash * 0.95, 0.55 * exp(-age * 1.5) * min(1.0, age * 12));

    var pack = Numbers {
        float4 { time as f32, 0.0, 0.0, if forks { 1.0 } else { 0.0 } },
        float4 { land_x as f32, land_y as f32, age as f32, (age * 14.0 * land_y) as f32 },
        float4 { top_x as f32, 0.02, flash as f32, after as f32 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 33],
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 36],
    };

    let count = make_bolt(top_x, -0.02, land_x, land_y, index * 13.0 + 5.0, levels as i64, 0.22);
    for i in count {
        main_x[i] = xs[i];
        main_y[i] = ys[i];
        put_point(pack.main_pts[i / 2], i % 2 == 1, xs[i], ys[i]);
    }
    pack.head.y = count as f32;

    // Four forks. Each leaves the bolt at one of its points and heads off to one side and down.
    // One fewer round of splitting than the bolt: they are smaller.
    let fork_levels = clamp(levels - 1, 0.0, 4.0);
    var fork_count = 2;
    for f in 4 {
        let from = floor(count * (0.10 + 0.19 * f + 0.10 * rnd(index * 5.0 + f))) as i64;
        let sx = main_x[from];
        let sy = main_y[from];
        let side = if f % 2 == 0 { 1.0 } else { -1.0 };
        let size = 0.14 + 0.20 * rnd(index * 2.0 + f * 8.0);
        let ex = sx + side * size + (land_x - top_x) * 0.25;
        let ey = sy + size * (0.45 + 0.6 * rnd(index * 6.0 + f * 3.0));
        fork_count = make_bolt(sx, sy, ex, ey, index * 17.0 + f * 100.0, fork_levels as i64, 0.22);
        // Each fork takes 18 slots, so it starts on a fresh float4.
        for i in fork_count { put_point(pack.fork_pts[(f * 18 + i) / 2], i % 2 == 1, xs[i], ys[i]); }
    }
    pack.head.z = fork_count as f32;
    fill_screen_smooth(effect, pack);
}
