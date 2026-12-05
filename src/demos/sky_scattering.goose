namespace sky_scattering_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Why the sky is blue and the sunset is red. Sunlight is white. Air scatters blue light about
// five times more than red, so on its way through the air some of it is thrown sideways into
// your eye (the blue sky), and the light that carries on loses its blue.
// A low sun sends its light through a long stretch of air, so almost all the blue is gone
// before it reaches you: what is left is orange and red.
// To draw it, each pixel walks along its view ray in 16 steps. At each step it asks how much
// sunlight made it that far through the air (a second, short walk toward the sun) and how much
// of that gets turned toward the eye. Add up the steps and you have the colour of that pixel.

let SKY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;   // time, sun height in radians, haze, colours scatter differently
    };

    const float PLANET = 6371.0;    // kilometres from the middle of the planet to the ground
    const float TOP = 6471.0;       // and to the top of the air: 100 km up
    const float RAYLEIGH_H = 8.0;   // air gets half as thick about every 5.5 km: this is its scale
    const float MIE_H = 1.2;        // haze and dust sit lower than air does
    const float PI = 3.14159265;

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

    // Where a ray from o along d leaves a sphere of radius r centred on the planet.
    float exit_sphere(vec3 o, vec3 d, float r) {
        float b = dot(o, d);
        float c = dot(o, o) - r * r;
        return -b + sqrt(max(b * b - c, 0.0));
    }

    // A thin layer of ozone about 25 km up soaks up some red and green. It deepens the blue
    // overhead when the sun is low.
    const vec3 OZONE = vec3(0.65e-3, 1.88e-3, 0.085e-3);
    float ozone_density(float h) { return max(0.0, 1.0 - abs(h - 25.0) / 15.0); }

    // How much light is scattered per kilometre, for red, green and blue.
    vec3 air_scatter() {
        // Blue is scattered several times more than red.
        vec3 real = vec3(5.8e-3, 13.5e-3, 33.1e-3);
        // For comparison: the same total amount, but every colour scattered alike.
        vec3 flat_air = vec3(17.5e-3);
        return mix(flat_air, real, opts.w);
    }

    // The colour of the light arriving from direction d, with the sun in direction sun.
    vec3 sky(vec3 d, vec3 sun) {
        vec3 eye = vec3(0.0, PLANET + 0.05, 0.0);
        vec3 beta_air = air_scatter();
        float beta_haze = 21e-3 * opts.z;
        float reach = exit_sphere(eye, d, TOP);
        const int STEPS = 16;
        const int SUN_STEPS = 6;
        float len = reach / float(STEPS);
        // How much air and haze the light has crossed so far, as a thickness.
        float air_seen = 0.0;
        float haze_seen = 0.0;
        float ozone_seen = 0.0;
        vec3 from_air = vec3(0.0);
        vec3 from_haze = vec3(0.0);
        for (int i = 0; i < STEPS; i++) {
            vec3 pos = eye + d * (len * (float(i) + 0.5));
            float h = length(pos) - PLANET;
            float air_here = exp(-h / RAYLEIGH_H) * len;
            float haze_here = exp(-h / MIE_H) * len;
            air_seen += air_here;
            haze_seen += haze_here;
            ozone_seen += ozone_density(h) * len;
            // The second walk: from here toward the sun, adding up the air it crosses.
            float sun_len = exit_sphere(pos, sun, TOP) / float(SUN_STEPS);
            float air_sun = 0.0;
            float haze_sun = 0.0;
            float ozone_sun = 0.0;
            bool blocked = false;
            for (int j = 0; j < SUN_STEPS; j++) {
                vec3 q = pos + sun * (sun_len * (float(j) + 0.5));
                float hq = length(q) - PLANET;
                if (hq < 0.0) { blocked = true; break; }
                air_sun += exp(-hq / RAYLEIGH_H) * sun_len;
                haze_sun += exp(-hq / MIE_H) * sun_len;
                ozone_sun += ozone_density(hq) * sun_len;
            }
            if (!blocked) {
                // Light that survives both walks: the sun to here, and here to the eye.
                vec3 left = exp(-(beta_air * (air_seen + air_sun) + 1.1 * beta_haze * (haze_seen + haze_sun)
                                  + OZONE * (ozone_seen + ozone_sun)));
                from_air += left * air_here;
                from_haze += left * haze_here;
            }
        }
        // Scattering is not the same in every direction. Air scatters a little more forward and
        // back. Haze scatters mostly forward, which puts a glow around the sun.
        float mu = dot(d, sun);
        float phase_air = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
        float g = 0.76;
        float phase_haze = 3.0 / (8.0 * PI) * (1.0 - g * g) * (1.0 + mu * mu)
                         / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
        vec3 light = 20.0 * (from_air * beta_air * phase_air + from_haze * beta_haze * phase_haze);
        // The sun itself, dimmed by everything between it and the eye.
        vec3 seen = exp(-(beta_air * air_seen + 1.1 * beta_haze * haze_seen + OZONE * ozone_seen));
        float disc = 1.0 - smoothstep(0.0098, 0.0108, acos(clamp(mu, -1.0, 1.0)));
        if (d.y > -0.001) light += 20.0 * seen * disc * 12.0;
        return light;
    }

    // How red the sunlight is where it meets the top of the clouds: what is left after
    // crossing the air between the sun and a point a few kilometres up.
    vec3 sunlight_up_high(vec3 sun) {
        vec3 pos = vec3(0.0, PLANET + 4.0, 0.0);
        float sun_len = exit_sphere(pos, sun, TOP) / 8.0;
        float air = 0.0;
        float haze = 0.0;
        for (int j = 0; j < 8; j++) {
            vec3 q = pos + sun * (sun_len * (float(j) + 0.5));
            float hq = length(q) - PLANET;
            if (hq < 0.0) return vec3(0.0);
            air += exp(-hq / RAYLEIGH_H) * sun_len;
            haze += exp(-hq / MIE_H) * sun_len;
        }
        return exp(-(air_scatter() * air + 1.1 * 21e-3 * opts.z * haze));
    }

    void main() {
        float time = opts.x;
        float lift = opts.y;
        // The sun sits a little to the side, so it stays in frame as it sets.
        vec3 sun = normalize(vec3(0.42 * cos(lift), sin(lift), 0.9 * cos(lift)));
        // The view: looking at the horizon, which sits low in the picture.
        vec2 s = vec2((uv.x - 0.5) * 1.6, 0.72 - uv.y) * 0.92;
        vec3 d = normalize(vec3(s.x, s.y, 1.0));
        float dusk = clamp(1.0 + lift / 0.2, 0.0, 1.0);
        vec3 col;
        if (d.y >= 0.0) {
            col = sky(d, sun);
            // Stars come out when the sun is well below the horizon.
            vec2 cell = floor(d.xz / (d.y + 0.2) * 70.0);
            float star = hash(cell);
            float night = 1.0 - smoothstep(-0.2, -0.05, lift);
            col += vec3(0.8) * step(0.985, star) * night * smoothstep(0.05, 0.2, d.y)
                * (0.6 + 0.4 * sin(time * 2.0 + star * 600.0)) * 0.5;
            // High thin clouds, lit by whatever colour of sunlight reaches them.
            vec2 cp = vec2(d.x, 1.0) / (d.y + 0.07) * 1.6 + vec2(time * 0.03, 0.0);
            float cl = 0.6 * noise(cp * vec2(1.0, 2.4)) + 0.3 * noise(cp * vec2(2.7, 6.0) + 5.0) + 0.1 * noise(cp * 9.0);
            float cover = smoothstep(0.52, 0.72, cl) * smoothstep(0.02, 0.2, d.y);
            vec3 lit = sunlight_up_high(sun);
            vec3 cloud_col = lit * (0.55 + 0.5 * pow(max(dot(d, sun), 0.0), 3.0)) * 3.0 + vec3(0.02, 0.03, 0.06);
            col = mix(col, cloud_col, cover * 0.75);
        } else {
            // The sea mirrors the sky. Small waves bend the mirror image.
            vec2 w = vec2(d.x, 1.0) / (-d.y) * 1.3 + vec2(0.0, time * 0.4);
            float bump = noise(w * vec2(3.0, 1.5)) + 0.5 * noise(w * vec2(9.0, 5.0)) - 0.75;
            vec3 r = normalize(vec3(d.x + bump * 0.04 * -d.y, -d.y * (1.0 + bump * 0.5), d.z));
            float cosine = -d.y / length(d);
            float fresnel = 0.02 + 0.98 * pow(1.0 - cosine, 5.0);
            vec3 mirror = sky(r, sun);
            vec3 deep = vec3(0.006, 0.02, 0.03) * (0.3 + 3.0 * length(sunlight_up_high(sun)));
            col = mix(deep, mirror, 0.15 + 0.85 * fresnel);
        }
        // A far headland, dark against the glow.
        float shore = (0.006 + 0.03 * noise(vec2(d.x * 9.0, 4.0))) * smoothstep(-0.05, 0.25, d.x) * (1.0 - smoothstep(0.55, 0.8, d.x));
        if (d.y < shore && d.y > -0.003) {
            col = mix(col, vec3(0.012, 0.016, 0.022), 0.9);
        }

        // Exposure and tone: bright sky is squeezed, the dark end is kept.
        col = vec3(1.0) - exp(-col * 1.2);
        col = pow(col, vec3(0.85));
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "sky-scattering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SKY);
        built = true;
    }
    // Time of day 0 is sunrise, 0.5 noon and 1 sunset. The sun climbs quickly at first and
    // lingers near the horizon, where all the colour is.
    let day = number_control("day", 0.065);
    let lift = (-12.0 + 102.0 * pow(sin(PI * clamp(day, 0.0, 1.0)), 1.3)) * PI / 180.0;
    fill_screen(effect, Numbers {
        float4 { time as f32, lift as f32, number_control("haze", 1.0) as f32, if toggle("colours") { 1.0 } else { 0.0 } },
    });
}
