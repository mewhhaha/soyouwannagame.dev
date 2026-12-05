namespace water_flow_lesson;
import stage;
import std;
import math;
import gfx;

// Water on a grid. Every cell holds two numbers: how high the ground is and how deep the water
// on it is. Each step, a cell looks at its four neighbours. Wherever the neighbour's surface
// (ground plus water) is lower, it passes some water over. Nothing else is needed: water runs
// downhill, fills a hollow until it is level, and spills over the lowest lip.
// The picture is a fragment shader that reads the grid as a landscape.

let GW = 80;
let GH = 50;
let N = 4000;
let STEP = 1.0 / 30.0;   // the rules run 30 times a second
let PASSES = 3;          // flow passes per step
let LOOP = 40.0;
let PRE = 200;           // steps run before the lesson starts, so the first frame has water
let K = 0.2;             // how much of each height difference moves in one pass
let SPRING_X = 12;
let SPRING_Y = 4;
let WMAX = 0.4;          // water depth that fills the texture's range
let HS = 30.0;           // a height of 1 is this many stage units tall
let P0 = 24.0;           // stage y of the back edge of the map
let PS = 1.45;           // stage units per row of the map

var ground: f64[4000] = [0.0; 4000];
var water: f64[4000] = [0.0; 4000];
var delta: f64[4000] = [0.0; 4000];
var vel_x: f64[4000] = [0.0; 4000];
var vel_y: f64[4000] = [0.0; 4000];
var pixels: u8[16000] = [0; 16000];
var flow_pixels: u8[16000] = [0; 16000];

var tick = 0;
var ready = false;
var spring_rate = 1.0;

// ---- the shader ----

let LAND = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scn;   // time, flow on
    };
    // Red and green hold the ground height (coarse and fine), blue the water depth.
    layout(set = 2, binding = 0) uniform sampler2D height_map;
    // Red and green hold which way the water is moving.
    layout(set = 2, binding = 1) uniform sampler2D flow_map;

    const float HS = 30.0;
    const float P0 = 24.0;
    const float PS = 1.45;
    const float WMAX = 0.4;
    const float SKIRT = 5.0;
    const vec2 TEXEL = vec2(1.0 / 80.0, 1.0 / 50.0);

    float ground_at(vec2 t) {
        vec4 c = textureLod(height_map, t, 0.0);
        return (c.r * 255.0 + c.g) / 255.0;
    }
    float water_at(vec2 t) {
        return textureLod(height_map, t, 0.0).b * WMAX;
    }
    // Where a point of the screen falls on the map, as a texture position.
    vec2 map_pos(float x, float y) {
        return vec2(x / 160.0, (y - P0) / (PS * 50.0));
    }
    // A heightfield seen from the south: a point at height z is drawn z units above its place on the ground.
    vec3 slope_normal(vec2 t, float wet) {
        float hx = (ground_at(t + vec2(TEXEL.x, 0.0)) + wet * water_at(t + vec2(TEXEL.x, 0.0)))
                 - (ground_at(t - vec2(TEXEL.x, 0.0)) + wet * water_at(t - vec2(TEXEL.x, 0.0)));
        float hy = (ground_at(t + vec2(0.0, TEXEL.y)) + wet * water_at(t + vec2(0.0, TEXEL.y)))
                 - (ground_at(t - vec2(0.0, TEXEL.y)) + wet * water_at(t - vec2(0.0, TEXEL.y)));
        return normalize(vec3(-hx * HS * 0.5, -hy * HS * 0.5, 1.0));
    }
    float hash21(vec2 p) {
        return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
    }
    float value_noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }
    vec3 ground_colour(float h, float steep, vec3 n, vec2 sp) {
        vec3 sand = vec3(0.78, 0.64, 0.42);
        vec3 grass = vec3(0.36, 0.55, 0.28);
        vec3 stone = vec3(0.58, 0.52, 0.50);
        vec3 base = mix(sand, grass, smoothstep(0.18, 0.36, h));
        base = mix(base, stone, smoothstep(0.52, 0.72, h));
        base = mix(base, stone * 0.85, smoothstep(0.35, 0.8, steep));
        vec3 sun = normalize(vec3(-0.6, 0.45, 0.65));
        float lit = clamp(dot(n, sun), 0.0, 1.0);
        // Grain, so the ground is not a smooth blur, and a faint contour line every so often.
        float grain = 0.82 + 0.3 * value_noise(sp * 0.8) + 0.18 * value_noise(sp * 2.6);
        float contour = 1.0 - 0.08 * (1.0 - smoothstep(0.0, 0.1, abs(fract(h * 16.0) - 0.5) - 0.4));
        return base * (0.34 + 0.86 * lit) * grain * contour;
    }

    void main() {
        float sx = uv.x * 160.0;
        float sy = uv.y * 100.0;
        vec3 sky = mix(vec3(0.05, 0.07, 0.16), vec3(0.14, 0.17, 0.30), 1.0 - uv.y);

        // The front wall of the map: earth under the front edge.
        float front = P0 + PS * 50.0;
        vec2 ft = vec2(sx / 160.0, 0.999);
        float front_top = ground_at(ft) * HS + water_at(ft) * HS;
        float zf = front - sy;
        if (zf <= front_top && zf >= -SKIRT) {
            float band = floor((zf + SKIRT) / 2.2);
            vec3 earth = mix(vec3(0.33, 0.22, 0.17), vec3(0.45, 0.31, 0.22), mod(band, 2.0));
            vec3 wet_wall = vec3(0.16, 0.38, 0.64);
            float under = water_at(ft) * HS;
            float up = zf - (front_top - under);
            color = vec4(up > 0.0 ? mix(earth, wet_wall, 0.78) : earth, 1.0);
            return;
        }

        // March from the front (high, near) to the back until the line of sight dips under the surface.
        float z = 30.0;
        float z_prev = z;
        bool found = false;
        for (int i = 0; i < 90; i++) {
            float yp = sy + z;
            vec2 t = map_pos(sx, yp);
            if (t.y < 0.0) { break; }
            if (t.y <= 1.0) {
                float top = (ground_at(t) + water_at(t)) * HS;
                if (z <= top) { found = true; break; }
            }
            z_prev = z;
            z -= 0.5;
        }
        if (!found) { color = vec4(sky, 1.0); return; }
        // Settle between the last two steps.
        float lo = z;
        float hi = z_prev;
        for (int j = 0; j < 5; j++) {
            float mid = 0.5 * (lo + hi);
            vec2 tm = map_pos(sx, sy + mid);
            if (mid <= (ground_at(tm) + water_at(tm)) * HS) { lo = mid; } else { hi = mid; }
        }
        z = lo;
        vec2 t = map_pos(sx, sy + z);
        float h = ground_at(t);
        float w = water_at(t);
        vec3 gn = slope_normal(t, 0.0);
        vec3 land = ground_colour(h, 1.0 - gn.z, gn, vec2(sx, sy));

        vec3 outc = land;
        if (w > 0.0015) {
            // Water: darker and bluer the deeper it is, with the ground showing through shallows.
            float depth = w * HS;
            vec3 shallow = vec3(0.30, 0.66, 0.80);
            vec3 deep = vec3(0.07, 0.22, 0.55);
            vec3 tint = mix(shallow, deep, 1.0 - exp(-depth * 0.42));
            float clear = exp(-depth * 0.75);
            vec3 body = mix(tint, land * vec3(0.8, 0.95, 1.0), clear * 0.7);
            // Streaks that slide along the current.
            vec2 vel = (textureLod(flow_map, t, 0.0).rg - 0.5) * 2.0;
            float speed = length(vel);
            vec2 dir = vel / max(speed, 0.001);
            float phase = dot(vec2(sx, sy), dir) * 1.4 - scn.x * (1.5 + 7.0 * speed);
            float across = dot(vec2(sx, sy), vec2(-dir.y, dir.x)) * 0.9;
            float streak = smoothstep(0.55, 1.0, sin(phase + 1.5 * sin(across)));
            body += vec3(0.8) * streak * smoothstep(0.05, 0.35, speed) * 0.5 * scn.y;
            // Sky glint from the water's own slope, and a pale rim where it is thin.
            vec3 wn = slope_normal(t, 1.0);
            vec3 sun = normalize(vec3(-0.6, 0.45, 0.65));
            float glint = pow(clamp(dot(reflect(-sun, wn), vec3(0.0, 0.5, 0.85)), 0.0, 1.0), 12.0);
            body += vec3(0.9, 0.95, 1.0) * glint * 0.4;
            float rim = 1.0 - smoothstep(0.0, 0.03, w);
            body = mix(body, vec3(0.88, 0.96, 1.0), rim * 0.55);
            float cover = smoothstep(0.0015, 0.012, w);
            outc = mix(land, body, cover);
        }
        // Distance haze toward the back of the map.
        outc = mix(outc, sky, 0.18 * (1.0 - t.y) * (1.0 - t.y));
        color = vec4(outc, 1.0);
    }
    """);

struct Numbers { scn: float4 }

var effect = gfx::Pipeline { 0 };
var height_map = gfx::Texture { 0 };
var flow_map = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };

// ---- the world ----

fn gauss(x: f64, y: f64, cx: f64, cy: f64, r: f64) -> f64 {
    let dx = (x - cx) / r;
    let dy = (y - cy) / r;
    return exp(-0.5 * (dx * dx + dy * dy));
}

fn hash(x: f64, y: f64) -> f64 {
    let v = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - floor(v);
}

// Smooth random bumps: random heights at whole numbers, blended between.
fn noise(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let top = hash(ix, iy) + (hash(ix + 1.0, iy) - hash(ix, iy)) * sx;
    let bottom = hash(ix, iy + 1.0) + (hash(ix + 1.0, iy + 1.0) - hash(ix, iy + 1.0)) * sx;
    return top + (bottom - top) * sy;
}

// A slope that runs toward the viewer, with three hollows cut into it.
fn build_ground() {
    for y in GH {
        for x in GW {
            let u = x / 80.0;
            let v = y / 50.0;
            var h = 0.74 - 0.52 * v + 0.05 * u;
            // Hills and rough ground on top of the slope.
            h += 0.16 * (noise(x / 9.0, y / 9.0) - 0.5);
            h += 0.07 * (noise(x / 4.0 + 20.0, y / 4.0) - 0.5);
            h += 0.025 * (noise(x / 1.8 + 50.0, y / 1.8) - 0.5);
            // The upper basin catches the spring, the lower basin on the right and the pond on the left take the spill.
            h -= 0.30 * gauss(u, v, 0.30, 0.30, 0.095);
            h -= 0.20 * gauss(u, v, 0.70, 0.68, 0.11);
            h -= 0.20 * gauss(u, v, 0.18, 0.74, 0.10);
            // A groove where the spring begins.
            h -= 0.07 * gauss(u, v, 0.15, 0.08, 0.05);
            ground[y * GW + x] = clamp(h, 0.02, 0.98);
            water[y * GW + x] = 0.0;
            vel_x[y * GW + x] = 0.0;
            vel_y[y * GW + x] = 0.0;
        }
    }
}

fn surface(i: i64) -> f64 { return ground[i] + water[i]; }

// One pass: every cell compares its surface with its four neighbours and sends a share of
// the difference to each lower one, never more than it holds.
fn flow_pass() {
    for i in N { delta[i] = 0.0; }
    for y in GH {
        for x in GW {
            let i = y * GW + x;
            let wi = water[i];
            if wi < 0.00001 { continue; }
            let s = ground[i] + wi;
            var fe = 0.0;
            var fw = 0.0;
            var fs = 0.0;
            var fn_ = 0.0;
            if x + 1 < GW { fe = max(0.0, (s - surface(i + 1)) * K); }
            if x > 0 { fw = max(0.0, (s - surface(i - 1)) * K); }
            if y + 1 < GH { fs = max(0.0, (s - surface(i + GW)) * K); }
            if y > 0 { fn_ = max(0.0, (s - surface(i - GW)) * K); }
            let total = fe + fw + fs + fn_;
            if total <= 0.0 { continue; }
            // A cell cannot give away more than it has.
            let scale = min(1.0, wi / total);
            fe = fe * scale;
            fw = fw * scale;
            fs = fs * scale;
            fn_ = fn_ * scale;
            delta[i] = delta[i] - fe - fw - fs - fn_;
            if x + 1 < GW { delta[i + 1] = delta[i + 1] + fe; }
            if x > 0 { delta[i - 1] = delta[i - 1] + fw; }
            if y + 1 < GH { delta[i + GW] = delta[i + GW] + fs; }
            if y > 0 { delta[i - GW] = delta[i - GW] + fn_; }
            // Remember which way the water went, to draw the current.
            vel_x[i] = vel_x[i] + (fe - fw);
            vel_y[i] = vel_y[i] + (fs - fn_);
        }
    }
    for i in N { water[i] = max(0.0, water[i] + delta[i]); }
}

fn world_step(flowing: bool) {
    for i in N {
        vel_x[i] = vel_x[i] * 0.6;
        vel_y[i] = vel_y[i] * 0.6;
    }
    if flowing {
        for p in PASSES {
            // The spring adds a little water every pass.
            for dy in 3 {
                for dx in 3 {
                    let at = (SPRING_Y + dy) * GW + SPRING_X + dx;
                    water[at] = water[at] + 0.003 * spring_rate;
                }
            }
            flow_pass();
        }
    }
    tick += 1;
}

// Raise the ground round a cell, strongest in the middle.
fn raise(cx: f64, cy: f64, radius: f64, amount: f64) {
    let x0 = max(0.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 1.0, ceil(cx + radius)) as i64;
    let y0 = max(0.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 1.0, ceil(cy + radius)) as i64;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                ground[i] = min(0.98, ground[i] + amount * (1.0 - d * d));
            }
        }
    }
}

// The autopilot is a ridge built across the first spill, so the water has to find another way.
// It returns where the "hand" is, or -1 when it is idle.
// The autopilot is a hand that builds a ridge across the first spill, so the water has to find another way.
fn hand_at(t: f64) -> f64, f64, bool {
    if t > 8.5 && t < 13.3 {
        let f = clamp((t - 9.0) / 4.0, 0.0, 1.0);
        return 1.0 + 13.0 * f, 23.0 + 0.6 * sin(f * 3.0), true;
    }
    return 0.0, 0.0, false;
}

fn autopilot_step(t: f64) {
    let hx, hy, active = hand_at(t);
    if active && t > 9.0 && t < 13.0 { raise(hx, hy, 3.0, 0.0075); }
}

fn rebuild() {
    build_ground();
    tick = 0;
    // The warm-up always runs the water, whatever the toggle says, so there is something to freeze.
    for i in PRE { world_step(true); }
    tick = 0;
}

// Find the map cell under a point of the screen: look down the line of sight until it dips below the surface.
fn pick(sx: f64, sy: f64) -> f64, f64, bool {
    let cx = sx / 2.0;
    var z = 30.0;
    while z > -2.0 {
        let cy = (sy + z - P0) / PS;
        if cy < 0.0 { return 0.0, 0.0, false; }
        if cy <= 49.0 {
            let i = (cy as i64) * GW + clamp(cx, 0.0, 79.0) as i64;
            if z <= (ground[i] + water[i]) * HS { return cx, cy, true; }
        }
        z -= 0.5;
    }
    return 0.0, 0.0, false;
}

fn upload() {
    for i in N {
        let hv = clamp(ground[i], 0.0, 0.999) * 255.0;
        let coarse = floor(hv);
        pixels[i * 4] = coarse as u8;
        pixels[i * 4 + 1] = ((hv - coarse) * 255.0 + 0.5) as u8;
        pixels[i * 4 + 2] = (clamp(water[i] / WMAX, 0.0, 1.0) * 255.0 + 0.5) as u8;
        pixels[i * 4 + 3] = 255;
        let sp = 9.0;
        flow_pixels[i * 4] = (clamp(vel_x[i] * sp * 0.5 + 0.5, 0.0, 1.0) * 255.0) as u8;
        flow_pixels[i * 4 + 1] = (clamp(vel_y[i] * sp * 0.5 + 0.5, 0.0, 1.0) * 255.0) as u8;
        flow_pixels[i * 4 + 2] = 0;
        flow_pixels[i * 4 + 3] = 255;
    }
    gfx::update_texture(height_map, pixels[..]);
    gfx::update_texture(flow_map, flow_pixels[..]);
}

export "water-flow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let flowing = toggle("flow");
    spring_rate = number_control("spring", 1.0);
    if !ready {
        effect = screen_shader(LAND);
        height_map = gfx::texture2d(80, 50);
        flow_map = gfx::texture2d(80, 50);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        rebuild();
        ready = true;
    }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if target < tick * STEP - 0.05 { rebuild(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 1500 } else { 6 };
    for n in min(behind, cap) {
        autopilot_step(tick * STEP);
        world_step(flowing);
    }

    // The pointer builds ground wherever it is.
    var mx = 0.0;
    var my = 0.0;
    var using = false;
    if hover {
        let cx, cy, ok = pick(px, py);
        if ok {
            raise(cx, cy, 3.0, 0.012);
            mx = cx;
            my = cy;
            using = true;
        }
    } else {
        let hx, hy, active = hand_at(tick * STEP);
        mx = hx;
        my = hy;
        using = active;
    }

    upload();
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, height_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, flow_map, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, if flowing { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    if using {
        // A soft ring where the ground is being raised.
        let gi = (clamp(my, 0.0, 49.0) as i64) * GW + clamp(mx, 0.0, 79.0) as i64;
        let sx = mx * 2.0;
        let sy = P0 + my * PS - (ground[gi] + water[gi]) * HS;
        additive(true);
        glow(sx, sy, 6, 255, 190, 80);
        additive(false);
        ring(sx, sy, 5.0, "#ffd990", 1.2, 1.0);
    }
}
