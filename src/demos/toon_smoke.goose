namespace toon_smoke_lesson;
import stage;
import sideview;
import std;
import math;
import vec;
import gfx;

// A cartoon explosion. The smoke is not a particle system of soft sprites. It is a handful of
// big, flat puffs. Each puff pops out quickly, turns as it drifts up, then shrinks away to
// nothing. Each one is drawn with two hard tones, a dark outline and one curl inside, and it
// is hot yellow at first and goes pale grey as it ages. This is how you build the look.
// The soft version below is drawn from the same puffs, for comparison.
// The island is built from small models. The smoke is one fragment shader on top of that picture:
// the graphics card runs main() below once per pixel.

let BLAST = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D island;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, number of puffs, soft smoke on, where the barrel stands
    };

    const float PERIOD = 4.0;   // seconds between explosions
    const float TAU = 6.2831853;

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
    // Edges are smoothed over one pixel (a pixel is about 0.0025 here).
    float cover(float d) {
        return 1.0 - smoothstep(-0.0012, 0.0012, d);
    }
    vec2 turn(vec2 v, float a) {
        return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
    }

    // Distance to the outline of a puff, in units where the puff has radius 1: a ring of
    // round lobes round a middle ball. Where lobes meet there are sharp notches, like a cartoon cloud.
    float puff_shape(vec2 u, float spin) {
        float d = length(u) - 0.66;
        for (int j = 0; j < 5; j++) {
            float a = spin + float(j) * TAU / 5.0;
            d = min(d, length(u - 0.52 * vec2(cos(a), sin(a))) - 0.5);
        }
        return d;
    }

    // One curl, an open spiral, drawn inside the puff in the puff's own turning space.
    float curl(vec2 u) {
        vec2 c = u - vec2(0.2, -0.08);
        float rho = length(c);
        float ang = atan(c.y, c.x) + 3.14159;
        float best = 1.0;
        for (int k = 0; k < 2; k++) {
            float want = 0.06 + 0.07 * (ang + TAU * float(k));
            best = min(best, abs(rho - want));
        }
        // Do not draw the outermost bit of the spiral, so it ends before it touches the edge.
        return rho > 0.05 && rho < 0.4 ? best - 0.026 : 1.0;
    }

    void main() {
        float time = frame.x;
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        bool soft = frame.z > 0.5;

        vec3 col = texture(island, uv).rgb;

        // Each explosion is picked by number, so the same time always gives the same picture.
        float cycle = floor(time / PERIOD);
        float age = time - cycle * PERIOD;
        vec2 origin = vec2(frame.w, -0.2);

        // The puffs, back to front.
        int count = int(frame.y);
        for (int i = 0; i < 16; i++) {
            if (i >= count) break;
            float fi = float(i);
            float h1 = hash(vec2(cycle, fi + 30.0));
            float h2 = hash(vec2(cycle, fi + 50.0));
            float h3 = hash(vec2(cycle, fi + 70.0));
            // Life of this puff, 0 to 1.
            float delay = 0.29 + 0.025 * fi;
            float life = 2.0 + 0.9 * h1;
            float ph = (age - delay) / life;
            if (ph <= 0.0 || ph >= 1.0) continue;

            // Fan out over the upper half, fast at first. Then it keeps rising.
            float dir = 0.25 + 2.64 * fract(fi * 0.618 + 0.3 * hash(vec2(cycle, 5.0)));
            float out_speed = 0.14 + 0.3 * h3;
            // The first puff is the fireball: big, and it stays low.
            if (i == 0) { dir = 1.57; out_speed = 0.05; }
            vec2 centre = origin + vec2(cos(dir) * 1.2, sin(dir) * 0.8) * out_speed * (1.0 - pow(1.0 - ph, 3.0))
                + vec2(0.0, 0.09 * ph + 0.02);
            // Pop out quickly, hold, then shrink to nothing.
            float pop = 1.0 - pow(1.0 - min(ph * 4.0, 1.0), 3.0);
            float melt = 1.0 - smoothstep(0.55, 1.0, ph);
            float r = (i == 0 ? 0.2 : 0.085 + 0.07 * h2) * pop * melt;
            float spin = (h1 - 0.5) * 6.0 + ph * (h3 > 0.5 ? 2.4 : -2.4);

            vec2 q = (p - centre) / max(r, 0.0001);
            if (length(q) > 1.3) continue;
            vec2 u = turn(q, -spin);
            // Hot yellow when young, pale grey when old.
            float cool = smoothstep(0.2, 0.85, ph);
            if (soft) {
                // Soft smoke: a blurry blob eaten away by noise, shaded with a smooth gradient.
                float n = noise(q * 2.6 + fi * 7.0 + time * 0.3) * 0.7 + noise(q * 5.5 + fi) * 0.3;
                float dens = smoothstep(1.05, 0.15, length(q) + 0.55 * (n - 0.5));
                float lightness = clamp(0.5 + 0.35 * dot(q, vec2(-0.5, 0.8)) + 0.25 * (n - 0.5), 0.0, 1.0);
                vec3 grey = mix(vec3(0.3, 0.3, 0.33), vec3(0.78, 0.78, 0.8), lightness);
                vec3 fire = mix(vec3(0.9, 0.35, 0.1), vec3(1.0, 0.8, 0.35), lightness);
                vec3 smoke = mix(fire, grey, cool);
                col = mix(col, smoke, dens * 0.75 * (1.0 - smoothstep(0.7, 1.0, ph)));
                continue;
            }
            vec3 lit = mix(vec3(1.0, 0.86, 0.38), vec3(0.97, 0.95, 0.92), cool);
            vec3 shade = mix(vec3(0.95, 0.5, 0.18), vec3(0.62, 0.6, 0.76), cool);
            vec3 ink = vec3(0.2, 0.15, 0.27);
            float d = puff_shape(u, 0.4) * r;
            float inside = cover(d);
            if (inside > 0.0) {
                // Two tones: the side facing away from the light is the darker one. The
                // light does not turn with the puff, so the puff turns under it.
                bool dark = length(q - vec2(-0.3, 0.35)) > 0.95;
                vec3 body = dark ? shade : lit;
                // The curl and the outline, in the same ink.
                float stroke = curl(u) * r;
                body = mix(body, ink, cover(stroke) * 0.9);
                float edge = cover(d + 0.007);
                body = mix(ink, body, edge);
                col = mix(col, body, inside);
            }
        }
        // A white flash as it goes off.
        float flash = 1.0 - smoothstep(0.0, 0.18, age - 0.3);
        if (age > 0.3) col = mix(col, vec3(1.0, 0.97, 0.85), flash * 0.55 * (1.0 - smoothstep(0.0, 0.5, length(p - origin - vec2(0.0, 0.1)))));
        col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { frame: float4 }

var effect = gfx::Pipeline { 0 };
var picture = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

// ---- The island, and the pirate who keeps doing this ----

let PERIOD = 4.0;
let BANG = 0.3;      // seconds into each round when the barrel goes off
let SAND = 30.0;

fn barrel_x(round: f64) -> f64 { return 84 + 26 * (scenic_seed(round * 7 + 3) - 0.35); }

fn palm(x: f64, y: f64, size: f64, t: f64) {
    push3(x, y, SAND - 1, 0, 0, 0, size);
    for k in 6 { shape3(DRUM, k * k * 0.22, 0, 3 + k * 5, 3.4 - k * 0.2, 3.4 - k * 0.2, 5.6, if k % 2 == 0 { "#c88a4a" } else { "#b07438" }, 0, 0, 0, 0.09 * k); }
    push3(6.4, 0, 32, 0, 0, 0.05 * sin(t * 1.5 + x));
    for k in 7 {
        push3(0, 0, 0, k * 0.898);
        shape3(BALL, 7, 0, 0.6, 15, 4.4, 1.6, "#35c86a", 0, 0, 0, 0.35);
        shape3(BALL, 14, 0, -3.6, 7, 3.4, 1.5, "#28b060", 0, 0, 0, 0.95);
        pop3();
    }
    for k in 3 { shape3(BALL, 1.6 * cos(k * 2.1), 1.6 * sin(k * 2.1), -1.6, 3, 3, 3, "#8a5030"); }
    pop3();
    pop3();
}

fn barrel(x: f64, z: f64, t: f64, blink: bool) {
    push3(x, 0, z);
    let red = if blink { "#ffffff" } else { "#ff4a4a" };
    shape3(DRUM, 0, 0, 6, 12, 12, 12, red);
    for k in 3 { shape3(DRUM, 0, 0, 1.6 + k * 4.4, 13, 13, 1.4, "#ffd23c", METAL); }
    shape3(ROUND, 0, 5.8, 6, 8, 1.6, 3.6, "#fff6e0");
    for k in 3 { shape3(ROUND, k * 2.2 - 2.2, 6.8, 6, 1.3, 0.4, 2.2, "#3a1c4c"); }
    rod3(0, 0, 12, 1.6, 0, 14.6, 0.4, "#fff0d0");
    pop3();
}

// A pig in a pirate hat. It pushes the plunger, and always stands a little too close.
fn pirate(age: f64, t: f64) {
    let after = age - BANG;
    let sooty = after > 0 && after < 2.3;
    let skin = if sooty { "#5a4a68" } else { "#ff9fb8" };
    let coat = if sooty { "#463a5c" } else { "#4a6cff" };
    // Down with the plunger, then knocked up into the air.
    let press = if age < BANG { ease_in_out(age / BANG) } else { 1 - clamp((after - 2.2) / 0.5, 0.0, 1.0) };
    let hop = if after > 0 && after < 0.5 { 13 * sin(PI * after / 0.5) } else { 0.0 };
    let lean = if after > 0 && after < 0.5 { -0.35 * sin(PI * after / 0.5) } else { 0.0 };
    // The box with the plunger.
    shape3(ROUND, 36, 0, SAND + 3.4, 8, 7, 7, "#b8743c");
    shape3(BLOCK, 36, 3.6, SAND + 3.4, 5, 0.6, 3, "#ffd23c");
    let grip = SAND + 13 - 4.6 * press;
    rod3(36, 0, SAND + 6, 36, 0, grip, 0.7, "#8a94c8", METAL);
    rod3(32.6, 0, grip, 39.4, 0, grip, 1, "#ff4a6e");

    push3(24, 0, SAND + hop, 0.35, 0, lean, 1.25);
    for k in 2 { shape3(ROUND, k * 4 - 1.6, k * 2 - 1.0, 1, 4, 4, 2.4, "#3a2456"); }
    shape3(BALL, 0, 0, 6.4, 11, 9.6, 10.4, coat);
    shape3(DRUM, 0, 0, 4.4, 10.8, 9.8, 1.6, "#3a2456");
    shape3(ROUND, 1.8, 4.6, 4.4, 2.6, 0.8, 2.2, "#ffd23c", METAL);
    push3(0.8, 0, 14.6 - press, 0, 0, if sooty { 0.1 * sin(t * 10) } else { 0.0 });
    shape3(BALL, 0, 0, 0, 11, 10, 9.6, skin);
    shape3(DRUM, 3.6, 2.8, -0.8, 4.6, 3.6, 2, if sooty { "#6c5a7c" } else { "#ff7a9c" }, 0, -0.6, PI / 2);
    for k in 2 {
        let ex = k * 4.4 - 0.6;
        let ey = 4.4 - k * 0.7;
        if sooty {
            shape3(BALL, ex, ey, 1.8, 2.6, 1.6, 3.2, "#ffffff", NEON);
            shape3(BALL, ex, ey + 0.9, 1.8, 0.9, 0.8, 1.1, "#241448");
        } else {
            shape3(BALL, ex, ey, 1.6, 1.5, 1.2, 2.4, "#241448");
        }
        shape3(CONE, k * 7.6 - 3.8, 0.4, 3.6, 3, 2, 3.4, skin, 0, 0, 0, k * 1.2 - 0.6);
    }
    // The hat.
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, s * 4, 1.6, 6, 10, 5, 4.4, "#3a2a7c", 0, 0, 0, s * -0.5);
        shape3(BALL, s * 4, 2, 7.2, 10, 4.6, 1.2, "#ffd23c", 0, 0, 0, s * -0.5);
    }
    shape3(BALL, 0, 0, 6.4, 8.4, 7, 7, "#3a2a7c");
    // A skull, and an eyepatch.
    shape3(BALL, 0.4, 4.4, 6.4, 3, 1.4, 2.8, "#ffffff");
    for k in 2 { shape3(BALL, k * 1.2 - 0.2, 5.2, 6.5, 0.8, 0.5, 0.9, "#241448"); }
    shape3(DRUM, -0.8, 4.7, 1.8, 3.8, 3.8, 0.8, "#241448", 0, 0, PI / 2);
    if sooty { for k in 3 { shape3(BALL, k * 2.0 - 2, 0, 11 + (after * 6 + k * 1.3) % 6, 2.2, 2, 2.2, "#b8b0cc"); } }
    pop3();
    // Arms on the grip.
    if hop == 0 {
        for k in 2 { rod3(2, 3 - k * 6, 9, 8.2, 1.6 - k * 3.2, (grip - SAND) / 1.25, 1.3, coat); }
    } else {
        for k in 2 { rod3(0, 3 - k * 6, 9, k * 10 - 5, 3 - k * 6, 16, 1.3, coat); }
    }
    pop3();
}

fn island(time: f64) {
    let round = floor(time / PERIOD);
    let age = time - round * PERIOD;
    let after = age - BANG;
    side3(time, 0.2, "#2f9cff", "#c8f0ff");
    shape3(BLOCK, 80, -110, SAND - 6, 420, 170, 6, "#2cc4e0", WAVES);
    // Far islands and clouds.
    for i in 4 {
        let x = [6.0, 58, 112, 156][i];
        let s = [1.2, 0.7, 0.9, 1.4][i];
        shape3(BALL, x, -120, SAND + 2, 52 * s, 26, 34 * s, ["#4fd08a", "#7adf9c", "#62d890", "#44c480"][i]);
        shape3(BALL, x + 12 * s, -112, SAND, 34 * s, 20, 20 * s, "#8ae8a0");
    }
    for i in 5 {
        let x = (((i * 47.0 + time * 1.5) % 230.0) + 230.0) % 230.0 - 35;
        for k in 3 { shape3(BALL, x + k * 8 - 8, -130 + k, 88 - (i % 3) * 7 + (k % 2) * 3, 16, 9, 9 + (k % 2) * 3, "#ffffff"); }
    }
    // The beach.
    shape3(BALL, 80, -14, SAND - 22, 230, 70, 48, "#ffe08a");
    shape3(BLOCK, 80, 6, SAND - 17, 260, 34, 34, "#ffd67a");
    for i in 12 { shape3(ROCK, i * 15.0 - 4, 23, SAND - 4 - (i % 3) * 5, 4 + i % 3, 2, 2.6, if i % 2 == 0 { "#ffb85a" } else { "#fff0c0" }, 0, i); }
    palm(8, -20, 1.2, time);
    palm(134, -24, 1.35, time);
    // Crates and a treasure chest.
    for i in 3 {
        let x = [140.0, 151, 145][i];
        let z = [6.0, 6, 17][i];
        // They jump when the barrel goes off.
        let up = if after > 0 && after < 0.4 { (2 + i) * sin(PI * after / 0.4) } else { 0.0 };
        shape3(ROUND, x, -4, SAND + z + up, 10.6, 10.6, 11, ["#d8904a", "#c87e3e", "#e8a058"][i], 0, 0.1 * i);
        for k in 2 { shape3(BLOCK, x, 1.6, SAND + z + up + k * 7 - 3.5, 10.8, 0.8, 1.6, "#8a5030", 0, 0.1 * i); }
    }
    let x = barrel_x(round);
    // The fuse, with a spark running along it.
    if age < BANG {
        rod3(40, 0, SAND + 1, x - 6, 0, SAND + 1, 0.5, "#fff0d0");
        shape3(GEM, mix_value(40, x - 4, age / BANG), 1, SAND + 2, 5, 4, 5, "#fff27a", NEON, time * 9, 0, time * 7);
        barrel(x, SAND, time, sin(age * 70) > 0.3);
    } else {
        shape3(BALL, x, 0, SAND + 0.2, 26, 16, 0.8, "#9a7a5c");
        // Bits of barrel.
        for i in 9 {
            let h = scenic_seed(round * 11 + i);
            let u = after * (0.9 + 0.4 * h);
            let z = SAND + 6 + (62 + 40 * scenic_seed(round * 5 + i + 60)) * u - 90 * u * u;
            if z < SAND - 2 { continue; }
            shape3(if i % 3 == 0 { DRUM } else { BLOCK }, x + (h - 0.5) * 120 * u, 8, z, 6, 1.6, 2.6, if i % 3 == 0 { "#ffd23c" } else { "#ff4a4a" }, 0, 0, u * 9, u * (5 + 9 * h));
        }
    }
    // The next barrel comes down on a parachute.
    if age > 2.5 {
        let u = clamp((age - 2.5) / 1.2, 0.0, 1.0);
        let next = barrel_x(round + 1);
        let z = SAND + 80 * (1 - u) * (1 - u * 0.4);
        barrel(next, z, time, false);
        if u < 1 {
            for k in 2 { rod3(next, 0, z + 12, next + k * 18 - 9, 0, z + 27, 0.3, "#ffffff"); }
            shape3(BALL, next, 0, z + 30, 26, 18, 12, "#ff7ab0");
            for k in 2 { shape3(BALL, next + k * 13 - 6.5, 1.2, z + 29.6, 6, 18, 11, "#ffffff"); }
        }
    }
    pirate(age, time);
    finish_side3();
}

export "toon-smoke" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BLAST);
        picture = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    // Draw the island off screen, and hand it to the smoke shader as a texture.
    buffer_start(960, 600, 6);
    island(time);
    buffer_end();
    gpu_upload_buffer(picture.id);

    gfx::begin_screen(float4 { 0.12, 0.34, 0.56, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, picture, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, floor(number_control("puffs", 8) + 0.5) as f32, if toggle("soft") { 1.0 } else { 0.0 }, ((barrel_x(floor(time / PERIOD)) - 80) / 100) as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
