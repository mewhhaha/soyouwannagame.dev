namespace energy_shield_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// An energy barrier is a see-through surface with a hex pattern on it, lit by three cheap tests:
//   1. How edge-on you see it (the Fresnel term): faint face-on, bright at a glancing angle.
//   2. How far behind the shield the world is: where the shield meets a surface the gap is tiny,
//      so it glows there. That is the depth difference, worked out here from the ray distances.
//   3. How long ago a hit landed nearby: a ring spreads from the hit, and each hex cell lights as
//      the ring passes its centre.
// Everything is one fragment shader. The same camera ray visits the reactor, its platform and the curved screen.

let SHIELD = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, camera turn, edge glow, unused
        vec4 opts;   // ripples on, intersection glow on
    };

    float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
    float hash2(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    const float RADIUS = 1.2;   // the shield is a curved wall: part of a tall cylinder
    const float HEIGHT = 1.3;
    const float ARC = 1.15;     // half its width, as an angle in radians

    // Ray against a box: x is the distance in (or a huge number for a miss), yzw the surface normal.
    vec4 hit_box(vec3 o, vec3 d, vec3 c, vec3 half_size) {
        vec3 inv = 1.0 / d;
        vec3 t0 = (c - half_size - o) * inv;
        vec3 t1 = (c + half_size - o) * inv;
        vec3 tn = min(t0, t1);
        vec3 tf = max(t0, t1);
        float near = max(max(tn.x, tn.y), tn.z);
        float far = min(min(tf.x, tf.y), tf.z);
        if (near > far || far < 0.0) return vec4(1e9, 0.0, 1.0, 0.0);
        vec3 n = -sign(d) * step(tn.yzx, tn.xyz) * step(tn.zxy, tn.xyz);
        return vec4(near, n);
    }
    float hit_sphere(vec3 o, vec3 d, vec3 c, float r) {
        vec3 m = o - c;
        float b = dot(m, d);
        float h = b * b - (dot(m, m) - r * r);
        return h < 0.0 ? 1e9 : -b - sqrt(h);
    }

    // A reactor on a landing pad above a city at dusk. Keep the nearest
    // surface distance for the contact glow and for hiding incoming bolts.
    vec3 world(vec3 o, vec3 d, out float depth) {
        vec3 sky = mix(vec3(1.7,0.44,0.17),vec3(0.13,0.055,0.27),smoothstep(-0.2,0.12,d.y));
        float bearing = atan(d.x,-d.z);
        vec2 district = vec2(floor(bearing*54.0),0);
        float tower = hash2(district)*0.20 - 0.16;
        if (d.y < tower) {
            vec2 window = vec2(bearing*270.0,d.y*155.0);
            sky = vec3(0.12,0.085,0.22) + vec3(0.38,0.15,0.13)*hash2(district+9.0);
            if (hash2(floor(window)) > 0.73 && fract(window.y)<0.4 && fract(window.x)<0.52)
                sky += vec3(1.2,0.53,0.19);
        }
        vec3 col = sky;
        depth = 1e9;
        vec3 sun = normalize(vec3(-0.5, 0.8, 0.4));
        if (d.y < -0.001) {
            float t = -o.y/d.y;
            vec2 p = o.xz + d.xz*t;
            float r = length(p);
            if (r < 3.2) {
                depth = t;
                float a = atan(p.y,p.x);
                vec2 tile = vec2(r*2.7,a*3.81972);
                vec2 seam = abs(fract(tile)-0.5);
                col = vec3(0.14,0.16,0.26)*(0.65+0.5*hash2(floor(tile)));
                if (max(seam.x,seam.y)>0.475) col *= 0.33;
                float dist = abs(r-1.2);
                col += vec3(0.02,0.52,0.89)*exp(-dist*5.0)*smoothstep(1.0,1.5,a);
                col += vec3(0.8,0.22,0.05)*exp(-r*r*2.3);
                if (abs(r-2.6)<0.026 || abs(r-0.64)<0.018) col = vec3(1.7,0.56,0.09);
                if (abs(r-2.43)<0.08 && fract(tile.y*2.0)<0.45) col = vec3(0.98,0.74,0.34);
                if (abs(r-3.1)<0.033) col = vec3(2.2,0.42,0.1);
            }
        }
        // Paired relay pylons, blast shields and the generator pedestal.
        for (int i=0;i<7;i++) {
            float side = mod(float(i),2.0)*2.0-1.0;
            vec3 c = vec3(side*1.72,0.79,-0.87);
            vec3 size = vec3(0.14,0.79,0.2);
            if (i>=2) {
                c = vec3(side*0.76,0.24,0.98);
                size = vec3(0.25,0.24,0.22);
            }
            if (i>=4) {
                c = vec3(side*0.36,0.44,0.0);
                size = vec3(0.065,0.44,0.085);
            }
            if (i==6) {
                c = vec3(0,0.115,0);
                size = vec3(0.45,0.115,0.41);
            }
            vec4 h = hit_box(o,d,c,size);
            if (h.x>0.0 && h.x<depth) {
                depth=h.x;
                vec3 p = (o+d*depth-c)/size;
                float y = p.y*0.5+0.5;
                float lit = 0.36+0.64*max(dot(h.yzw,sun),0.0);
                col = mix(vec3(0.12,0.14,0.22),vec3(0.58,0.69,0.84),step(0.38,y))*lit;
                float edge = max(max(min(abs(p.x),abs(p.z)),min(abs(p.x),abs(p.y))),min(abs(p.z),abs(p.y)));
                if (edge>0.88) col *= 0.24;
                if (abs(y-0.77)<0.06 || abs(y-0.2)<0.034) col = vec3(0.04,1.5,2.4);
                if (i<2 && abs(p.x)<0.22 && y<0.7) col = vec3(2.8,0.49,0.09);
                if (i>=2 && i<4 && y>0.39 && y<0.6)
                    col = mix(vec3(0.04),vec3(1.1,0.54,0.13),step(0.5,fract((p.x+p.z-y)*2.0)));
            }
        }
        vec3 core = vec3(0,0.64+0.04*sin(view.x*3.0),0);
        float tc = hit_sphere(o,d,core,0.24);
        if (tc>0.0 && tc<depth) {
            depth = tc;
            vec3 n = normalize(o+d*tc-core);
            float stripe = sin(n.y*13.0 + n.x*3.0 + view.x*4.0);
            col = vec3(2.7,0.37,0.04) + vec3(1.0,1.7,0.48)*smoothstep(0.5,0.9,stripe);
        }
        float closest = clamp(dot(core-o,d),0.0,depth);
        col += vec3(1.8,0.45,0.05)*exp(-length(o+d*closest-core)*5.0);
        return col;
    }

    // Hex cells. xy is the position inside a cell, zw the cell centre. Rows are 1.732 apart.
    vec4 hex_cell(vec2 p) {
        vec2 r = vec2(1.0, 1.7320508);
        vec2 hr = r * 0.5;
        vec2 a = mod(p, r) - hr;
        vec2 b = mod(p - hr, r) - hr;
        vec2 gv = dot(a, a) < dot(b, b) ? a : b;
        return vec4(gv, p - gv);
    }

    // A hit that landed on the shield: where (angle, height) and when (age in seconds).
    // Returns how bright the ring is at position p on the shield.
    vec3 impact(float seed) {
        float a = (hash(seed) - 0.5) * 2.0 * (ARC - 0.3);
        float h = 0.15 + 0.7 * hash(seed + 7.0) * HEIGHT;
        return vec3(RADIUS * sin(a), h, RADIUS * cos(a));
    }
    float ripple(vec3 p, float seed, float age) {
        vec3 spot = impact(seed);
        float dist = length(p - spot);
        float ring = exp(-pow(abs(dist - age * 1.5) / 0.16, 2.0)) * exp(-age * 1.3);
        float flash = exp(-dist * 7.0) * exp(-age * 5.0) * 2.0;
        return (ring + flash) * step(0.0, age);
    }
    float all_ripples(vec3 p, float time) {
        float sum = 0.0;
        float slot = floor(time / 1.1);
        for (int j = 0; j < 4; j++) {
            float s = slot - float(j);
            sum += ripple(p, s, time - s * 1.1);
        }
        return sum * opts.x;
    }

    // The shield at one point on its surface: how bright it is.
    vec3 shield_light(vec3 p, vec3 d, float gap, float time) {
        vec3 n = vec3(p.x, 0.0, p.z) / RADIUS;
        float edge_on = 1.0 - abs(dot(n, d));
        float fres = pow(edge_on, 3.0);
        float glow = view.z;
        // Hex pattern: lay the surface out flat as (distance along the curve, height).
        float turn = atan(p.x, p.z);
        vec2 flat_p = vec2(turn * RADIUS, p.y) * 5.5;
        vec4 cell = hex_cell(flat_p);
        float to_edge = 0.5 - max(dot(abs(cell.xy), vec2(0.5, 0.866)), abs(cell.x));
        float wire = 1.0 - smoothstep(0.0, 0.06, to_edge);
        // A cell lights up when the ring passes its centre, so work out the ring there.
        vec2 centre = cell.zw / 5.5;
        float ca = centre.x / RADIUS;
        vec3 cell_pos = vec3(RADIUS * sin(ca), centre.y, RADIUS * cos(ca));
        float cell_ring = all_ripples(cell_pos, time);
        float here_ring = all_ripples(p, time);
        float cell_fill = hash2(cell.zw) * 0.05;

        float light = fres * 0.9 * glow + cell_fill * (0.5 + fres);
        light += wire * (0.2 + 1.2 * fres * glow);
        light += cell_ring * (0.35 + wire * 0.8) + here_ring * 0.25;
        // Where the shield meets another surface: the gap along the ray is nearly nothing.
        light += opts.y * glow * exp(-gap * 14.0) * 1.1;
        // Bright rims along the top and bottom of the wall and at its ends.
        float rim = 1.0 - smoothstep(0.0, 0.03, min(p.y, HEIGHT - p.y));
        rim = max(rim, 1.0 - smoothstep(0.0, 0.04, (ARC - abs(turn)) * RADIUS));
        light += rim * 0.6;
        return vec3(0.08, 0.95, 1.75) * light + vec3(0.7, 0.9, 1.0) * (cell_ring + here_ring) * 0.15;
    }

    void main() {
        float time = view.x;
        // Camera: swings slowly around the shield, always looking at it.
        float yaw = view.y;
        vec3 o = vec3(3.8 * sin(yaw), 1.37, 3.8 * cos(yaw));
        vec3 target = vec3(0.0, 0.64, 0.2);
        vec3 fwd = normalize(target - o);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 d = normalize(fwd * 1.6 + right * s.x + up * s.y);

        float depth;
        vec3 col = world(o, d, depth);

        // Where does the ray cross the cylinder? Two answers: the near wall and the far wall.
        float a = dot(d.xz, d.xz);
        float b = dot(o.xz, d.xz);
        float c = dot(o.xz, o.xz) - RADIUS * RADIUS;
        float disc = b * b - a * c;
        if (disc > 0.0) {
            float root = sqrt(disc);
            // Far wall first, then the near wall over it.
            for (int k = 0; k < 2; k++) {
                float t = k == 0 ? (-b + root) / a : (-b - root) / a;
                vec3 p = o + d * t;
                float turn = atan(p.x, p.z);
                if (t > 0.0 && t < depth && p.y > 0.0 && p.y < HEIGHT && abs(turn) < ARC) {
                    vec3 light = shield_light(p, d, depth - t, time);
                    if (k == 0) light *= 0.55;
                    col += light;
                }
            }
        }

        // An approaching shell reaches the exact centre of the next ripple.
        float next = floor(time/1.1)+1.0;
        vec3 spot = impact(next);
        vec3 flight = normalize(vec3(spot.x,0.54,spot.z));
        vec3 bolt = spot + flight*(next*1.1-time)*2.6;
        float k = dot(d,flight);
        float u = clamp(dot(o-bolt,flight-k*d)/max(0.001,1.0-k*k),0.0,0.44);
        vec3 at = bolt + u*flight;
        float gap = length(o+d*clamp(dot(at-o,d),0.0,depth)-at);
        col += vec3(3.2,0.74,0.12)*(exp(-gap*24.0)+exp(-gap*95.0)*3.0)*(1.0-u*2.0);
        col = col / (1.0 + col * 0.5);
        col = pow(col, vec3(0.9));
        col += (hash2(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "energy-shield" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHIELD);
        built = true;
    }
    // The camera swings slowly on its own, or follows the pointer.
    var yaw = 0.55 * sin(time * 0.3);
    if hover { yaw = (px - 80) / 80 * 0.9; }
    fill_screen(effect, Numbers {
        float4 { time as f32, yaw as f32, number_control("glow", 1.0) as f32, 0.0 },
        float4 { flag("ripples"), flag("meet"), 0.0, 0.0 },
    });
}
