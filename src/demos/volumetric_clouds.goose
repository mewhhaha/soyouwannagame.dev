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
    const float HORIZON = 76.0;
    const float FOCAL = 80.0;
    // The cloud slab: clouds exist only between these two heights above the camera.
    const float SLAB_LOW = 1.0;
    const float SLAB_HIGH = 3.4;
    // How many steps the view ray takes through the slab, and the light ray towards the sun.
    const int STEPS = 96;
    const int LIGHT_STEPS = 6;

    // Colours of the sun, the haze at the horizon and the sky overhead. Set in main for this sun height.
    vec3 sun_col;
    vec3 hz_col;
    vec3 top_col;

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
        float lift = knobs.x * 0.62 - 0.72;
        float big = 0.7 * table_layer(p * 0.12, 0.0).g;
        // If even the best case for the second layer of noise leaves the sky empty, stop here.
        if (big + 0.3 + lift < 0.0) return 0.0;
        return clamp((big + 0.3 * table_layer(p * 0.31 + vec2(9.0, 0.0), 0.0).g + lift) * 3.2, 0.0, 1.0);
    }

    // Height gradient: flat round bottom, fat top. h is 0 at the bottom of the slab and 1 at the top,
    // cov sets how tall a cloud grows.
    float gradient(float h, float cov) {
        return smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(cov * 0.45, cov * 0.45 + 0.5, h));
    }

    // The big shape: round Worley puffs blended with smooth noise, shaped by height and cut by coverage.
    float shape(vec3 p, float h, float cov) {
        float n = 0.8 * lookup(p * 1.6).r + 0.2 * lookup(p * 0.7 + vec3(5.0, 0.0, 3.0)).g;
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
        float t0 = SLAB_LOW / d.y;
        float t1 = min(SLAB_HIGH / d.y, t0 + 16.0);
        float dt = (t1 - t0) / float(STEPS);
        // A different start for every pixel turns the banding between steps into fine grain.
        float t = t0 + dt * (jitter * 0.9 + 0.05);
        float trans = 1.0;
        vec3 light = vec3(0.0);
        vec3 ambient = mix(hz_col, top_col, 0.5);
        // A sun near the horizon shines along the slab, so thin it out a little or everything goes black.
        float beer_k = 0.3 + 0.35 * min(1.0, sun.y * 3.0);
        float hg = 0.5 * phase(c, 0.6) + 0.5 * phase(c, -0.15);
        for (int s = 0; s < STEPS; s++) {
            vec3 p = d * t + vec3(wind, 0.0, wind * 0.55);
            float h = (p.y - SLAB_LOW) / (SLAB_HIGH - SLAB_LOW);
            // Cheap test first: skip the detail where the weather map says there is nothing.
            float cov = weather(p.xz);
            if (cov > 0.02) {
                float dens = shape(p, h, cov);
                if (dens > -0.1) {
                    // Erode the edges with two finer layers of noise.
                    float fine = lookup(p * 4.2 + vec3(2.0, 0.0, 0.0)).r;
                    float finer = lookup(p * 7.3 + vec3(0.0, 3.0, 5.0)).r;
                    dens -= ((1.0 - fine) * 0.34 + (1.0 - finer) * 0.14) * (1.0 - dens);
                    dens = clamp(dens * 6.0, 0.0, 1.0);
                    // Beer's law: the more cloud in the step, the less of the ray is left.
                    float a = 1.0 - exp(-dens * dt * 1.2);
                    float lit = 0.36;
                    float amb = 0.4;
                    if (knobs.z > 0.5) {
                        float beer = exp(-depth_to_sun(p, cov) * beer_k);
                        // Powder: thin edges facing the sun look darker.
                        float powder = 1.0 - 0.7 * exp(0.3 - dens * 6.0) * beer;
                        lit = beer * powder * (0.3 + hg * 1.3);
                        amb = 0.1 + 0.55 * h;
                    }
                    light += trans * a * (lit * sun_col * 2.3 + amb * ambient);
                    trans *= 1.0 - a;
                    if (trans < 0.03) break;
                }
            } else {
                // Empty sky: jump ahead an extra step.
                t += dt;
                s++;
            }
            t += dt;
        }
        // Distant clouds melt into the haze.
        float haze = 1.0 - exp(-t0 * 0.03);
        float seen = 1.0 - trans;
        return vec4(mix(light, hz_col * seen, haze), seen);
    }

    void main() {
        // A low sun makes everything warm: blend from the sunset colours to the daytime ones.
        float up = smoothstep(0.0, 0.6, knobs.y);
        sun_col = mix(vec3(1.0, 0.42, 0.18), vec3(1.0, 0.97, 0.9), up);
        hz_col = mix(vec3(1.0, 0.55, 0.38), vec3(0.72, 0.82, 0.95), up);
        top_col = mix(vec3(0.1, 0.15, 0.38), vec3(0.16, 0.38, 0.85), up);

        vec2 p = uv * vec2(160.0, 100.0);
        // The ray through this pixel.
        vec3 d = normalize(vec3(p.x - 80.0, HORIZON - p.y, FOCAL));
        float c = dot(d, sun.xyz);
        // A random number for this pixel, to jitter the ray starts.
        vec2 q = fract(gl_FragCoord.xy * vec2(0.1031, 0.1030));
        q += dot(q, q.yx + 33.33);
        float jitter = fract((q.x + q.y) * q.x);

        // Sky: horizon haze up to deep blue, and a glow around the sun with its disc on top.
        vec3 col = mix(hz_col, top_col, sqrt(clamp(d.y * 2.2, 0.0, 1.0)));
        float toward = max(c, 0.0);
        float glow = pow(toward, 16.0) * 0.12 * (1.0 + 3.0 * (1.0 - knobs.y)) + pow(toward, 256.0) * 0.9;
        col += sun_col * (glow + smoothstep(0.99935, 0.99975, c) * 3.0);

        if (d.y > 0.0) {
            vec4 cloud = march(d, jitter);
            col = col * (1.0 - cloud.a) + cloud.rgb;
        } else {
            // Flat ground below the horizon: hazy in the distance, dark close up.
            col = mix(hz_col * vec3(0.6, 0.55, 0.55), vec3(0.03, 0.045, 0.06), smoothstep(0.0, 0.2, -d.y));
        }

        // The land: a thin dark strip of rolling hills at the bottom, tinted by the horizon colour.
        float edge = p.y - (91.0 + sin(p.x * 0.05 + 1.0) * 2.5 + sin(p.x * 0.13 + 4.0) * 1.6 + sin(p.x * 0.31) * 0.7);
        vec3 hill = mix(vec3(0.05, 0.05, 0.06) + hz_col * vec3(0.07, 0.07, 0.08), vec3(0.01, 0.015, 0.02), clamp(edge / 9.0, 0.0, 1.0));
        col = mix(col, hill, smoothstep(-0.1, 0.1, edge));

        // Squash very bright light so the sun and sunlit tops do not clip, then a square root for gamma.
        col = sqrt(clamp(col / (1.0 + 0.3 * col) * 1.3, 0.0, 1.0));
        // A little noise hides the colour banding in the sky.
        color = vec4(col + (jitter - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, knobs: float4 }

var effect = gfx::Pipeline { 0 };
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
        effect = screen_shader(CLOUDS);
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

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, table, table_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { (cos(el) * sin(az)) as f32, sin(el) as f32, (cos(el) * cos(az)) as f32, time as f32 },
        float4 { coverage as f32, height as f32, if toggle("light") { 1.0 } else { 0.0 }, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
