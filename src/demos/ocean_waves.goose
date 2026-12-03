namespace ocean_waves_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A sea of six moving waves, drawn by fragment shaders: small programs the graphics card runs once
// for every pixel. The sea layer shoots a ray from the camera through each pixel, marches it out over
// the water until it dips under the surface, then colours that spot: body colour, sky reflection, foam,
// sun glint. It also writes how far away that water is into the depth buffer.
// The boat is a second layer on top; the depth test hides it behind any nearer wave.
// The CPU keeps the wave table and runs the very same formula to float the boat.

let SEA = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scene;       // waves in use, time, wind
        vec4 wave_a[6];   // per wave: wave number, height, phase right now, sideways pull
        vec4 wave_b[6];   // per wave: direction x, direction y
    };
    // Stage units: 160 by 100, and the camera looks along +y. Colours run from 0 to 255.
    const float HORIZON = 32.0, FOCAL = 80.0, CAM_H = 9.0, FAR = 360.0;
    const vec2 SUN = vec2(112.0, 29.0);  // where the sun is drawn, and which way it lies from the camera
    const vec3 SUN_DIR = normalize(vec3(0.4, 1.0, 0.04));
    vec3 sky(float t) {  // sky colour from the horizon (t = 0) up to the zenith (t = 1)
        float u = sqrt(clamp(t, 0.0, 1.0));
        vec3 low = vec3(255.0, 178.0, 132.0), mid = vec3(176.0, 118.0, 170.0), top = vec3(58.0, 72.0, 150.0);
        return u < 0.4 ? mix(low, mid, u / 0.4) : mix(mid, top, (u - 0.4) / 0.6);
    }
    float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
    float noise(vec2 p) {  // smooth random numbers between grid points
        vec2 i = floor(p), f = smoothstep(0.0, 1.0, fract(p));
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
    }
    vec3 sky_at(vec2 p) {  // dusk sky: a gradient, a low sun with a glow, and three drifting clouds
        float sd = length(vec2(p.x - SUN.x, (p.y - SUN.y) * 1.3));
        vec3 col = mix(sky((HORIZON - p.y) / 30.0), vec3(255.0, 214.0, 150.0), 0.55 / (1.0 + sd * sd / 90.0));
        col = mix(col, vec3(255.0, 244.0, 205.0), 1.0 - smoothstep(4.6, 6.0, sd));
        for (int c = 0; c < 3; c++) {  // a flat ellipse (centre x, centre y, radius x, radius y), lit pink underneath
            vec4 cl = c == 0 ? vec4(20.0, 14.0, 26.0, 3.2) : c == 1 ? vec4(70.0, 24.0, 20.0, 2.2) : vec4(135.0, 9.0, 22.0, 2.6);
            float ex = (p.x - (mod(cl.x + scene.y * (c == 0 ? 1.6 : c == 1 ? 1.0 : 2.2) + 40.0, 240.0) - 40.0)) / cl.z, ey = (p.y - cl.y) / cl.w;
            vec3 under = mix(vec3(255.0, 176.0, 160.0), vec3(214.0, 110.0, 150.0), clamp(0.5 + ey * 0.5, 0.0, 1.0));
            col = mix(col, under, smoothstep(0.0, 0.5, 1.0 - ex * ex - ey * ey) * 0.85);
        }
        return col;
    }
    float phase(int i, vec2 p) { return wave_a[i].x * dot(wave_b[i].xy, p) + wave_a[i].z; }  // where wave i is in its cycle at p
    float height(int i, float z) { return wave_a[i].y * (1.0 - smoothstep(90.0, 180.0, z * wave_a[i].x)); }  // far ripples fade out
    struct Sea { float h, squeeze; vec3 n; };  // height, how squeezed together the surface is (1 = not at all), normal
    // The whole ocean is this one formula of position (time is already inside each wave's phase). The CPU runs it too, to float the boat.
    Sea sea(vec2 p) {
        int count = int(scene.x + 0.5);
        vec2 pull = vec2(0.0), slope = vec2(0.0);
        vec3 tight = vec3(0.0);  // how much the waves squeeze the surface along x, across, and along y
        float h = 0.0;
        // Where did this spot start out? Slide back against the sideways pull.
        for (int i = 0; i < 6 && i < count; i++) pull += wave_b[i].xy * wave_a[i].w * height(i, p.y) * cos(phase(i, p));
        for (int i = 0; i < 6 && i < count; i++) {
            float a = height(i, p.y), k = wave_a[i].x, s = sin(phase(i, p - pull));
            vec2 d = wave_b[i].xy;
            h += a * s;
            slope += a * k * cos(phase(i, p - pull)) * d;
            tight += wave_a[i].w * a * k * s * vec3(d.x * d.x, d.x * d.y, d.y * d.y);
        }
        // Tilt the normal by the slope, and by the squeeze, which steepens the faces beside each crest.
        vec3 n = vec3(-tight.y * slope.y - slope.x * (1.0 - tight.z), -tight.y * slope.x - slope.y * (1.0 - tight.x), (1.0 - tight.x) * (1.0 - tight.z) - tight.y * tight.y);
        return Sea(h, n.z, normalize(n));
    }
    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        vec3 haze = sky(0.0), col = haze;
        float depth = 1.0;  // how far away the water under this pixel is, as a share of FAR; sky and haze are 1
        // Below the horizon, shoot a ray from the camera through this pixel. At distance z it is CAM_H - down * z high.
        float down = (p.y - HORIZON) / FOCAL, side = (p.x - 80.0) / FOCAL;
        if (down <= 0.0) col = sky_at(p);
        float tallest = 0.0;  // no wave is taller than all of them added up, so the ray can only touch the sea in a thin band
        for (int i = 0; i < 6 && i < int(scene.x + 0.5); i++) tallest += wave_a[i].y;
        float z = max(2.5, (CAM_H - tallest) / down), z_end = min(FAR, (CAM_H + tallest) / down), before = z, hit = -1.0;
        for (int n = 0; n < 400 && down > 0.0 && z < z_end; n++) {  // march until the ray dips under the water
            if (CAM_H - down * z < sea(vec2(side * z, z)).h) {
                float lo = before, hi = z;
                for (int j = 0; j < 7; j++) {  // then home in on the crossing
                    float mid = 0.5 * (lo + hi);
                    if (CAM_H - down * mid < sea(vec2(side * mid, mid)).h) hi = mid; else lo = mid;
                }
                hit = 0.5 * (lo + hi);
                break;
            }
            before = z;
            z += 0.12 + 0.02 * z;
        }
        if (hit > 0.0) {
            depth = hit / FAR;
            vec2 wp = vec2(side * hit, hit);
            Sea s = sea(wp);
            vec3 d = normalize(vec3(wp, s.h - CAM_H)), mirror = reflect(d, s.n);  // the view ray, and the same ray mirrored off the water
            float fres = 0.03 + 0.97 * pow(1.0 - clamp(-dot(d, s.n), 0.0, 1.0), 4.0);  // looking along the surface it reflects the sky
            // Body colour: dark in the troughs, lighter and greener on crests, most where the crest is thin. Faces tipped away from the sun fall into shadow.
            float hn = clamp(0.5 + s.h / (4.6 * max(scene.z, 0.4)) + 0.8 * (1.0 - s.squeeze), 0.0, 1.0), lit = clamp(dot(s.n, SUN_DIR), 0.0, 1.0);
            vec3 water = (mix(vec3(14.0, 60.0, 92.0), vec3(56.0, 168.0, 156.0), hn) + hn * lit * vec3(18.0, 24.0, 10.0)) * clamp(1.0 + s.n.y * 1.2, 0.6, 1.15);
            water = mix(water, sky(mirror.z / 0.4), fres);
            // Foam where the surface is squeezed together, in random patches.
            float foam = clamp(clamp((0.75 - s.squeeze) / 0.3, 0.0, 1.0) * (0.4 + 0.6 * noise(wp * 1.3) + 0.4 * noise(wp * 3.1)), 0.0, 1.0);
            water = mix(water, vec3(238.0, 246.0, 250.0) * (0.78 + 0.22 * lit), foam);
            float glint = clamp((dot(mirror, SUN_DIR) - 0.9935) / 0.0065, 0.0, 1.0);  // sun glint: the mirrored ray points at the sun
            col = mix(water + vec3(255.0, 226.0, 160.0) * glint * glint * (1.0 - foam), haze, smoothstep(30.0, 330.0, hit));  // far water melts into haze
        }
        gl_FragDepth = depth;  // the boat layer reads this to know which water is in front of it
        color = vec4(col / 255.0, 1.0);
    }
    """);

let BOAT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 boat_at;  // centre x and y on the stage, tilt, scale (scale = 80 / how far away the boat is)
    };
    // The boat is a second layer on top of the water, drawn at its own distance. The graphics card's
    // depth test hides it wherever the sea layer found water that is nearer than the boat.
    vec4 boat(vec2 q) {  // little sailing boat: u runs along the hull, v is up, in world units; w = 1 where there is boat
        float u = (q.x * cos(boat_at.z) + q.y * sin(boat_at.z)) / boat_at.w, v = (q.y * cos(boat_at.z) - q.x * sin(boat_at.z)) / boat_at.w;
        float f = u / 4.5, top = 0.8 + f * f + 0.35 * max(f, 0.0), bot = -1.6 * (1.0 - f * f);
        vec4 b = vec4(0.0);
        // Planks, a pale rail on top and a dark stripe under it.
        if (abs(f) < 1.0 && v < top && v > bot) b = vec4(v > top - 0.3 ? vec3(214.0, 168.0, 112.0) : v > top - 0.75 ? vec3(168.0, 44.0, 52.0) : v < bot * 0.45 ? vec3(82.0, 50.0, 40.0) : vec3(122.0, 76.0, 52.0), 1.0);
        if (u > -1.5 && u < -1.0 && v > 0.5 && v < 8.6) b = vec4(96.0, 62.0, 44.0, 1.0);  // mast
        // Mainsail behind the mast, jib in front of it, a little pennant at the masthead.
        if (u > -6.5 && u < -1.2 && v > 1.2 && v < 2.0 + (u + 6.5) / 5.3 * 6.4) b = vec4(vec3(240.0, 222.0, 204.0) * (0.7 + 0.25 * (u + 6.5) / 5.3), 1.0);
        if (u > -0.8 && u < 4.2 && v > 1.2 && v < 7.6 - (u + 0.8) / 5.0 * 6.0) b = vec4(vec3(250.0, 236.0, 212.0) * (0.9 - 0.15 * (u + 0.8) / 5.0), 1.0);
        if (u > -1.5 && u < -0.1 && v > 8.0 && v < 8.6 - (u + 1.5) * 0.35) b = vec4(232.0, 70.0, 70.0, 1.0);
        return b;
    }
    void main() {
        vec2 p = uv * vec2(160.0, 100.0), pixel = fwidth(uv * vec2(160.0, 100.0));
        vec2 q = vec2(p.x - boat_at.x, boat_at.y - p.y);
        vec4 sum = vec4(0.0);
        gl_FragDepth = 80.0 / boat_at.w / 360.0;
        // Four taps per pixel keep its edges smooth.
        for (int t = 0; t < 4 && abs(q.x) < 20.0 && abs(q.y) < 22.0; t++) {
            vec4 b = boat(q + vec2(t == 0 ? -0.375 : t == 1 ? 0.125 : t == 2 ? 0.375 : -0.125, t == 0 ? 0.125 : t == 1 ? 0.375 : t == 2 ? -0.125 : -0.375) * pixel);
            sum += vec4(b.rgb * b.a, b.a);
        }
        color = sum.a > 0.0 ? vec4(sum.rgb / sum.a / 255.0, sum.a / 4.0) : vec4(0.0);
    }
    """);

struct SeaNumbers {
    scene: float4,  // waves in use, time, wind
    wave_a: float4[6],
    wave_b: float4[6],
}
struct BoatNumbers { boat_at: float4 }

// Six waves, biggest first. Each has its own wavelength, height, direction and speed.
let WAVES = 6;
var wave_k: f64[6] = [0.0; 6]; // wave number: 2 pi / wavelength
var wave_a: f64[6] = [0.0; 6]; // height
var wave_p: f64[6] = [0.0; 6]; // phase right now: where in its cycle the wave is at this moment
var wave_q: f64[6] = [0.0; 6]; // sideways pull, as a fraction of the height (0 = plain sine)
var wave_dx: f64[6] = [0.0; 6];
var wave_dy: f64[6] = [0.0; 6];
var wave_count = 6;

let HORIZON = 32.0;
let FOCAL = 80.0;
let CAM_H = 9.0;

// Lay out the waves for this moment. Wavelengths halve step by step, and speed follows from
// wavelength: long swells travel faster than short ripples (deep water: speed = sqrt(g / k)).
// Time lives only in the phase, which turns at that speed.
fn setup_waves(time: f64, wind: f64, steer: f64, count: i64, gerstner: bool) {
    let length = [30.0, 20.0, 13.5, 8.5, 5.5, 3.6];
    let height = [0.95, 0.55, 0.32, 0.17, 0.09, 0.05];
    let turn = [0.0, 0.45, -0.55, 0.9, -1.0, 0.35];
    let phase = [0.0, 2.1, 4.0, 1.3, 5.2, 3.3];
    var total = 0.0;
    for i in WAVES {
        wave_k[i] = 6.2831853 / length[i];
        wave_a[i] = height[i] * wind * 1.15;
        let ang = steer + turn[i] * 0.5;
        wave_dx[i] = sin(ang);
        wave_dy[i] = 0 - cos(ang);
        wave_p[i] = (phase[i] - sqrt(5.0 * wave_k[i]) * time) % 6.2831853;
        if i < count { total = total + wave_a[i] * wave_k[i]; }
    }
    // Gerstner: pull points towards the crest, as hard as we can without the surface folding over.
    let q = if gerstner { min(1.0, 0.95 / max(total, 0.01)) } else { 0.0 };
    for i in WAVES { wave_q[i] = q; }
    wave_count = count;
}

// The whole ocean is this one formula of position. The shader runs it for every pixel;
// here the CPU asks it one question at a time: how high is the water at this spot?
fn sea_height(x: f64, y: f64) -> f64 {
    // Where did this spot start out? Slide back against the sideways pull.
    var rx = x;
    var ry = y;
    for i in wave_count {
        let ph = wave_k[i] * (wave_dx[i] * x + wave_dy[i] * y) + wave_p[i];
        let pull = wave_q[i] * wave_a[i] * cos(ph);
        rx = rx - pull * wave_dx[i];
        ry = ry - pull * wave_dy[i];
    }
    var h = 0.0;
    for i in wave_count {
        h = h + wave_a[i] * sin(wave_k[i] * (wave_dx[i] * rx + wave_dy[i] * ry) + wave_p[i]);
    }
    return h;
}

var sea_layer = gfx::Pipeline { 0 };
var boat_layer = gfx::Pipeline { 0 };
var built = false;

export "ocean-waves" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        // The sea writes colour and depth everywhere. The boat blends over it where it is nearer.
        sea_layer = gfx::pipeline(SCREEN_VS, SEA, gfx::PipelineDesc { depth_test: true, depth_write: true, depth_compare: gfx::COMPARE_ALWAYS, .. });
        boat_layer = gfx::pipeline(SCREEN_VS, BOAT, gfx::PipelineDesc { depth_test: true, depth_compare: gfx::COMPARE_LESS, blend: gfx::BLEND_ALPHA, .. });
        if sea_layer.id == 0 || boat_layer.id == 0 { gpu_complain(); }
        built = true;
    }
    let wind = number_control("wind", 1);
    let count = number_control("waves", 6) as i64;
    let gerstner = toggle("sharpen");
    // The pointer turns the wind: waves arrive from the side it points to.
    let steer = if hover { (px - 80) / 80 * 0.6 } else { sin(time * 0.15) * 0.12 };
    setup_waves(time, wind, steer, count, gerstner);

    // The boat floats at a fixed spot in front of the camera. Ask the same ocean formula
    // for the water under the bow, the stern and the middle of the hull.
    let boat_x = -5.0;
    let boat_z = 24.0;
    let half = 4.5;
    let h_bow = sea_height(boat_x + half, boat_z);
    let h_stern = sea_height(boat_x - half, boat_z);
    let h_mid = (sea_height(boat_x, boat_z) + h_bow + h_stern) / 3;
    let tilt = atan2(h_bow - h_stern, 2 * half);
    let scale = FOCAL / boat_z;

    var a = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    var b = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    for i in WAVES {
        a[i] = float4 { wave_k[i] as f32, wave_a[i] as f32, wave_p[i] as f32, wave_q[i] as f32 };
        b[i] = float4 { wave_dx[i] as f32, wave_dy[i] as f32, 0.0, 0.0 };
    }
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(sea_layer);
    gfx::uniforms(gfx::FRAGMENT, 0, SeaNumbers { float4 { count as f32, time as f32, wind as f32, 0.0 }, a, b });
    gfx::draw(3);
    gfx::bind(boat_layer);
    gfx::uniforms(gfx::FRAGMENT, 0, BoatNumbers {
        float4 { (80.0 + boat_x * scale) as f32, (HORIZON + (CAM_H - h_mid) * scale) as f32, tilt as f32, scale as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
