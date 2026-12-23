namespace volumetric_clouds_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Clouds are not models. They are a density function over a slab of sky, and every pixel marches
// a ray through it. The graphics card runs the whole march in a fragment shader, once per pixel.
// The noise comes from a small table built here: two bytes per cell, a Worley value (round puffs)
// and a plain random value. The table is 32 x 32 x 32 cells and wraps around. It is stored as one
// strip of 33-texel-wide layers, one layer per height, so the card's own blending does the work.
//
// Marching is by far the slowest part, and clouds are soft. So the march runs on a picture with half
// the width and height, a quarter of the pixels, and a second shader stretches that over the sharp
// sky, sea and airship. Games do the same.

let CLOUDS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D table;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;    // direction towards the sun (x, y, z), time
        vec4 knobs;  // coverage, sun height, light march on
    };

    // Where the horizon sits on screen and how far the camera zooms, in stage pixels.
    const float HORIZON = 50.0;
    const float FOCAL = 105.0;
    // The cloud slab: clouds exist only between these two heights, measured from the camera. We fly
    // inside it, above the low clouds and beside the tall ones.
    const float SLAB_LOW = -2.3;
    const float SLAB_HIGH = 1.9;
    // How far a ray goes before the haze has swallowed everything.
    const float FAR = 26.0;
    // How many steps the view ray takes through the slab, and the light ray towards the sun.
    const int STEPS = 52;
    const int LIGHT_STEPS = 5;

    // Colours of the sun, the haze at the horizon and the sky overhead for this sun height.
    // A low sun makes everything warm: blend from the sunset colours to the daytime ones.
    vec3 sun_col;
    vec3 hz_col;
    vec3 top_col;
    void set_colours() {
        float up = smoothstep(0.0, 0.6, knobs.y);
        sun_col = mix(vec3(1.0, 0.36, 0.14), vec3(1.0, 0.93, 0.82), up);
        hz_col = mix(vec3(0.98, 0.42, 0.34), vec3(0.62, 0.78, 0.96), up);
        top_col = mix(vec3(0.10, 0.10, 0.36), vec3(0.08, 0.27, 0.74), up);
    }

    // The ray through this pixel.
    vec3 ray() {
        vec2 p = uv * vec2(160.0, 100.0);
        return normalize(vec3(p.x - 80.0, HORIZON - p.y, FOCAL));
    }

    // Four different ray starts, repeated over every 2 x 2 pixels. Between them they cover the gaps
    // of one step evenly, and the stretch later averages exactly these four.
    float stagger() {
        vec2 odd = mod(floor(gl_FragCoord.xy), 2.0);
        return 0.125 + 0.5 * abs(odd.x - odd.y) + 0.25 * odd.y;
    }

    // One layer of the noise table, blended smoothly. A smoothstep on the sample point makes
    // the card's plain linear blend smooth too. y picks the layer.
    vec4 table_layer(vec2 p, float y) {
        vec2 f = fract(p);
        vec2 at = mod(floor(p), 32.0) + f * f * (3.0 - 2.0 * f) + 0.5;
        return textureLod(table, vec2((y * 33.0 + at.x) / 1056.0, at.y / 32.0), 0.0);
    }

    // Smooth 3D noise: blend two neighbouring layers. Red is Worley, green is random value.
    vec4 lookup(vec3 p) {
        float f = fract(p.y);
        float low = mod(floor(p.y), 32.0);
        return mix(table_layer(p.xz, low), table_layer(p.xz, mod(low + 1.0, 32.0)), f * f * (3.0 - 2.0 * f));
    }

    // The weather map: a slow 2D pattern that says where there is cloud at all.
    // Coverage pushes it up or down.
    float weather(vec2 p) {
        float lift = knobs.x * 0.80 - 0.56;
        float big = 0.65 * table_layer(p * 0.21, 0.0).g;
        // If even the best case for the second layer of noise leaves the sky empty, stop here.
        if (big + 0.35 + lift < 0.0) return 0.0;
        return clamp((big + 0.35 * table_layer(p * 0.53 + vec2(9.0, 0.0), 0.0).g + lift) * 1.9, 0.0, 1.0);
    }

    // Height gradient: flat round bottom, fat top. h is 0 at the bottom of the slab and 1 at the top,
    // cov sets how tall a cloud grows.
    float gradient(float h, float cov) {
        return smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(cov * 0.62, cov * 0.62 + 0.38, h));
    }

    // The big shape: round Worley puffs blended with smooth noise, shaped by height and cut by coverage.
    float shape(vec3 p, float h, float cov) {
        float n = 0.8 * lookup(p * 2.3).r + 0.2 * lookup(p * 0.9 + vec3(5.0, 0.0, 3.0)).g;
        return n * gradient(h, cov) * 1.7 - 0.46 + cov * 0.1;
    }

    // Henyey-Greenstein: how much light scatters towards the viewer.
    // g near 1 is a tight forward lobe (the silver lining).
    float phase(float c, float g) {
        float d = 1.0 + g * g - 2.0 * g * c;
        return (1.0 - g * g) / (d * sqrt(d)) * 0.0796;
    }

    // The light march: from a point in the cloud, take steps towards the sun, each longer than the
    // last, and add up the density in the way.
    float depth_to_sun(vec3 p, float cov) {
        float depth = 0.0;
        float len = 0.1;
        for (int k = 0; k < LIGHT_STEPS; k++) {
            p += sun.xyz * len;
            float h = (p.y - SLAB_LOW) / (SLAB_HIGH - SLAB_LOW);
            if (h < 1.0) depth += max(0.0, shape(p, h, cov)) * 6.0 * len;
            len *= 1.5;
        }
        return depth;
    }

    // March one ray through the slab. The light comes back already multiplied by opacity.
    vec4 march(vec3 d, float jitter) {
        float c = dot(d, sun.xyz);
        float wind = sun.w * 0.9;
        // Where the ray leaves the slab. The steps grow with distance: near clouds need the detail.
        float t1 = min(FAR, (d.y > 0.0 ? SLAB_HIGH : SLAB_LOW) / d.y);
        float grow = pow(1.0 + t1 / 2.2, 1.0 / float(STEPS));
        float dt = 2.2 * (grow - 1.0);
        // Neighbouring pixels start at different depths, which hides the banding between steps. They
        // spread over two steps, because a ray crosses empty sky two steps at a time.
        float t = dt * 2.0 * jitter;
        float trans = 1.0;
        vec3 light = vec3(0.0);
        vec3 ambient = mix(hz_col, top_col, 0.5);
        // A sun near the horizon shines along the slab, so thin it out a little or everything goes black.
        float beer_k = 0.42 + 0.45 * min(1.0, sun.y * 3.0);
        float hg = 0.5 * phase(c, 0.6) + 0.5 * phase(c, -0.15);
        for (int s = 0; s < STEPS; s++) {
            vec3 p = d * t + vec3(wind * 0.35, 0.0, wind * 0.55);
            float h = (p.y - SLAB_LOW) / (SLAB_HIGH - SLAB_LOW);
            // Cheap test first: skip the detail where the weather map says there is nothing.
            // Close to us the clouds stay low, so there is always a clear view.
            float cov = min(weather(p.xz), mix(0.16, 1.0, smoothstep(5.0, 13.0, t)));
            if (cov > 0.02) {
                float dens = shape(p, h, cov);
                if (dens > -0.1) {
                    // Erode the edges with two finer layers of noise.
                    float fine = lookup(p * 6.1 + vec3(2.0, 0.0, 0.0)).r;
                    float finer = lookup(p * 12.7 + vec3(0.0, 3.0, 5.0)).r;
                    dens -= ((1.0 - fine) * 0.42 + (1.0 - finer) * 0.20) * (1.0 - 0.8 * dens);
                    dens = clamp(dens * 7.0, 0.0, 1.0);
                    // Keep a bubble of clear air around the camera.
                    dens *= smoothstep(0.8, 2.2, t);
                    // Beer's law: the more cloud in the step, the less of the ray is left.
                    float a = 1.0 - exp(-dens * dt * 3.2);
                    float lit = 0.20;
                    float amb = 0.4;
                    if (knobs.z > 0.5) {
                        float beer = exp(-depth_to_sun(p, cov) * beer_k);
                        // Powder: thin edges facing the sun look darker.
                        float powder = 1.0 - 0.7 * exp(0.3 - dens * 6.0) * beer;
                        lit = beer * powder * (0.3 + hg * 1.3);
                        amb = 0.16 + 0.55 * h;
                    }
                    vec3 here = lit * sun_col * 2.9 + amb * ambient;
                    // Distant clouds melt into the haze.
                    float haze = 1.0 - exp(-t * t * 0.0042);
                    light += trans * a * mix(here, hz_col, haze);
                    trans *= 1.0 - a;
                    if (trans < 0.03) break;
                }
            } else {
                // Empty sky: jump ahead an extra step.
                t += dt;
                dt *= grow;
                s++;
            }
            t += dt;
            dt *= grow;
        }
        return vec4(light, 1.0 - trans);
    }

    void main() {
        set_colours();
        // The picture holds nothing brighter than 1, which would end up white anyway.
        color = march(ray(), stagger());
    }
    """);

// The sharp half: sky, sea and airship at full size, with the soft picture of the clouds on top.
let SKY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D clouds;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;    // direction towards the sun (x, y, z), time
        vec4 knobs;  // coverage, sun height, light march on
    };

    // Where the horizon sits on screen and how far the camera zooms, in stage pixels.
    const float HORIZON = 50.0;
    const float FOCAL = 105.0;

    // Colours of the sun, the haze at the horizon and the sky overhead for this sun height.
    // A low sun makes everything warm: blend from the sunset colours to the daytime ones.
    vec3 sun_col;
    vec3 hz_col;
    vec3 top_col;
    void set_colours() {
        float up = smoothstep(0.0, 0.6, knobs.y);
        sun_col = mix(vec3(1.0, 0.36, 0.14), vec3(1.0, 0.93, 0.82), up);
        hz_col = mix(vec3(0.98, 0.42, 0.34), vec3(0.62, 0.78, 0.96), up);
        top_col = mix(vec3(0.10, 0.10, 0.36), vec3(0.08, 0.27, 0.74), up);
    }

    // The ray through this pixel.
    vec3 ray() {
        vec2 p = uv * vec2(160.0, 100.0);
        return normalize(vec3(p.x - 80.0, HORIZON - p.y, FOCAL));
    }

    // A random number for this pixel, to jitter the ray starts.
    float grain() { return fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy), vec2(0.06711056, 0.00583715)))); }

    // A small airship to give the clouds a size: distance to its hull, and which part is nearest.
    vec2 airship(vec3 p) {
        float hull = (length(p / vec3(1.0, 0.36, 0.36)) - 1.0) * 0.36;
        vec2 hit = vec2(hull, 1.0);
        vec3 c = abs(p - vec3(0.1, -0.44, 0.0)) - vec3(0.24, 0.06, 0.07);
        float cabin = length(max(c, 0.0)) - 0.03;
        if (cabin < hit.x) hit = vec2(cabin, 2.0);
        // Four tail fins.
        vec3 f = p - vec3(-0.86, 0.0, 0.0);
        float fins = min(max(abs(f.z) - 0.015, max(abs(f.x + 0.3 * abs(f.y)) - 0.15, abs(f.y) - 0.38)),
                         max(abs(f.y) - 0.015, max(abs(f.x + 0.3 * abs(f.z)) - 0.15, abs(f.z) - 0.38)));
        if (fins < hit.x) hit = vec2(fins, 3.0);
        return hit;
    }

    // Stretch the small picture. Four blended reads around the spot average the four ray starts, so
    // the cloud comes out as smooth as if every ray had taken four times the steps.
    vec4 stretch(vec2 at) {
        vec2 px = 0.5 / vec2(textureSize(clouds, 0));
        return 0.25 * (texture(clouds, at + px * vec2(-1.0, -1.0)) + texture(clouds, at + px * vec2(1.0, -1.0))
                     + texture(clouds, at + px * vec2(-1.0, 1.0)) + texture(clouds, at + px * vec2(1.0, 1.0)));
    }

    void main() {
        set_colours();
        vec3 d = ray();
        float c = dot(d, sun.xyz);
        float jitter = grain();

        // Sky: horizon haze up to deep blue, and a glow around the sun with its disc on top.
        vec3 col = mix(hz_col, top_col, sqrt(clamp(d.y * 2.2, 0.0, 1.0)));
        float toward = max(c, 0.0);
        float glow = pow(toward, 16.0) * 0.12 * (1.0 + 3.0 * (1.0 - knobs.y)) + pow(toward, 256.0) * 0.9;
        col += sun_col * (glow + smoothstep(0.99935, 0.99975, c) * 3.0);

        // Below the horizon is the sea, far down: haze, then deep blue, with a path of sunlight on it.
        if (d.y < 0.0) {
            vec3 sea = mix(hz_col, top_col * vec3(0.35, 0.55, 0.6), smoothstep(0.0, 0.22, -d.y));
            vec3 up_d = vec3(d.x, -d.y, d.z);
            sea += sun_col * 0.5 * pow(max(dot(up_d, sun.xyz), 0.0), 24.0);
            col = sea;
        }

        // The airship crosses from left to right. March to its surface first.
        float along = mod(sun.w * 0.22 + 2.6, 9.0) - 4.5;
        vec3 ship = vec3(along, 0.10 + 0.08 * sin(sun.w * 0.6), 6.0 + 0.25 * along);
        float ship_t = 1e5;
        vec3 ship_col = vec3(0.0);
        float turn = 0.25;
        mat2 yaw = mat2(cos(turn), -sin(turn), sin(turn), cos(turn));
        float near = dot(ship, d);
        if (length(ship - d * near) < 1.2) {
            float t = near - 1.4;
            for (int i = 0; i < 48; i++) {
                vec3 e = d * t - ship;
                e.xz = yaw * e.xz;
                vec2 hit = airship(e);
                if (hit.x < 0.004) {
                    vec2 o = vec2(0.004, 0.0);
                    vec3 n = normalize(vec3(airship(e + o.xyy).x - airship(e - o.xyy).x,
                                            airship(e + o.yxy).x - airship(e - o.yxy).x,
                                            airship(e + o.yyx).x - airship(e - o.yyx).x));
                    vec3 l = sun.xyz;
                    l.xz = yaw * l.xz;
                    vec3 paint = vec3(0.85, 0.16, 0.12);
                    if (hit.y < 1.5 && (abs(e.x) < 0.10 || abs(e.x - 0.72) < 0.05 || abs(e.x + 0.62) < 0.04)) paint = vec3(1.0, 0.85, 0.55);
                    if (hit.y > 1.5 && hit.y < 2.5) paint = fract(e.x * 9.0) > 0.45 && abs(e.y + 0.42) < 0.04 ? vec3(2.2, 1.5, 0.6) : vec3(0.28, 0.17, 0.12);
                    ship_col = paint * (max(dot(n, l), 0.0) * sun_col * 1.7 + (0.75 + 0.35 * n.y) * mix(hz_col, vec3(1.0), 0.4));
                    ship_t = t;
                    break;
                }
                t += hit.x;
            }
        }

        vec4 cloud = stretch(uv);
        // The ship flies in the clear air in front of the clouds, so it simply covers them.
        col = ship_t < 1e4 ? ship_col : col * (1.0 - cloud.a) + cloud.rgb;

        // Squash very bright light so the sun and sunlit tops do not clip, then a square root for gamma.
        col = sqrt(clamp(col / (1.0 + 0.3 * col) * 1.3, 0.0, 1.0));
        // A little noise hides the colour banding in the sky.
        color = vec4(col + (jitter - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, knobs: float4 }

// The size of the soft picture: half of 960 x 600 each way.
let SOFT_W = 480;
let SOFT_H = 300;

var march = gfx::Pipeline { 0 };
var effect = gfx::Pipeline { 0 };
var soft = gfx::Texture { 0 };
var soft_sampler = gfx::Sampler { 0 };
var table = gfx::Texture { 0 };
var table_sampler = gfx::Sampler { 0 };
var built = false;

fn fract(x: f64) -> f64 { x - floor(x) }
fn hash(i: f64) -> f64 { fract(sin(i * 12.9898 + 4.1414) * 43758.5453) }

// Build the noise table: 32 layers, one per height, side by side. Each layer is 33 texels wide
// and 32 tall. The extra column repeats the first, so blending still works at the wrap.
// Worley: one random point in every 4 x 4 x 4 block of cells, value = closeness to the nearest point.
// The shader reads its x along the table's z, and its z along the table's x.
fn bake() -> u8[>..] {
    // The random points, three numbers for each of the 8 x 8 x 8 blocks.
    var points = [0.0; 1536];
    for b in 512 {
        points[b * 3] = hash(b + 1000.0);
        points[b * 3 + 1] = hash(b + 1500.0);
        points[b * 3 + 2] = hash(b + 1900.0);
    }
    var texels: u8[>..] = [];
    for row in 32 {
        for col in 1056 {
            let x = row;
            let y = col / 33;
            let z = (col % 33) % 32;
            var best = 99.0;
            for dz in 3 {
                for dy in 3 {
                    for dx in 3 {
                        let bx = (x / 4 + dx + 7) % 8;
                        let by = (y / 4 + dy + 7) % 8;
                        let bz = (z / 4 + dz + 7) % 8;
                        let b = ((bz * 8 + by) * 8 + bx) * 3;
                        // Point position in cells, measured from this cell, unwrapped.
                        let ex = (x / 4 + dx - 1) * 4 + points[b] * 4.0 - x;
                        let ey = (y / 4 + dy - 1) * 4 + points[b + 1] * 4.0 - y;
                        let ez = (z / 4 + dz - 1) * 4 + points[b + 2] * 4.0 - z;
                        let d = ex * ex + ey * ey + ez * ez;
                        if d < best { best = d; }
                    }
                }
            }
            let worley = 1.0 - clamp(sqrt(best) / 3.6, 0.0, 1.0);
            texels.push((worley * 255.0) as u8);
            texels.push((hash((z * 32 + y) * 32 + x) * 255.0) as u8);
            texels.push(0);
            texels.push(255);
        }
    }
    return texels;
}

export "volumetric-clouds" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        march = screen_shader(CLOUDS);
        effect = screen_shader(SKY);
        soft = gfx::texture2d(SOFT_W, SOFT_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        soft_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        table = gfx::texture2d(1056, 32);
        let texels = bake();
        gfx::update_texture(table, texels[..]);
        table_sampler = gfx::sampler(gfx::LINEAR, gfx::REPEAT);
        built = true;
    }
    let coverage = clamp(number_control("coverage", 0.4), 0.0, 1.0);
    let height = clamp(number_control("sun", 0.4), 0.0, 1.0);

    // Sun direction: height sets the angle above the horizon, the pointer swings it left and right.
    let az = if hover { (px / 160.0 - 0.5) * 1.8 } else { 0.35 };
    let el = 0.02 + height * 1.0;

    let numbers = Numbers {
        float4 { (cos(el) * sin(az)) as f32, sin(el) as f32, (cos(el) * cos(az)) as f32, time as f32 },
        float4 { coverage as f32, height as f32, if toggle("light") { 1.0 } else { 0.0 }, 0.0 },
    };

    // The clouds, on the small picture.
    var pass = gfx::PassDesc { .. };
    pass.color[0] = soft;
    gfx::begin_pass(pass);
    gfx::bind(march);
    gfx::bind_texture(gfx::FRAGMENT, 0, table, table_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();

    // Everything else, on the screen.
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, soft, soft_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
