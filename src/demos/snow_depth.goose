namespace snow_depth_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let GX = 80.0;          // the generator
let GY = 50.0;
let WALKERS = 17;       // 13 on fixed routes, then 4 strays that keep picking new ones
let FIXED = 13;
let NODES = 11;


// The picture is drawn by a fragment shader, a small program the graphics card runs for every
// pixel. The walkers, heat and snowfall stay on the CPU and keep editing the depth map. Each
// frame the map is uploaded as a texture, and the shader turns it into ground, snow and light.
let SNOW = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scene;  // time, simulation tick, slope lighting on, snow on the roof of building 4
        vec4 roofs;  // snow on the roofs of buildings 0 to 3
    };
    // The depth map. The CPU keeps it and uploads it every frame. The graphics card blends the
    // four nearest cells for us, so the snow surface is smooth instead of square.
    layout(set = 2, binding = 0) uniform sampler2D depth_map;

    // Everything works in map cells, (0, 0) top left to (160, 100) bottom right, with colours 0 to 255.
    const vec2 GEN = vec2(80.0, 50.0);  // the generator
    // The five buildings: x, y, width and height of the roof. A wall four cells tall hangs under it.
    const vec4 HOUSE[5] = vec4[5](
        vec4(22.0, 22.0, 22.0, 11.0), vec4(112.0, 20.0, 24.0, 11.0), vec4(22.0, 62.0, 20.0, 10.0),
        vec4(116.0, 62.0, 22.0, 10.0), vec4(66.0, 14.0, 18.0, 9.0));

    // A random number for a grid cell.
    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // Smooth noise: a random number at each grid corner, blended between the corners.
    float vnoise(vec2 p) {
        vec2 i = floor(p), f = smoothstep(0.0, 1.0, fract(p));
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
    }

    // Light that falls off with the square of distance.
    float light_at(vec2 p, vec2 centre, float radius) {
        float t = max(0.0, 1.0 - dot(p - centre, p - centre) / (radius * radius));
        return t * t;
    }

    // The depth map between the cells. Red and green hold the depth as two bytes, coarse and fine:
    // blending each byte on its own still gives the blended depth. Blue is 1 where there is snow.
    vec4 map_at(vec2 p) {
        return textureLod(depth_map, p / vec2(160.0, 100.0), 0.0);
    }
    float depth_of(vec4 m) {
        return (m.r + m.g / 255.0) * 1.2;
    }

    // The height the light sees: the depth, plus faint wind ripples where there is snow.
    float height_at(vec2 p) {
        float d = depth_of(map_at(p));
        float ripple = 0.5 + 0.25 * sin(p.x * 0.11 + 2.0 * sin(p.y * 0.07)) + 0.25 * sin(p.y * 0.19 + p.x * 0.05 + 1.0);
        return d + (clamp(ripple, 0.0, 1.0) - 0.5) * 0.16 * min(d * 4.0, 1.0);
    }

    // A roof: shingles, with snow that thins toward the eaves and where the generator warms it.
    vec3 roof_colour(vec2 p, vec4 h, float amount, bool sloped, float amb) {
        vec2 q = p - h.xy;
        float ridge = h.y + h.w * 0.45;
        bool upper = p.y < ridge;
        bool edge = q.x < 1.0 || q.x >= h.z - 1.0 || q.y < 1.0 || q.y >= h.w - 1.0;
        float blob = 0.5 + 0.5 * sin(p.x * 0.7 + 3.0 * sin(p.y * 0.5));
        float clump = clamp((vnoise(p * 1.2 + vec2(3.0, 7.0)) - 0.5) * 1.6 + 0.5, 0.0, 1.0);
        float cover = amount * 1.25 - (0.6 * clump + 0.4 * blob) * 0.85;
        if (edge) cover -= 0.5;
        if (p.y > ridge - 2.0 && p.y < ridge + 1.0) cover += 0.15;
        vec3 c = upper ? vec3(112.0, 78.0, 70.0) : vec3(62.0, 44.0, 52.0);
        if (edge) c *= vec3(0.7, 0.7, 0.75);
        // With slope lighting off the roof snow is one flat colour.
        if (cover > 0.2) c = !sloped ? vec3(200.0, 210.0, 232.0) : upper ? vec3(222.0, 234.0, 255.0) : vec3(142.0, 162.0, 206.0);
        if (cover > 0.2 && cover < 0.35) c *= vec3(0.85, 0.85, 0.9);
        float warm = light_at(p, GEN, 50.0) * (0.8 + 0.2 * sin(scene.y * 0.4));
        return c * amb * 0.9 + vec3(120.0, 52.0, 8.0) * warm;
    }

    // A front wall: two lit windows and a door in the middle.
    vec3 wall_colour(vec2 p, vec4 h) {
        vec2 q = floor(p) - vec2(h.x, h.y + h.w);
        bool door = abs(q.x - h.z * 0.5) < 1.6 && q.y > 0.0;
        bool window = (abs(q.x - 4.0) < 1.6 || abs(q.x - (h.z - 5.0)) < 1.6) && q.y > 0.0 && q.y < 3.0;
        if (window) return vec3(255.0, 190.0, 92.0);
        if (door) return vec3(26.0, 20.0, 28.0);
        return q.y == 3.0 ? vec3(34.0, 27.0, 36.0) : vec3(52.0, 40.0, 50.0);
    }

    // The ground, and the snow lying on it. m is the depth map here.
    vec3 terrain(vec2 p, float amb, vec4 m, float time, bool sloped) {
        float d = depth_of(m);
        float flick = 0.88 + 0.12 * sin(time * 9.0) * sin(time * 5.3 + 1.0) + 0.04 * sin(time * 23.0);
        // Lamplight from the generator and from the windows of every building.
        float windows = 0.0;
        for (int i = 0; i < 5; i++) windows = max(windows, light_at(p, HOUSE[i].xy + vec2(HOUSE[i].z * 0.5, HOUSE[i].w + 3.0), 17.0));
        float warm = light_at(p, GEN, 50.0) * flick * 0.9 + windows * 0.8;
        // Ground: dark and wet, catching the orange light.
        float gr = hash(floor(p * 3.0));
        float lamp = 0.75 + gr * 0.25;
        vec3 col = vec3(22.0 + 8.0 * gr, 22.0 + 7.0 * gr, 32.0 + 8.0 * gr) * amb + vec3(120.0 * lamp, 62.0 * lamp, 20.0) * warm;

        // Snow, where there is depth. Without slope lighting it is all or nothing, so draw its edge
        // where the blended snow/no-snow flag crosses one half: a clean line, not a staircase of cells.
        float edge = max(fwidth(m.b), 0.0005);
        float cover = sloped ? clamp((d - 0.03) / 0.2, 0.0, 1.0) : smoothstep(0.5 - edge, 0.5 + edge, m.b);
        if (cover > 0.0) {
            vec3 s = vec3(168.0, 182.0, 212.0);
            if (sloped) {
                // The slope is how fast the surface rises: compare the height a cell either side.
                float l = height_at(p - vec2(1.0, 0.0)), r = height_at(p + vec2(1.0, 0.0));
                float u = height_at(p - vec2(0.0, 1.0)), n = height_at(p + vec2(0.0, 1.0));
                vec2 slope = vec2(r - l, n - u) * 0.5 * 4.6;
                float lit = clamp((dot(slope, vec2(0.5, 0.55)) + 0.67) / sqrt(dot(slope, slope) + 1.0), 0.0, 1.0);
                // Cold shadow to cold light.
                float t = clamp((lit - 0.22) / 0.9, 0.0, 1.0);
                float k = t * t * 0.4 + t * 0.6;
                s = vec3(mix(34.0, 196.0, k), mix(50.0, 218.0, k), mix(104.0, 255.0, t));
                // Inside a trench the sky is mostly blocked, and thin snow is a little dirtier.
                float cavity = clamp(((l + r + u + n) * 0.25 - d) * 3.2, 0.0, 1.0);
                float dark = (1.0 - 0.5 * cavity) * (0.72 + 0.28 * min(d, 1.0)) * 0.92;
                s *= vec3(dark, dark, dark + 0.1 * cavity);
                // A few crystals catch the light, each twinkling on its own beat.
                float seed = hash(floor(p * 2.0) + vec2(9.0, 4.0));
                if (seed > 0.965 && lit > 0.55 && fract(seed * 94.0 + floor(time * 4.0) * 0.618) > 0.6)
                    s += 90.0 * smoothstep(0.5, 0.15, length(fract(p * 2.0) - 0.5));
            }
            // Buildings shade the snow beside them: a block to the lower right of each roof.
            float shade = 0.0;
            for (int i = 0; i < 5; i++) {
                vec2 lo = p - HOUSE[i].xy - vec2(3.0, 2.0), hi = HOUSE[i].xy + HOUSE[i].zw + vec2(5.0, 8.0) - p;
                shade = max(shade, smoothstep(0.0, 0.6, min(min(lo.x, lo.y), min(hi.x, hi.y))));
            }
            // Warm light tints the snow orange.
            s = s * (1.0 - 0.38 * shade) * amb + vec3(120.0, 48.0, -26.0) * warm;
            col = mix(col, s, cover);
        }
        return col;
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        // Darker toward the crater rim.
        vec2 v = (p - vec2(80.0, 50.0)) / vec2(84.0, 56.0);
        float amb = 1.0 - 0.6 * clamp((dot(v, v) - 0.5) / 0.7, 0.0, 1.0);
        vec3 col = terrain(p, amb, map_at(p), scene.x, scene.z > 0.5);
        // Roofs and walls go over the ground.
        for (int i = 0; i < 5; i++) {
            vec4 h = HOUSE[i];
            vec2 q = p - h.xy;
            if (q.x < 0.0 || q.x >= h.z || q.y < 0.0 || q.y >= h.w + 4.0) continue;
            col = q.y < h.w ? roof_colour(p, h, i < 4 ? roofs[i] : scene.w, scene.z > 0.5, amb) : wall_colour(p, h);
        }
        // A touch of noise hides banding in the dark gradients.
        color = vec4((col + hash(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { scene: float4, roofs: float4 }

var effect = gfx::Pipeline { 0 };
var depth_map = gfx::Texture { 0 };
var depth_sampler = gfx::Sampler { 0 };

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[16000] = [0.0; 16000];
var heat: f32[16000] = [0.0; 16000];   // how much depth the generator melts from each cell per step
var pixels: u8[64000] = [0; 64000];    // the map packed as RGBA, ready to upload as a texture

var roof_snow: f64[5] = [0.0; 5];
var heat_radius = -1.0;
var seed = 1;
var tick = 0;
var ready = false;
var built = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;

// Walkers: each goes back and forth between two nodes.
var wa: f64[17] = [0.0; 17];
var wb: f64[17] = [0.0; 17];
var wt: f64[17] = [0.0; 17];     // how far along the route, 0 to 1
var wdir: f64[17] = [1.0; 17];
var wwait: f64[17] = [0.0; 17];
var wspeed: f64[17] = [14.0; 17];
var wside: f64[17] = [0.0; 17];  // sideways offset so walkers do not stack exactly
var wlegs: f64[17] = [0.0; 17];  // how many legs a stray has walked on this route
var wx: f64[17] = [0.0; 17];
var wy: f64[17] = [0.0; 17];
var wmoving: f64[17] = [0.0; 17];

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hash2(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Where a route can start or end: building doors, the generator's two doors, the resource piles.
fn node_x(n: i64) -> f64 {
    let xs = [33.0, 124.0, 32.0, 127.0, 75.0, 71.0, 89.0, 16.0, 144.0, 60.0, 102.0];
    return xs[n];
}
fn node_y(n: i64) -> f64 {
    let ys = [38.0, 36.0, 78.0, 78.0, 28.0, 62.0, 62.0, 47.0, 45.0, 88.0, 88.0];
    return ys[n];
}
fn route_a(r: i64) -> i64 {
    let a = [7, 0, 8, 1, 7, 9, 9, 10, 10, 4, 4, 0, 1];
    return a[r];
}
fn route_b(r: i64) -> i64 {
    let b = [0, 5, 1, 6, 5, 2, 5, 3, 6, 0, 1, 5, 6];
    return b[r];
}

// A route is fine if its straight line stays clear of the generator.
fn clear_of_generator(a: i64, b: i64) -> bool {
    let ax = node_x(a);
    let ay = node_y(a);
    let dx = node_x(b) - ax;
    let dy = node_y(b) - ay;
    let len2 = dx * dx + dy * dy;
    if len2 < 900 { return false; }
    let u = clamp(((GX - ax) * dx + (GY - ay) * dy) / len2, 0.0, 1.0);
    return hypot(ax + dx * u - GX, ay + dy * u - GY) > 10;
}

// A stray starts at node `from` and picks a random other node to walk to.
fn new_stray_route(i: i64, from: i64) {
    wa[i] = from;
    wb[i] = (from + 1) % NODES;
    for tries in 24 {
        let b = floor(rnd() * NODES) as i64;
        if b != from && clear_of_generator(from, b) {
            wb[i] = b;
            break;
        }
    }
    wt[i] = 0;
    wdir[i] = 1;
    wlegs[i] = 0;
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.6 * radius + 3.0;
    for y in 100 {
        for x in 160 {
            let d = hypot(x - GX, y - GY);
            let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
            heat[y * 160 + x] = (0.05 * t * t) as f32;
        }
    }
    heat_radius = radius;
}

fn building_x(b: i64) -> f64 { let v = [22.0, 112.0, 22.0, 116.0, 66.0]; return v[b]; }
fn building_y(b: i64) -> f64 { let v = [22.0, 20.0, 62.0, 62.0, 14.0]; return v[b]; }
fn building_w(b: i64) -> f64 { let v = [22.0, 24.0, 20.0, 22.0, 18.0]; return v[b]; }
fn building_h(b: i64) -> f64 { let v = [11.0, 11.0, 10.0, 10.0, 9.0]; return v[b]; }

fn build_world() {
    seed = 11;
    tick = 0;
    built = true;
    for y in 100 {
        for x in 160 {
            snow[y * 160 + x] = (0.93 + 0.07 * hash2(x * 0.5, y * 0.5)) as f32;
        }
    }
    for b in 5 { roof_snow[b] = 0.3 + 0.05 * b; }
    for i in WALKERS {
        if i < FIXED {
            wa[i] = route_a(i);
            wb[i] = route_b(i);
            wt[i] = 0;
            wdir[i] = if i % 2 == 0 { 1.0 } else { -1.0 };
            wt[i] = if wdir[i] > 0 { 0.0 } else { 1.0 };
            wwait[i] = 0.35 * i;
            wspeed[i] = 12 + 5 * rnd();
        } else {
            new_stray_route(i, (i * 3) % NODES);
            wwait[i] = 4 + 5 * (i - FIXED);
            wspeed[i] = 15 + 4 * rnd();
        }
        wside[i] = rnd() - 0.5;
        wx[i] = node_x(wa[i] as i64);
        wy[i] = node_y(wa[i] as i64);
        wmoving[i] = 0;
    }
}

// Press a walker's feet into the map: a soft round dent, and a small ridge pushed up at the sides.
// Each stamp only digs part of the way, so a path walked often ends up deeper than one walked once.
fn stamp(cx: f64, cy: f64, r: f64, press: f64) {
    let x0 = max(floor(cx - r * 1.8) as i64, 0);
    let x1 = min(ceil(cx + r * 1.8) as i64, 159);
    let y0 = max(floor(cy - r * 1.8) as i64, 0);
    let y1 = min(ceil(cy + r * 1.8) as i64, 99);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let q = ((x - cx) * (x - cx) + (y - cy) * (y - cy)) / (r * r);
            let i = y * 160 + x;
            let d = snow[i];
            if q < 1 {
                let bottom = 0.06 + 0.4 * q;
                if d > bottom { snow[i] = (d - (d - bottom) * press * (1 - q)) as f32; }
            } else if q < 3.2 && d > 0.6 {
                let u = (q - 1) / 2.2;
                snow[i] = min(1.14, d + 0.003 * 4 * u * (1 - u)) as f32;
            }
        }
    }
}

fn walk(i: i64) {
    wmoving[i] = 0;
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let ax = node_x(wa[i] as i64);
    let ay = node_y(wa[i] as i64);
    let dx = node_x(wb[i] as i64) - ax;
    let dy = node_y(wb[i] as i64) - ay;
    let len = max(hypot(dx, dy), 1.0);
    wt[i] = wt[i] + wdir[i] * wspeed[i] * STEP / len;
    if wt[i] >= 1 || wt[i] <= 0 {
        wt[i] = clamp(wt[i], 0.0, 1.0);
        wdir[i] = -wdir[i];
        wwait[i] = 0.5 + 1.2 * rnd();
        wlegs[i] = wlegs[i] + 1;
        // A stray walks its route there and back twice, then heads somewhere new.
        if i >= FIXED && wlegs[i] >= 4 {
            var best = 0;
            var near = 1000000.0;
            for n in NODES {
                let dd = hypot(node_x(n) - wx[i], node_y(n) - wy[i]);
                if dd < near { near = dd; best = n; }
            }
            new_stray_route(i, best);
        }
        return;
    }
    let nx = -dy / len;
    let ny = dx / len;
    wx[i] = ax + dx * wt[i] + nx * wside[i];
    wy[i] = ay + dy * wt[i] + ny * wside[i];
    wmoving[i] = 1;
    stamp(wx[i], wy[i], 2.5, 0.13);
}

// One step of the whole world.
fn world_step(fall: f64) {
    for i in WALKERS { walk(i); }
    if aiming { stamp(aim_x, aim_y, 3.0, 0.3); }
    // Snowfall adds a little everywhere, heat takes some away, and a ridge that is too high settles.
    for i in 16000 {
        var v = snow[i] as f64;
        if v < 1 { v = min(1.0, v + fall); } else if v > 1 { v = v - 0.0006; }
        v = v - heat[i];
        if v < 0 { v = 0.0; }
        snow[i] = v as f32;
    }
    // Roofs collect snow too, and the generator's heat thins it on roofs it can reach.
    for b in 5 {
        let cx = (building_x(b) + building_w(b) * 0.5) as i64;
        let cy = (building_y(b) + building_h(b) * 0.5) as i64;
        let melt = heat[cy * 160 + cx] * 30.0;
        roof_snow[b] = clamp(roof_snow[b] + fall * 1.2 - melt, 0.0, 1.3);
    }
    tick += 1;
}

// Pack the depth map into the texture's bytes: the coarse part of each depth in red and the
// fine part in green, which keeps shallow ripples smooth. Blue says where there is snow, with
// the edges softened over a few cells so the bare patch round the generator comes out round.
fn upload_map() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let depth = clamp((snow[i] as f64) / 1.2, 0.0, 1.0) * 255.0;
            let coarse = floor(depth);
            var snowy = 0.0;
            for dy in 3 {
                for dx in 3 {
                    let n = min(max(y + dy - 1, 0), 99) * 160 + min(max(x + dx - 1, 0), 159);
                    let weight = (if dx == 1 { 2.0 } else { 1.0 }) * (if dy == 1 { 2.0 } else { 1.0 });
                    if snow[n] > 0.02 { snowy += weight; }
                }
            }
            pixels[i * 4] = coarse as u8;
            pixels[i * 4 + 1] = ((depth - coarse) * 255.0 + 0.5) as u8;
            pixels[i * 4 + 2] = (snowy * 255.0 / 16.0 + 0.5) as u8;
            pixels[i * 4 + 3] = 255;
        }
    }
    gfx::update_texture(depth_map, pixels[..]);
}

fn draw_piles() {
    // Resource piles at the rim of the crater: coal, scrap and timber.
    for n in 4 {
        let px = [14.0, 147.0, 58.0, 104.0];
        let py = [46.0, 44.0, 91.0, 91.0];
        let x = px[n];
        let y = py[n];
        ell(x + 1.5, y + 1.5, 7.5, 4, "#10121c");
        if n == 0 || n == 3 {
            ell(x, y, 6.5, 4, "#1c1a24");
            ell(x - 1, y - 1, 4.5, 2.8, "#2a2733");
            ell(x - 2, y - 2, 1.4, 0.9, "#4a4a5e");
        } else if n == 1 {
            ell(x, y, 6.5, 4, "#4a3a30");
            ell(x, y - 1, 4.6, 2.8, "#6a5040");
            rect(x - 5, y - 1, 10, 1, "#33261f");
        } else {
            ell(x, y, 6.5, 4, "#3a3c4a");
            ell(x - 1, y - 1, 4.4, 2.6, "#585c70");
        }
        ell(x - 1.5, y - 2.4, 3.2, 1.1, "#d6e4ff");
    }
}

fn draw_generator(time: f64, wind: f64) {
    ell(GX + 1, GY + 3, 10, 6.5, "#0e1018");
    ell(GX, GY + 1, 9, 6, "#2c2a38");
    ell(GX, GY, 7.5, 5, "#3a3646");
    ell(GX, GY - 2, 5.5, 3.6, "#241f2c");
    additive(true);
    let pulse = 0.85 + 0.15 * sin(time * 6.0) * sin(time * 3.7);
    glow(GX, GY - 1, 17 * pulse, 255, 120, 30);
    ell(GX, GY - 1, 3.4, 2.2, "#7a3a10");
    additive(false);
    ell(GX, GY - 1, 2.4, 1.5, "#ff9a3a");
    ell(GX, GY - 1.3, 1.2, 0.8, "#fff0b0");
    // Two chimneys.
    rect(GX - 6, GY - 9, 3, 7, "#4a4658");
    rect(GX + 3, GY - 11, 3, 9, "#4a4658");
    rect(GX - 6, GY - 9, 3, 1, "#6a667a");
    rect(GX + 3, GY - 11, 3, 1, "#6a667a");
    // Steam: puffs rise from the chimneys, grow and thin out as they go, and lean with the wind.
    for n in 8 {
        let cx = if n % 2 == 0 { GX - 4.5 } else { GX + 4.5 };
        let top = if n % 2 == 0 { GY - 9.0 } else { GY - 11.0 };
        let u = ((time * 0.35 + n * 0.37) % 1.0);
        save();
        opacity((1 - u) * (1 - u) * 0.45);
        ell(cx + wind * u * 1.3 + 2 * sin(n * 2.1 + time * 1.3), top - u * 24, 1.6 + u * 4.2, 1.4 + u * 3.4, "#c4cee6");
        restore();
    }
}

fn draw_walkers(time: f64) {
    for i in WALKERS {
        let x = wx[i];
        let y = wy[i];
        let bob = if wmoving[i] > 0 { 0.35 * sin(time * 13 + i * 2.0) } else { 0.0 };
        let c = i % 4;
        let coat = if c == 0 { "#2a3048" } else if c == 1 { "#7a3a2c" } else if c == 2 { "#38485e" } else { "#4c3a50" };
        ell(x + 0.8, y + 0.9, 2.1, 1.3, "#0c0e18");
        ell(x, y + bob * 0.3, 1.9, 1.5, coat);
        ell(x, y - 0.8 + bob, 1.0, 1.0, "#e2c9a8");
        ell(x, y - 1.3 + bob, 1.05, 0.7, "#141622");
    }
    if aiming {
        let x = aim_x;
        let y = aim_y;
        ell(x + 1, y + 1.4, 4.5, 2.6, "#0c0e18");
        ell(x, y, 4, 2.4, "#4a5068");
        ell(x, y - 0.6, 2.6, 1.4, "#6a7090");
        additive(true);
        glow(x, y, 4, 255, 170, 70);
        additive(false);
    }
}

// Flakes: three layers drifting down and sideways on the wind. Nearer layers are bigger and faster.
fn draw_flakes(time: f64, wind: f64, amount: f64) {
    let count = clamp(18 + 120 * amount, 0.0, 190.0) as i64;
    for n in count {
        let layer = n % 3;
        let speed = 9 + 7 * layer;
        let size = 0.5 + 0.3 * layer;
        let hx = hash2(n * 1.3, 4.1);
        let hy = hash2(n * 2.9, 8.3);
        let sway = 2.5 * sin(time * (0.8 + hx) + n);
        let x = (hx * 160 + (wind * (0.6 + 0.35 * layer)) * time + sway + 1600.0) % 160.0;
        let y = (hy * 100 + speed * time) % 100.0;
        save();
        opacity(0.3 + 0.15 * layer);
        rect(x, y, size, size, "#eef4ff");
        restore();
    }
}


export "snow-depth" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let amount = number_control("snowfall", 1.0);
    let radius = number_control("heat", 13.0);
    let sloped = toggle("slope");
    aiming = hover;
    aim_x = px;
    aim_y = py;
    if !ready {
        effect = screen_shader(SNOW);
        depth_map = gfx::texture2d(160, 100);
        depth_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        ready = true;
        heat_radius = -1;
    }
    if abs(radius - heat_radius) > 0.01 { build_heat(radius); }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if !built || target < tick * STEP - 0.05 { build_world(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2000 } else { 90 };
    let fall = 0.0008 * amount;
    for n in min(behind, cap) { world_step(fall); }

    upload_map();
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, depth_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, tick as f32, if sloped { 1.0 } else { 0.0 }, roof_snow[4] as f32 },
        float4 { roof_snow[0] as f32, roof_snow[1] as f32, roof_snow[2] as f32, roof_snow[3] as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_piles();
    draw_generator(time, 5 + 3 * sin(time * 0.4));
    draw_walkers(time);
    draw_flakes(time, 5 + 3 * sin(time * 0.4), amount);
}
