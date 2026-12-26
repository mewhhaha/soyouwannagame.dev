namespace ocean_waves_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A sea of six moving waves, drawn by fragment shaders: small programs the graphics card runs once
// for every pixel. The sea layer shoots a ray from the camera through each pixel, marches it out over
// the water until it dips under the surface, then colours that spot: body colour, sky reflection, foam,
// sun glint. It also writes how far away that water is into the depth buffer.
// The boat is a second layer on top; the depth test hides it behind any nearer wave.
// The CPU keeps the wave table and runs the very same formula to float the boat.

let SEA = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scene;       // waves in use, time, wind
        vec4 wave_a[6];   // per wave: wave number, height, phase right now, sideways pull
        vec4 wave_b[6];   // per wave: direction x, direction y
    };
    """, sculpt::TOOLS, """
    // Stage units: 160 by 100, and the camera looks along +y. Colours run from 0 to 255.
    const float HORIZON = 32.0, FOCAL = 80.0, CAM_H = 9.0, FAR = 360.0;
    const vec2 SUN = vec2(112.0, 29.0);  // where the sun is drawn, and which way it lies from the camera
    const vec3 SUN_DIR = normalize(vec3(0.4, 1.0, 0.04));
    vec3 sky(float t) {  // sky colour from the horizon (t = 0) up to the zenith (t = 1)
        float u = sqrt(clamp(t, 0.0, 1.0));
        vec3 low = vec3(255.0, 178.0, 132.0), mid = vec3(176.0, 118.0, 170.0), top = vec3(58.0, 72.0, 150.0);
        return u < 0.4 ? mix(low, mid, u / 0.4) : mix(mid, top, (u - 0.4) / 0.6);
    }
    float noise(vec2 p) { return vnoise(p); }
    vec3 sky_at(vec2 p) {  // dusk sky: a gradient, a low sun with a glow, and clouds lit from behind
        float sd = length(vec2(p.x - SUN.x, p.y - SUN.y));
        vec3 col = mix(sky((HORIZON - p.y) / 34.0), vec3(255.0, 196.0, 120.0), 0.75 / (1.0 + sd * sd / 160.0));
        vec3 d = normalize(vec3((p.x - 80.0) / FOCAL, max(HORIZON - p.y, 0.0) / FOCAL, 1.0));
        vec2 puff = puffs(d, vec3(0.4, 0.04, 1.0), scene.y * 0.006, 0.40);
        // Puffs glow at the edge that faces the sun, and hold the dusk in their bellies.
        float near_sun = exp(-sd * 0.022);
        vec3 belly = mix(vec3(96.0, 74.0, 134.0), vec3(206.0, 104.0, 116.0), near_sun);
        vec3 edge = mix(vec3(238.0, 142.0, 146.0), vec3(255.0, 226.0, 160.0), near_sun);
        float thin = puff.x * (1.0 - puff.x) * 4.0;
        col = mix(col, mix(belly, edge, clamp(puff.y * 0.9 + 0.55 * thin - 0.12, 0.0, 1.0)), puff.x * 0.94);
        // Long low banks above the horizon.
        float bank = smoothstep(0.42, 0.75, fbm(vec2(p.x * 0.035 + scene.y * 0.004, p.y * 0.42))) * smoothstep(33.0, 26.0, p.y) * smoothstep(8.0, 20.0, p.y);
        col = mix(col, mix(belly, edge, 0.35), bank * 0.6);
        col = mix(col, vec3(255.0, 246.0, 214.0), smoothstep(5.0, 4.6, sd) * (1.0 - 0.6 * bank));
        col += vec3(70.0, 40.0, 14.0) * exp(-sd * 0.10);
        // An island far off.
        float hill = 3.4 * exp(-pow((p.x - 27.0) / 15.0, 2.0)) + 2.2 * exp(-pow((p.x - 44.0) / 7.0, 2.0)) + 0.8 * vnoise(vec2(p.x * 0.7, 3.0)) * smoothstep(62.0, 42.0, p.x);
        return mix(col, vec3(120.0, 84.0, 128.0), smoothstep(0.0, 0.25, p.y - HORIZON + hill - 0.5) * 0.85);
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
        if (hit < 0.0 && down > 0.0 && z_end < FAR) hit = z_end;  // the last step went past the lowest trough
        if (hit > 0.0) {
            depth = hit / FAR;
            vec2 wp = vec2(side * hit, hit);
            Sea s = sea(wp);
            vec3 d = normalize(vec3(wp, s.h - CAM_H)), mirror = reflect(d, s.n);  // the view ray, and the same ray mirrored off the water
            float fres = 0.03 + 0.97 * pow(1.0 - clamp(-dot(d, s.n), 0.0, 1.0), 4.0);  // looking along the surface it reflects the sky
            // Body colour: dark in the troughs, lighter and greener on crests, most where the crest is thin. Faces tipped away from the sun fall into shadow.
            float hn = clamp(0.5 + s.h / (4.6 * max(scene.z, 0.4)) + 0.8 * (1.0 - s.squeeze), 0.0, 1.0), lit = clamp(dot(s.n, SUN_DIR), 0.0, 1.0);
            vec3 water = (mix(vec3(14.0, 60.0, 92.0), vec3(56.0, 168.0, 156.0), hn) + hn * lit * vec3(18.0, 24.0, 10.0)) * clamp(1.0 + s.n.y * 1.2, 0.6, 1.15);
            water = mix(water, sky_at(vec2(clamp(80.0 + FOCAL * mirror.x / max(mirror.y, 0.3), -40.0, 200.0), HORIZON - FOCAL * abs(mirror.z) / max(mirror.y, 0.3) * 0.8)), fres);
            // Foam where the surface is squeezed together, in random patches.
            float foam = clamp(clamp((0.75 - s.squeeze) / 0.3, 0.0, 1.0) * (0.4 + 0.5 * noise(wp * 1.3) + 0.35 * noise(wp * 3.1)) * smoothstep(0.18, 0.62, 0.55 * noise(wp * 5.3 + 3.0) + 0.45 * noise(wp * 13.0) + 0.35 * clamp((0.62 - s.squeeze) / 0.3, 0.0, 1.0)), 0.0, 1.0);
            water = mix(water, vec3(238.0, 246.0, 250.0) * (0.78 + 0.22 * lit), foam);
            float glint = clamp((dot(mirror, SUN_DIR) - 0.9935) / 0.0065, 0.0, 1.0);  // sun glint: the mirrored ray points at the sun
            col = mix(water + vec3(255.0, 226.0, 160.0) * glint * glint * (1.0 - foam), haze, smoothstep(30.0, 330.0, hit));  // far water melts into haze
        }
        gl_FragDepth = depth;  // the boat layer reads this to know which water is in front of it
        color = vec4(col / 255.0, 1.0);
    }
    """);

let SHIP = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 boat_at;  // place in the world x, height, distance, and how far she pitches
        vec4 sway;     // roll, time, wind
    };
    // The ship is a second layer on top of the water. She writes how far away each of her pixels is, and
    // the graphics card's depth test hides whatever has a nearer wave in front of it.
    """, sculpt::TOOLS, """
    // One square sail, bellied out by the wind, hanging from its yard. x is ahead, y up.
    float sail(vec3 p, float wide, float tall) {
        vec2 f = vec2(p.z / wide, p.y / tall);
        float belly = 0.75 * (1.0 - f.x * f.x) * (1.0 - f.y * f.y) * (0.6 + 0.25 * sway.z);
        float edge = max(abs(p.z) - wide * (1.0 - 0.08 * (f.y + 1.0)) , abs(p.y) - tall + 0.16 * (1.0 - f.x * f.x) * step(p.y, 0.0));
        return max(abs(p.x - belly) - 0.025, edge) * 0.7;
    }
    // 1 dark planks, 2 gold trim, 3 sail, 4 lit window, 5 spars, 6 flag, 7 deck.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(length(p - vec3(0.0, 5.0, 0.0)) - 10.5, 1.0);
        if (hit.x > 0.6) return hit;
        hit.x = 1e5;
        float f = clamp(p.x / 7.0, -1.0, 1.0);
        // The hull: full amidships, sharp at the bow, square at the stern.
        float wide = f > 0.0 ? 1.75 * sqrt(max(1.0 - f * f, 0.0)) : 1.75 - 0.45 * f * f;
        float rail = 1.35 + 0.75 * f * f + (p.x < -3.6 ? 1.35 : 0.0) + (p.x > 4.0 ? 0.55 : 0.0);
        float low = clamp((p.y + 1.6) / 3.0, 0.0, 1.0);
        wide *= mix(0.45, 1.0, sqrt(low));
        float d = max(max(abs(p.z) - wide, abs(p.x + 0.1) - 6.9), max(p.y - rail, -1.8 - p.y));
        d = max(d, -max(abs(p.z) - wide + 0.16, 1.0 + (p.x < -3.7 ? 1.4 : p.x > 4.1 ? 0.6 : 0.0) + 0.7 * f * f - p.y));
        float stripe = p.y - 0.75 - 0.75 * f * f;
        float kind = p.y > rail - 0.13 || abs(stripe) < 0.07 || abs(stripe - 0.42) < 0.05 ? 2.0 : 1.0;
        if (abs(p.z) < wide - 0.14 && p.x > -6.8) kind = 7.0;
        near(hit, d * 0.6, kind);
        // Gun ports, and the great stern windows.
        vec3 q = vec3(mod(p.x + 0.65, 1.3) - 0.65, stripe - 0.2, abs(p.z) - wide);
        if (p.x > -4.2 && p.x < 4.2) near(hit, box(q, vec3(0.17, 0.13, 0.05), 0.02), 2.5);
        q = vec3(p.x + 5.25, p.y - 2.1, abs(p.z) - wide);
        q.x = abs(q.x) - 0.55;
        near(hit, box(q, vec3(0.28, 0.24, 0.05), 0.03), 4.0);
        // Masts, yards and sails.
        for (int i = 0; i < 3; i++) {
            float x = i == 0 ? 3.4 : i == 1 ? -0.4 : -4.3, tall = i == 0 ? 10.4 : i == 1 ? 12.2 : 8.8, size = i == 1 ? 1.12 : i == 0 ? 1.0 : 0.78;
            float foot = i == 2 ? 2.4 : 1.0;
            near(hit, limb(p, vec3(x, foot, 0.0), vec3(x, tall, 0.0), 0.15, 0.06), 5.0);
            near(hit, can(p - vec3(x, foot + (tall - foot) * 0.62, 0.0), 0.36, 0.09, 0.02), 5.0);
            float y = foot + 1.0;
            for (int j = 0; j < 3; j++) {
                float half_tall = (j == 0 ? 1.45 : j == 1 ? 1.35 : 0.8) * size, half_wide = (j == 0 ? 3.0 : j == 1 ? 2.5 : 1.7) * size;
                vec3 c = p - vec3(x, y + half_tall, 0.0);
                c.xz = turn(-0.85) * c.xz;  // the yards are braced round to catch the wind
                c.x -= 0.18;
                near(hit, sail(c, half_wide, half_tall), 3.0);
                near(hit, limb(c, vec3(0.0, half_tall + 0.05, -half_wide - 0.2), vec3(0.0, half_tall + 0.05, half_wide + 0.2), 0.07, 0.07), 5.0);
                y += half_tall * 2.0 + 0.22;
            }
            q = p - vec3(x, tall, 0.0);
            q.z += 0.16 * sin(q.x * 3.2 + sway.y * 7.0) * min(abs(q.x), 1.0);
            near(hit, max(abs(q.z) - 0.02, max(abs(q.y + 0.2) - 0.2 + 0.1 * q.x, abs(q.x - 0.75) - 0.75)) * 0.6, 6.0);
        }
        // Bowsprit with two jibs, and ropes down to the sides.
        near(hit, limb(p, vec3(5.9, 2.5, 0.0), vec3(9.4, 4.0, 0.0), 0.14, 0.06), 5.0);
        q = p - vec3(3.6, 0.0, 0.0);
        float line = 9.2 - q.x * 1.0;
        d = max(max(abs(p.z - 0.25 * sin(clamp(q.x / 5.0, 0.0, 1.0) * 3.1)) - 0.02, p.y - line), max(3.4 + 0.1 * q.x - p.y, 0.75 - q.x + 0.12 * (p.y - 3.0)));
        near(hit, d * 0.6, 3.0);
        vec3 m = vec3(p.xy, abs(p.z));
        for (int i = 0; i < 3; i++) {
            float x = i == 0 ? 3.4 : i == 1 ? -0.4 : -4.3, top = i == 0 ? 7.6 : i == 1 ? 8.6 : 6.6;
            for (int j = 0; j < 3; j++) near(hit, limb(m, vec3(x, top, 0.0), vec3(x - 1.4 + 0.6 * float(j), 1.6, 1.6), 0.02, 0.025), 5.0);
        }
        near(hit, limb(p, vec3(9.3, 3.95, 0.0), vec3(3.4, 9.8, 0.0), 0.02, 0.02), 5.0);
        // The stern lantern.
        near(hit, length(p - vec3(-7.0, 4.3, 0.0)) - 0.26, 8.0);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        // The same camera as the sea: 9 units up, looking level along +z.
        vec3 d = vec3((p.x - 80.0) / 80.0, (32.0 - p.y) / 80.0, 1.0);
        float stretch = length(d);
        d /= stretch;
        vec3 o = vec3(0.0, 9.0, 0.0) - vec3(boat_at.x, boat_at.y, boat_at.z);
        // Turn the ray into the ship's own space: heading, then pitch, then roll.
        const float HEAD = 0.52;
        o.xz = turn(HEAD) * o.xz; d.xz = turn(HEAD) * d.xz;
        o.xy = turn(boat_at.w) * o.xy; d.xy = turn(boat_at.w) * d.xy;
        o.yz = turn(sway.x) * o.yz; d.yz = turn(sway.x) * d.yz;
        vec3 l = normalize(vec3(0.4, 0.16, 1.0));
        l.xz = turn(HEAD) * l.xz;
        color = vec4(0.0);
        gl_FragDepth = 1.0;
        float b = dot(o + vec3(0.0, -5.0, 0.0), d), c = dot(o + vec3(0.0, -5.0, 0.0), o + vec3(0.0, -5.0, 0.0)) - 111.0;
        if (b * b < c) return;
        vec2 hit = march(o, d, max(-b - sqrt(b * b - c), 0.1), -b + sqrt(b * b - c), 130);
        if (hit.y < 0.5) return;
        vec3 at = o + d * hit.x, n = facing(at, 0.02);
        if (dot(n, d) > 0.0) n = -n;
        vec3 paint = vec3(0.26, 0.11, 0.06) * (0.7 + 0.5 * vnoise(vec2(at.x * 1.5, at.y * 9.0)));
        if (hit.y > 1.5) paint = vec3(0.95, 0.60, 0.20);
        if (hit.y > 2.2) paint = vec3(0.05, 0.03, 0.03);
        if (hit.y > 2.8) paint = vec3(0.92, 0.84, 0.72) * (0.86 + 0.14 * smoothstep(0.03, 0.08, abs(fract(at.z * 1.1) - 0.5)));
        if (hit.y > 4.5) paint = vec3(0.30, 0.16, 0.09);
        if (hit.y > 5.5) paint = vec3(0.90, 0.10, 0.10);
        if (hit.y > 6.5) paint = vec3(0.46, 0.27, 0.15);
        float straight = dot(n, l), open = shadow(at + n * 0.05, l, 8.0, 8.0);
        vec3 lit = vec3(2.9, 1.55, 0.75) * max(straight, 0.0) * open;
        // Sailcloth lets the low sun through.
        if (hit.y > 2.8 && hit.y < 3.5 || hit.y > 5.5 && hit.y < 6.5) lit += vec3(2.0, 1.0, 0.42) * max(-straight, 0.0);
        lit += (vec3(0.36, 0.28, 0.50) * (0.7 + 0.3 * n.y) + vec3(0.55, 0.30, 0.24) * 0.5 * max(n.x * l.x + 0.4, 0.0)) * corners(at, n, 0.14);
        vec3 col = paint * lit + vec3(1.0, 0.5, 0.25) * 0.35 * pow(1.0 - max(dot(n, -d), 0.0), 3.0);
        if (hit.y > 3.6 && hit.y < 4.5 || hit.y > 7.5) col = vec3(3.0, 1.7, 0.6);
        col = mix(col, vec3(0.95, 0.52, 0.36), 0.10);
        gl_FragDepth = hit.x / stretch / 360.0;
        color = vec4(film(col), 1.0);
    }
    """);

struct SeaNumbers {
    scene: float4,  // waves in use, time, wind
    wave_a: float4[6],
    wave_b: float4[6],
}
struct BoatNumbers { boat_at: float4, sway: float4 }

// Six waves, biggest first. Each has its own wavelength, height, direction and speed.
let WAVES = 6;
var wave_k: f64[6] = [0.0; 6]; // wave number: 2 pi / wavelength
var wave_a: f64[6] = [0.0; 6]; // height
var wave_p: f64[6] = [0.0; 6]; // phase right now: where in its cycle the wave is at this moment
var wave_q: f64[6] = [0.0; 6]; // sideways pull, as a fraction of the height (0 = plain sine)
var wave_dx: f64[6] = [0.0; 6];
var wave_dy: f64[6] = [0.0; 6];
var wave_count = 6;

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
        boat_layer = gfx::pipeline(SCREEN_VS, SHIP, gfx::PipelineDesc { depth_test: true, depth_compare: gfx::COMPARE_LESS, blend: gfx::BLEND_ALPHA, .. });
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
    let boat_z = 28.0;
    let half = 6.0;
    let h_bow = sea_height(boat_x + half, boat_z);
    let h_stern = sea_height(boat_x - half, boat_z);
    let h_mid = (sea_height(boat_x, boat_z) + h_bow + h_stern) / 3;
    let tilt = atan2(h_bow - h_stern, 2 * half);
    // Port and starboard give the roll.
    let lean = atan2(sea_height(boat_x, boat_z + 2.5) - sea_height(boat_x, boat_z - 2.5), 5.0) * 0.7;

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
        float4 { boat_x as f32, (h_mid - 0.2) as f32, boat_z as f32, tilt as f32 },
        float4 { lean as f32, time as f32, wind as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
