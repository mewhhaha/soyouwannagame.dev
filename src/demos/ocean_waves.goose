namespace ocean_waves_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// Six waves, biggest first. Each has its own wavelength, height, direction and speed.
let WAVES = 6;
var wave_k: f64[6] = [0.0; 6]; // wave number: 2 pi / wavelength
var wave_w: f64[6] = [0.0; 6]; // how fast the phase turns
var wave_a: f64[6] = [0.0; 6]; // height
var wave_q: f64[6] = [0.0; 6]; // sideways pull, as a fraction of the height (0 = plain sine)
var wave_dx: f64[6] = [0.0; 6];
var wave_dy: f64[6] = [0.0; 6];
var wave_p: f64[6] = [0.0; 6];

// What sea() hands back: height, slope in x and y, and how squeezed the surface is.
var out_h = 0.0;
var out_sx = 0.0;
var out_sy = 0.0;
var out_squeeze = 1.0;

// Where the boat's waterline lands in each screen column, so nearer waves can cover it.
var hidden_from: i64[160] = [0; 160];

let HORIZON = 32.0;
let FOCAL = 80.0;
let CAM_H = 9.0;
let SUN_X = 112.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// A cheap sine (a parabola, polished once) so we can call it thousands of times a frame.
fn fsin(x: f64) -> f64 {
    let a = x - 6.2831853 * floor(x / 6.2831853 + 0.5);
    var y = 1.27323954 * a - 0.405284735 * a * abs(a);
    y = 0.225 * (y * abs(y) - y) + y;
    return y;
}

// Sky colour from the horizon (t = 0) up to the zenith (t = 1). ch picks red, green or blue.
fn sky(t: f64, ch: i64) -> f64 {
    let u = sqrt(clamp(t, 0.0, 1.0));
    var low = 255.0; var mid = 176.0; var top = 58.0;
    if ch == 1 { low = 178.0; mid = 118.0; top = 72.0; }
    if ch == 2 { low = 132.0; mid = 170.0; top = 150.0; }
    if u < 0.4 { return mix(low, mid, u / 0.4); }
    return mix(mid, top, (u - 0.4) / 0.6);
}

// Lay out the waves. Wavelengths halve step by step, and speed follows from wavelength:
// long swells travel faster than short ripples (deep water: speed = sqrt(g / k)).
fn setup_waves(wind: f64, steer: f64, count: i64, gerstner: bool) {
    let length = [30.0, 20.0, 13.5, 8.5, 5.5, 3.6];
    let height = [0.95, 0.55, 0.32, 0.17, 0.09, 0.05];
    let turn = [0.0, 0.45, -0.55, 0.9, -1.0, 0.35];
    let phase = [0.0, 2.1, 4.0, 1.3, 5.2, 3.3];
    var total = 0.0;
    for i in WAVES {
        wave_k[i] = 6.2831853 / length[i];
        wave_w[i] = sqrt(5.0 * wave_k[i]);
        wave_a[i] = height[i] * wind * 1.15;
        let ang = steer + turn[i] * 0.5;
        wave_dx[i] = sin(ang);
        wave_dy[i] = 0 - cos(ang);
        wave_p[i] = phase[i];
        if i < count { total = total + wave_a[i] * wave_k[i]; }
    }
    // Gerstner: pull points towards the crest, as hard as we can without the surface folding over.
    let q = if gerstner { min(1.0, 0.95 / max(total, 0.01)) } else { 0.0 };
    for i in WAVES { wave_q[i] = q; }
}

// The whole ocean is this one formula of position and time. Draw it, or float a boat on it.
fn sea(x: f64, y: f64, t: f64, count: i64) {
    // Where did this spot start out? Slide back against the sideways pull.
    var sx = 0.0;
    var sy = 0.0;
    for i in count {
        let ph = wave_k[i] * (wave_dx[i] * x + wave_dy[i] * y) - wave_w[i] * t + wave_p[i];
        let pull = wave_q[i] * wave_a[i] * fsin(ph + 1.5707963);
        sx = sx + pull * wave_dx[i];
        sy = sy + pull * wave_dy[i];
    }
    let rx = x - sx;
    let ry = y - sy;
    var h = 0.0;
    var gx = 0.0;
    var gy = 0.0;
    var squeeze = 1.0;
    for i in count {
        let ph = wave_k[i] * (wave_dx[i] * rx + wave_dy[i] * ry) - wave_w[i] * t + wave_p[i];
        let s = fsin(ph);
        let c = fsin(ph + 1.5707963);
        h = h + wave_a[i] * s;
        gx = gx + wave_a[i] * wave_k[i] * wave_dx[i] * c;
        gy = gy + wave_a[i] * wave_k[i] * wave_dy[i] * c;
        squeeze = squeeze - wave_q[i] * wave_a[i] * wave_k[i] * s;
    }
    out_h = h;
    out_sx = gx;
    out_sy = gy;
    out_squeeze = squeeze;
}

// Which waves are worth summing at this distance: far away the small ones are sub-pixel.
fn detail(z: f64, count: i64) -> i64 {
    var n = WAVES;
    if z > 40 { n = 5; }
    if z > 75 { n = 4; }
    if z > 140 { n = 3; }
    if z > 240 { n = 2; }
    return min(n, count);
}

fn hash(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Little sailing boat, drawn per pixel. u runs along the hull, v is up, both in world units.
fn paint_boat(cx: f64, cy: f64, scale: f64, tilt: f64) {
    let ct = cos(tilt);
    let st = sin(tilt);
    let reach = 15 * scale / 3.6;
    for iy in 100 {
        for ix in 160 {
            let dx = ix + 0.5 - cx;
            let dy = cy - (iy + 0.5);
            if abs(dx) < reach + 4 && abs(dy) < reach + 6 && iy < hidden_from[ix] {
                let u = (dx * ct + dy * st) / scale;
                let v = (0 - dx * st + dy * ct) / scale;
                let f = u / 4.5;
                let top = 0.8 + 1.0 * f * f + 0.35 * max(f, 0.0);
                let bot = 0 - 1.6 * (1 - f * f);
                var r = 0.0;
                var g = 0.0;
                var b = 0.0;
                var on = false;
                if abs(f) < 1 && v < top && v > bot {
                    on = true;
                    // Planks, a pale rail on top and a dark stripe under it.
                    r = 122.0; g = 76.0; b = 52.0;
                    if v > top - 0.3 { r = 214.0; g = 168.0; b = 112.0; }
                    else if v > top - 0.75 { r = 168.0; g = 44.0; b = 52.0; }
                    else if v < bot * 0.45 { r = 82.0; g = 50.0; b = 40.0; }
                }
                // Mast.
                if u > -1.5 && u < -1.0 && v > 0.5 && v < 8.6 { on = true; r = 96.0; g = 62.0; b = 44.0; }
                // Mainsail behind the mast, jib in front of it.
                if u > -6.5 && u < -1.2 && v > 1.2 && v < 2.0 + (u + 6.5) / 5.3 * 6.4 {
                    on = true;
                    let lit = 0.7 + 0.25 * (u + 6.5) / 5.3;
                    r = 240 * lit; g = 222 * lit; b = 204 * lit;
                }
                if u > -0.8 && u < 4.2 && v > 1.2 && v < 7.6 - (u + 0.8) / 5.0 * 6.0 {
                    on = true;
                    let lit = 0.9 - 0.15 * (u + 0.8) / 5.0;
                    r = 250 * lit; g = 236 * lit; b = 212 * lit;
                }
                // A little pennant at the masthead.
                if u > -1.5 && u < -0.1 && v > 8.0 && v < 8.6 - (u + 1.5) * 0.35 { on = true; r = 232.0; g = 70.0; b = 70.0; }
                if on { put_rgb(pixels[..], ix, iy, r, g, b); }
            }
        }
    }
}

export "ocean-waves" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wind = number_control("wind", 1);
    let count = number_control("waves", 6) as i64;
    let gerstner = toggle("sharpen");
    // The pointer turns the wind: waves arrive from the side it points to.
    let steer = if hover { (px - 80) / 80 * 0.6 } else { sin(time * 0.15) * 0.12 };
    setup_waves(wind, steer, count, gerstner);

    // Sky: dusk gradient, a low sun with a glow, and a few drifting streaks of cloud.
    for y in 100 {
        if y < 33 {
            let t = clamp((HORIZON - y) / 30.0, 0.0, 1.0);
            for x in 160 {
                var r = sky(t, 0);
                var g = sky(t, 1);
                var b = sky(t, 2);
                let sdx = x - SUN_X;
                let sdy = (y - 29.0) * 1.3;
                let sd = sqrt(sdx * sdx + sdy * sdy);
                let glow = 0.55 / (1 + sd * sd / 90);
                r = mix(r, 255.0, glow); g = mix(g, 214.0, glow); b = mix(b, 150.0, glow);
                if sd < 6 {
                    let k = smoothstep(6.0, 4.6, sd);
                    r = mix(r, 255.0, k); g = mix(g, 244.0, k); b = mix(b, 205.0, k);
                }
                // Clouds: three flat ellipses, lit pink underneath.
                for c in 3 {
                    let cxm = [20.0, 70.0, 135.0];
                    let cym = [14.0, 24.0, 9.0];
                    let rxm = [26.0, 20.0, 22.0];
                    let rym = [3.2, 2.2, 2.6];
                    let sp = [1.6, 1.0, 2.2];
                    let ccx = ((cxm[c] + time * sp[c] + 40) % 240) - 40;
                    let ex = (x - ccx) / rxm[c];
                    let ey = (y - cym[c]) / rym[c];
                    let e = 1 - (ex * ex + ey * ey);
                    if e > 0 {
                        let a = smoothstep(0.0, 0.5, e) * 0.85;
                        let warm = clamp(0.5 + ey * 0.5, 0.0, 1.0);
                        r = mix(r, mix(255.0, 214.0, warm), a);
                        g = mix(g, mix(176.0, 110.0, warm), a);
                        b = mix(b, mix(160.0, 150.0, warm), a);
                    }
                }
                put_rgb(pixels[..], x, y, r, g, b);
            }
        }
    }

    // The boat floats at a fixed spot in front of the camera.
    let boat_x = -5.0;
    let boat_z = 24.0;
    let half = 4.5;

    // One screen column at a time, stepping away from the camera and drawing a strip of sea
    // wherever the surface rises above everything nearer (front to back, like voxel terrain).
    let haze_r = sky(0.0, 0);
    let haze_g = sky(0.0, 1);
    let haze_b = sky(0.0, 2);
    let sun_len = sqrt((SUN_X - 79.5) / FOCAL * ((SUN_X - 79.5) / FOCAL) + 1 + 0.0004);
    let sun_x = (SUN_X - 79.5) / FOCAL / sun_len;
    let sun_y = 1 / sun_len;
    let sun_z = 0.04 / sun_len;
    for x in 160 {
        let side = (x - 79.5) / FOCAL;
        var ymin = 100;
        var z = 2.5;
        var marked = false;
        while z < 360 {
            if !marked && z >= boat_z {
                hidden_from[x] = ymin;
                marked = true;
            }
            let wx = side * z;
            sea(wx, z, time, detail(z, count));
            let h = out_h;
            let sy = clamp(floor(HORIZON + (CAM_H - h) / z * FOCAL), 0.0, 100.0) as i64;
            if sy < ymin {
                // Surface normal and the view ray from the camera to this spot.
                let nl = sqrt(out_sx * out_sx + out_sy * out_sy + 1);
                let nx = 0 - out_sx / nl;
                let ny = 0 - out_sy / nl;
                let nz = 1 / nl;
                let dl = sqrt(wx * wx + z * z + (CAM_H - h) * (CAM_H - h));
                let dx = wx / dl;
                let dy = z / dl;
                let dz = (h - CAM_H) / dl;
                let dn = dx * nx + dy * ny + dz * nz;
                // Mirror the view ray off the surface: that is where the reflection looks.
                let rx = dx - 2 * dn * nx;
                let ry = dy - 2 * dn * ny;
                let rz = dz - 2 * dn * nz;
                // Fresnel: looking along the surface it reflects the sky, looking down you see into it.
                let facing = clamp(0 - dn, 0.0, 1.0);
                let fres = 0.03 + 0.97 * pow(1 - facing, 4);
                let sky_t = clamp(rz / 0.4, 0.0, 1.0);
                // Body colour: dark in the troughs, lighter and greener on crests where light shines through.
                let hn = clamp(0.5 + h / (4.6 * max(wind, 0.4)), 0.0, 1.0);
                let lit = clamp(nx * sun_x + ny * sun_y + nz * sun_z, 0.0, 1.0);
                // Faces that tip towards us and away from the sun fall into shadow.
                let tip = clamp(1 + ny * 1.2, 0.6, 1.15);
                var r = (mix(14.0, 56.0, hn) + lit * 18 * hn) * tip;
                var g = (mix(60.0, 168.0, hn) + lit * 24 * hn) * tip;
                var b = (mix(92.0, 156.0, hn) + lit * 10 * hn) * tip;
                r = mix(r, sky(sky_t, 0), fres);
                g = mix(g, sky(sky_t, 1), fres);
                b = mix(b, sky(sky_t, 2), fres);
                // Sun glint: the reflection ray points straight at the sun.
                let aim = rx * sun_x + ry * sun_y + rz * sun_z;
                let gl = clamp((aim - 0.9935) / 0.0065, 0.0, 1.0);
                // Foam where the surface is squeezed together.
                let grain = hash(floor(wx * 1.3), floor(z * 1.3));
                let foam = clamp((0.5 - out_squeeze) / 0.18, 0.0, 1.0) * (0.55 + 0.6 * grain);
                let f = clamp(foam, 0.0, 1.0);
                let shade = 0.78 + 0.22 * lit;
                r = mix(r, 238 * shade, f); g = mix(g, 246 * shade, f); b = mix(b, 250 * shade, f);
                r = r + 255 * gl * gl * (1 - f); g = g + 226 * gl * gl * (1 - f); b = b + 160 * gl * gl * (1 - f);
                // Haze.
                let fog = smoothstep(30.0, 330.0, z);
                r = mix(r, haze_r, fog); g = mix(g, haze_g, fog); b = mix(b, haze_b, fog);
                for y in ymin - sy {
                    put_rgb(pixels[..], x, sy + y, r, g, b);
                }
                ymin = sy;
            }
            z = z + 0.25 + z * 0.04;
        }
        // Whatever is left between the last wave and the horizon is haze.
        var y = HORIZON as i64;
        while y < ymin {
            put_rgb(pixels[..], x, y, haze_r, haze_g, haze_b);
            y = y + 1;
        }
    }

    // Ask the same ocean formula for the water under the bow, the stern and the middle of the hull.
    sea(boat_x + half, boat_z, time, count);
    let h_bow = out_h;
    sea(boat_x - half, boat_z, time, count);
    let h_stern = out_h;
    sea(boat_x, boat_z, time, count);
    let h_mid = (out_h + h_bow + h_stern) / 3;
    let tilt = atan2(h_bow - h_stern, 2 * half);
    let scale = FOCAL / boat_z;
    let cx = 79.5 + boat_x * scale;
    let cy = HORIZON + (CAM_H - h_mid) * scale;
    paint_boat(cx, cy, scale, tilt);

    pixel_buffer(pixels[..], 160, 100);
}
