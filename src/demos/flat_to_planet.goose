namespace flat_to_planet_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let SIZE = 256;
let SEA = 0.44;
let FAR_K = 80.0;
let NEAR_K = 300.0;
let NEAR_FOCAL = 68.0;
let FAR_FOCAL = 90.0;
let NEAR_PITCH = 0.79;
let NEAR_DIST = 0.035;
let FAR_DIST = 1.5;

let PLANET_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_world;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;           // time, focus_x, focus_y, K
        vec4 u_b;           // bend, show_edge, focal, zoom
        vec4 u_cam;         // fy, fz, uy, uz
        vec4 u_cam2;        // cam_y, cam_z, horizon, haze_amount
        vec4 u_extra;       // cam_len, ring_radius, village_count, 0
        vec4 u_villages[10]; // vx, vy, radius, seed
    };

    const float MAP_SIZE = 256.0;
    const float SEA_LVL = 0.44;
    const vec3 SUN_DIR = normalize(vec3(-0.52, 0.34, 0.79));

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 w = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), w.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), w.x),
            w.y
        );
    }

    vec2 wrap_delta(vec2 a, vec2 b) {
        return mod(a - b + 1.5 * MAP_SIZE, MAP_SIZE) - 0.5 * MAP_SIZE;
    }

    // Shoot a ray from the ground towards the eye in the local tangent plane.
    // The higher root of |p + z * travel| = radius * (1 - z/height)
    // is the visible roof. A negative result means we missed.
    float cone(vec2 p, vec2 travel, float radius, float height) {
        float slope = radius/height;
        float a = dot(travel,travel) - slope*slope;
        float b = dot(travel,p) + radius*slope;
        float c = dot(p,p) - radius*radius;
        float disc = b*b - a*c;
        if (disc < 0.0) return -1.0;
        float z = -c/(b + sqrt(disc) + 0.000001);
        if (z < 0.0 || z > height) return -1.0;
        return z;
    }

    vec3 settlement(vec3 ground, vec2 delta, vec2 travel, float seed, float now) {
        float r = length(delta);
        float lane = min(abs(delta.x+0.18*sin(delta.y*1.6)),abs(delta.y+0.18*sin(delta.x*1.6)));
        float plaza = min(abs(r-3.1),lane);
        ground = mix(ground,vec3(0.94,0.70,0.38), (1.0-smoothstep(0.14,0.26,plaza))*(1.0-smoothstep(4.0,6.8,r)));
        ground += vec3(1.0,0.44,0.07)*exp(-r*r*3.0)*(1.2+0.2*sin(now*12.0));
        float highest = 0.0;
        vec3 col = ground;
        for (int i=0; i<5; i++) {
            float angle = seed+float(i)*1.256637;
            vec2 p = delta-vec2(cos(angle),sin(angle))*3.05;
            if (length(p)>4.8) continue;
            vec2 shade = p-vec2(0.63,0.36);
            ground *= 0.52+0.48*smoothstep(0.76,1.18,length(shade));
            // Round plaster walls with oak trim and a front door.
            float z = cone(p,travel,0.79,10000.0);
            if (z>highest && z<1.1) {
                highest = z;
                vec2 wall = p+travel*z;
                col = vec3(1.0,0.86,0.61)*(0.82-wall.x*0.42);
                if (abs(wall.x)<0.20 && z<0.72) col = vec3(0.25,0.09,0.04);
                if (z<0.1 || z>0.88) col *= 0.52;
            }
            float roof = cone(p+travel,travel,1.12,1.36);
            if (roof>=0.0 && roof+1.0>highest) {
                highest = roof+1.0;
                vec2 normal = normalize(p+highest*travel);
                float light = 0.76-dot(normal,vec2(0.41,0.22));
                vec3 clay = mix(vec3(0.88,0.16,0.065),vec3(1.0,0.54,0.12),roof*0.7);
                if (i==2) clay = vec3(0.08,0.49,0.64);
                col = clay*light*(0.78+0.32*fract(roof*5.0));
                if (roof<0.08) col *= 0.38;
                if (roof>1.18) col = vec3(1.0,0.83,0.34);
            }
        }
        if (highest>0.0) return col;
        return ground;
    }

    vec4 eval_map_surface(vec2 mc, vec2 travel, float now, float detail_fade, out float is_water, out vec2 slope_xy) {
        vec2 tc = mc / MAP_SIZE;
        vec4 data = texture(u_tex_world, tc);
        float h = data.r;
        float river = data.g;

        // Finite-difference height gradient for crisp hill relief
        float eps = 1.0 / MAP_SIZE;
        float hL = texture(u_tex_world, tc - vec2(eps, 0.0)).r;
        float hR = texture(u_tex_world, tc + vec2(eps, 0.0)).r;
        float hU = texture(u_tex_world, tc - vec2(0.0, eps)).r;
        float hD = texture(u_tex_world, tc + vec2(0.0, eps)).r;
        slope_xy = vec2(hL - hR, hU - hD);

        float grain = noise2(mc * 1.45) * 0.65 + noise2(mc * 3.8) * 0.35;
        vec3 col;
        is_water = 0.0;

        if (h < SEA_LVL) {
            is_water = 1.0;
            float deep = clamp((SEA_LVL - h) / 0.24, 0.0, 1.0);
            vec3 shallow_c = vec3(0.18, 0.68, 0.78);
            vec3 mid_c = vec3(0.07, 0.36, 0.66);
            vec3 deep_c = vec3(0.03, 0.17, 0.42);
            col = deep < 0.35 ? mix(shallow_c, mid_c, deep / 0.35) : mix(mid_c, deep_c, (deep - 0.35) / 0.65);
            // Animated shoreline surf foam & gentle waves
            float wave = 0.5 + 0.5 * sin(mc.x * 0.8 + mc.y * 0.6 - now * 2.2 + grain * 3.0);
            float shore = exp(-max(SEA_LVL - h, 0.0) * 58.0);
            float foam = shore * smoothstep(0.35, 0.85, wave + shore * 0.5);
            col = mix(col, vec3(0.86, 0.96, 1.0), foam * 0.68);
            col += vec3(0.04, 0.09, 0.12) * wave * (1.0 - deep * 0.6) * detail_fade;
        } else {
            // Coastal beach -> lush emerald hills -> deep highland grass -> alpine rock -> snow
            if (h < SEA_LVL + 0.028) {
                float bt = smoothstep(SEA_LVL, SEA_LVL + 0.028, h);
                col = mix(vec3(0.88, 0.80, 0.56), vec3(0.68, 0.75, 0.44), bt);
            } else if (h < 0.71) {
                float gt = clamp((h - SEA_LVL - 0.028) / 0.24, 0.0, 1.0);
                vec3 bright_grass = vec3(0.59, 0.78, 0.22);
                vec3 deep_grass = vec3(0.15, 0.47, 0.24);
                col = mix(bright_grass, deep_grass, gt) * (0.88 + 0.22 * grain);
            } else if (h < 0.83) {
                float rt = (h - 0.71) / 0.12;
                col = mix(vec3(0.22, 0.44, 0.22), vec3(0.49, 0.45, 0.41), rt) * (0.88 + 0.24 * grain);
            } else if (h < 0.92) {
                col = vec3(0.51, 0.47, 0.43) * (0.86 + 0.26 * grain);
            } else {
                float st = smoothstep(0.91, 0.96, h);
                col = mix(vec3(0.54, 0.51, 0.48), vec3(0.95, 0.97, 1.0), st);
            }

            // Winding shimmering rivers carved through the hills
            float rv = smoothstep(0.44, 0.64, river);
            if (rv > 0.01) {
                float flow = 0.5 + 0.5 * sin(mc.x * 1.4 - mc.y * 1.1 - now * 3.4);
                vec3 river_col = mix(vec3(0.12, 0.48, 0.74), vec3(0.30, 0.76, 0.88), flow * 0.45 + 0.35);
                // Sandy/mossy riverbank edge
                float bank = smoothstep(0.30, 0.48, river) * (1.0 - rv);
                col = mix(col, vec3(0.52, 0.58, 0.34), bank * 0.6);
                col = mix(col, river_col, rv);
                is_water = max(is_water, rv);
            }

            // Crisp directional hill relief shading
            float hill_shade = clamp(1.0 + (slope_xy.x + slope_xy.y) * 5.5, 0.68, 1.22);
            col *= mix(hill_shade, 1.0, is_water);

        }
        // Project scenery after ground selection so roofs can cross a shoreline.
        if (detail_fade>0.05 && u_b.w<0.92) {
            vec3 bare = col;
            vec2 cell = floor(mc*0.5);
            vec2 local = mod(mc,2.0)-1.0;
            float highest = 0.0;
            // Look at neighbouring trunks too. Their tops can extend out of the cell.
            for (int j=0;j<4;j++) {
                vec2 offset = vec2(j%2,j/2)*sign(travel+vec2(0.00001));
                vec2 centre = cell+offset;
                float seed = hash12(mod(centre,128.0));
                if (seed>=texture(u_tex_world,(centre*2.0+1.0)/MAP_SIZE).a) continue;
                vec2 p = local-offset*2.0+vec2(hash12(mod(centre,128.0)+83.0),hash12(mod(centre,128.0)-23.0))*0.54-0.27;
                float radius = 0.51+seed*0.25;
                float shade = length(p-vec2(0.3,0.19));
                if (highest==0.0) col *= 0.52+0.48*smoothstep(0.38,0.76,shade);
                for (int tier=0;tier<2;tier++) {
                    float base = float(tier)*0.46;
                    float z = cone(p+base*travel,travel,radius-base*0.37,0.9);
                    if (z>=0.0 && z+base>highest) {
                        highest=z+base;
                        vec2 side = normalize(p+highest*travel);
                        col = mix(vec3(0.025,0.23,0.17),vec3(0.35,0.69,0.17),z+base*0.35)*(0.84-0.44*side.x);
                    }
                }
            }
            for (int vi=0;vi<10;vi++) {
                if (vi>=int(u_extra.z+0.5)) break;
                vec2 delta = wrap_delta(mc,u_villages[vi].xy);
                if (dot(delta,delta)<55.0)
                    col = settlement(col,delta,travel,u_villages[vi].w,now);
            }
            col = mix(col,bare,smoothstep(0.72,0.92,u_b.w));
        }
        return vec4(col, h);
    }

    vec3 space_bg(vec2 p, float now) {
        vec3 col = mix(vec3(0.012, 0.018, 0.048), vec3(0.020, 0.028, 0.068), uv.y);
        for (int layer = 0; layer < 2; layer++) {
            float sc = layer == 0 ? 175.0 : 92.0;
            vec2 g = p * (sc / 160.0) + vec2(float(layer) * 29.3, float(layer) * 51.7);
            vec2 c = floor(g);
            vec2 f = fract(g);
            float h = hash12(c + float(layer) * 11.7);
            if (h > (layer == 0 ? 0.974 : 0.988)) {
                vec2 ctr = vec2(hash12(c + 5.1), hash12(c + 19.8)) * 0.6 + 0.2;
                float d = length(f - ctr);
                float tw = 0.72 + 0.28 * sin(now * (1.6 + fract(h * 71.0) * 2.4) + h * 40.0);
                float sz = layer == 0 ? 0.11 : 0.15;
                float st = (exp(-d * d / (sz * sz)) * 0.75 + smoothstep(sz, 0.0, d) * 0.85) * tw;
                vec3 tint = mix(vec3(0.76, 0.87, 1.0), vec3(1.0, 0.91, 0.74), fract(h * 19.7));
                col += tint * st * (layer == 0 ? 0.72 : 1.0);
            }
        }
        return col;
    }

    void main() {
        float now = u_a.x;
        vec2 focus = u_a.yz;
        float K = u_a.w;
        bool bend = u_b.x > 0.5;
        bool show_edge = u_b.y > 0.5;
        float focal = u_b.z;

        float fy = u_cam.x;
        float fz = u_cam.y;
        float uy = u_cam.z;
        float uz = u_cam.w;
        float cam_y = u_cam2.x;
        float cam_z = u_cam2.y;
        float horizon = u_cam2.z;
        float haze_amount = u_cam2.w;
        float cam_len = u_extra.x;
        float ring_r = u_extra.y;
        float cc = cam_y * cam_y + cam_z * cam_z;

        vec2 p = uv * vec2(160.0, 100.0);

        // Crisp 960x600 Flat-Map Minimap Inset in bottom-left corner (x: 3..41, y: 59..97)
        vec2 mini_lo = vec2(3.0, 59.0);
        vec2 mini_sz = vec2(38.0, 38.0);
        vec2 mini_hi = mini_lo + mini_sz;
        if (p.x >= mini_lo.x - 1.2 && p.x <= mini_hi.x + 1.2 && p.y >= mini_lo.y - 1.2 && p.y <= mini_hi.y + 1.2) {
            bool inside = (p.x >= mini_lo.x && p.x <= mini_hi.x && p.y >= mini_lo.y && p.y <= mini_hi.y);
            if (!inside) {
                vec3 frame_col = show_edge ? vec3(0.95, 0.52, 0.16) : vec3(0.32, 0.46, 0.70);
                color = vec4(frame_col * 0.75, 1.0);
                return;
            }
            vec2 mf = (p - mini_lo) / mini_sz;
            vec2 mc = mf * MAP_SIZE;
            float mw = 0.0;
            vec2 ms = vec2(0.0);
            vec3 mcol = eval_map_surface(mc, vec2(0.0), now, 0.35, mw, ms).rgb * 0.90;

            // Subtle map grid lines
            vec2 gline = abs(fract(mf * 4.0) - 0.5);
            float grid_m = smoothstep(0.47, 0.5, max(gline.x, gline.y));
            mcol = mix(mcol, vec3(0.75, 0.88, 1.0), grid_m * 0.14);

            // Wrap-around distance from focus
            vec2 d_wrap = wrap_delta(mc, focus);
            float dist_m = length(d_wrap);

            // Highlight orange wrap border when show_edge is on
            if (show_edge) {
                float eb = min(min(mf.x, 1.0 - mf.x), min(mf.y, 1.0 - mf.y));
                float e_glow = 1.0 - smoothstep(0.015, 0.045, eb);
                mcol = mix(mcol, vec3(1.0, 0.50, 0.14), e_glow);
            }

            // Visible horizon circle wrapping smoothly across the torus edges
            float ring_line = 1.0 - smoothstep(1.2, 3.0, abs(dist_m - ring_r));
            mcol = mix(mcol, vec3(0.96, 0.99, 1.0), ring_line * 0.95);
            // Soft fill tint inside the visible area
            if (dist_m < ring_r) mcol += vec3(0.04, 0.08, 0.12);

            // Focus crosshair & glowing coral dot
            float dot_core = 1.0 - smoothstep(3.2, 5.2, dist_m);
            float dot_ring = 1.0 - smoothstep(5.2, 7.0, dist_m);
            mcol = mix(mcol, vec3(1.0, 0.96, 0.90), dot_ring * 0.9);
            mcol = mix(mcol, vec3(1.0, 0.24, 0.34), dot_core);

            // Crisp dark inner hairline
            float inner_b = min(min(mf.x, 1.0 - mf.x), min(mf.y, 1.0 - mf.y));
            mcol *= smoothstep(0.0, 0.025, inner_b) * 0.2 + 0.8;
            color = vec4(clamp(mcol, 0.0, 1.0), 1.0);
            return;
        }

        // Main 3D camera ray
        vec2 sc = vec2((p.x - 80.0) / focal, (50.0 - p.y) / focal);
        vec3 ray = normalize(vec3(sc.x, fy + uy * sc.y, fz + uz * sc.y));

        bool hit = false;
        vec2 mc = vec2(0.0);
        vec3 n = vec3(0.0, 0.0, 1.0);
        float along = 0.0;

        if (bend) {
            float bb = cam_y * ray.y + cam_z * ray.z;
            float disc = bb * bb - (cc - 1.0);
            if (disc > 0.0 && bb < 0.0) {
                float t = -bb - sqrt(disc);
                n = vec3(ray.x * t, cam_y + ray.y * t, cam_z + ray.z * t);
                float s = length(n.xy);
                float arc = atan(s, n.z) * K;
                float scl = s > 0.00001 ? arc / s : K;
                mc = vec2(focus.x + n.x * scl, focus.y - n.y * scl);
                hit = true;
                along = t;
            }
        } else {
            if (ray.z < -0.0002) {
                float t = (1.0 - cam_z) / ray.z;
                mc = vec2(focus.x + ray.x * t * K, focus.y - (cam_y + ray.y * t) * K);
                hit = true;
                along = t;
            }
        }

        vec3 col;
        if (hit) {
            float detail_fade = 1.0 - smoothstep(0.4, 2.2, along * K / 95.0);
            float is_water = 0.0;
            vec2 slope_xy = vec2(0.0);
            vec3 tangent = ray - n*dot(ray,n);
            vec2 travel = vec2(-tangent.x,tangent.y)/max(0.5,-dot(ray,n));
            vec4 surf = eval_map_surface(mc, travel, now, detail_fade, is_water, slope_xy);
            vec3 albedo = surf.rgb;

            // Perturb surface normal gently for water shimmer
            vec3 n_lit = n;
            if (is_water > 0.2) {
                float w1 = sin(mc.x * 1.9 + now * 2.6) * cos(mc.y * 1.7 - now * 2.1);
                float w2 = cos(mc.x * 3.1 - mc.y * 2.8 + now * 3.3);
                n_lit = normalize(n + vec3(w1, w2, 0.0) * 0.045 * is_water);
            }

            float ndl = dot(n_lit, SUN_DIR);
            float day = smoothstep(-0.22, 0.30, ndl);
            float lit = 0.10 + 0.96 * day * (0.58 + 0.42 * clamp(ndl, 0.0, 1.0));
            float dusk = day * (1.0 - day) * 4.0;
            col = albedo * lit + vec3(0.18, 0.07, 0.03) * dusk * day + vec3(0.010, 0.018, 0.045);

            // Sun specular glint on ocean & winding rivers
            if (is_water > 0.1) {
                vec3 hv = normalize(SUN_DIR - ray);
                float spec = pow(max(dot(n_lit, hv), 0.0), 42.0) * 0.55
                           + pow(max(dot(n_lit, hv), 0.0), 140.0) * 0.75;
                col += vec3(1.0, 0.94, 0.78) * spec * day * is_water;
            }

            // Rayleigh blue atmosphere limb & horizon haze
            float facing = clamp(-dot(n, ray), 0.0, 1.0);
            float rim0 = 1.0 - facing;
            float rim = rim0 * rim0 * rim0;
            float atmo_glow = rim * (0.22 + 0.78 * day);
            vec3 atmo_col = mix(vec3(0.28, 0.56, 1.0), vec3(0.56, 0.80, 1.0), rim0);
            col = mix(col, atmo_col, clamp(atmo_glow * 0.72, 0.0, 0.82));

            // Wind carries broken cloud banks across the globe at orbital scale.
            float clouds = noise2(mc*0.037+now*0.04)+0.4*noise2(mc*0.119+now*0.075);
            col = mix(col,vec3(0.98,0.98,1.0)*lit,smoothstep(0.86,1.23,clouds)*smoothstep(0.48,1.0,u_b.w)*0.82);

            // Glowing orange wrap-around tile edge line when toggled on
            if (show_edge) {
                float w = 0.45 + 0.32 * along * K / 42.0;
                vec2 wm = mod(mc, MAP_SIZE);
                float dist_edge = min(min(wm.x, MAP_SIZE - wm.x), min(wm.y, MAP_SIZE - wm.y));
                float line_a = 1.0 - smoothstep(w * 0.5, w * 1.15, dist_edge);
                float halo_a = exp(-dist_edge / max(w * 2.5, 0.8)) * 0.45;
                col = mix(col, vec3(1.0, 0.48, 0.10), clamp(line_a + halo_a, 0.0, 1.0));
            }
        } else {
            col = space_bg(p, now);
            float air = 0.0;
            if (bend) {
                float bb = cam_y * ray.y + cam_z * ray.z;
                float near_r2 = bb < 0.0 ? (cc - bb * bb) : cc;
                float gap = (sqrt(max(near_r2, 1.0)) - 1.0) / 0.048;
                float a0 = 1.0 / (1.0 + gap * gap);
                air = a0 * a0;
                vec3 q = bb < 0.0 ? vec3(-ray.x * bb, cam_y - ray.y * bb, cam_z - ray.z * bb) : vec3(0.0, cam_y, cam_z);
                float lit = clamp(0.22 + 1.25 * dot(normalize(q), SUN_DIR), 0.0, 1.0);
                air *= lit;
            } else {
                float hh = clamp(ray.z / 0.42, 0.0, 1.0);
                air = (1.0 - hh) * (1.0 - hh);
            }
            float sky = 0.0;
            if (haze_amount > 0.0) {
                float elev = bend ? (ray.y * cam_y + ray.z * cam_z) / cam_len : ray.z;
                float from_e = bend ? horizon : 0.0;
                float k = 1.0 - clamp((elev - from_e) / 0.72, 0.0, 1.0);
                sky = k * k * haze_amount;
            }
            float atmo = clamp(max(air, sky), 0.0, 1.0);
            vec3 sky_c = mix(vec3(0.11, 0.27, 0.64), vec3(0.52, 0.78, 1.0), atmo);
            col = mix(col, sky_c, atmo);
            col += vec3(0.18, 0.45, 0.95) * air * 0.45;
        }

        // Subtle drop shadow around minimap box on the main canvas
        vec2 dm = max(mini_lo - 1.2 - p, p - (mini_hi + 1.2));
        float box_d = length(max(dm, vec2(0.0)));
        if (box_d > 0.0 && box_d < 3.5) {
            col *= 0.55 + 0.45 * smoothstep(0.0, 3.5, box_d);
        }

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    a: float4,
    b: float4,
    cam: float4,
    cam2: float4,
    extra: float4,
    villages: float4[10],
}

var effect = gfx::Pipeline { 0 };
var world_tex = gfx::Texture { 0 };
var world_smp = gfx::Sampler { 0 };
var built = false;

var heights: f64[65536] = [0.0; 65536];
var map_rgba: u8[262144] = [0; 262144];
var village_x: f64[10] = [0.0; 10];
var village_y: f64[10] = [0.0; 10];
var village_seed: f64[10] = [0.0; 10];
var village_count = 0;

var focus_x = 70.0;
var focus_y = 120.0;
var manual = false;
var last_zoom = -1.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3.0 - 2.0 * tx);
    let uy = ty * ty * (3.0 - 2.0 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn terrain(x: i64, y: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var n = 4;
    for o in 5 {
        let s = n / 256.0;
        sum = sum + amp * noise(x * s, y * s, n, o);
        total = total + amp;
        amp = amp * 0.52;
        n = n * 2;
    }
    return clamp((sum / total - 0.5) * 2.25 + 0.5, 0.0, 1.0);
}

fn river_field(x: i64, y: i64) -> f64 {
    let n1 = noise(x * (4.0 / 256.0), y * (4.0 / 256.0), 4, 21);
    let n2 = noise(x * (8.0 / 256.0), y * (8.0 / 256.0), 8, 22);
    let n3 = noise(x * (16.0 / 256.0), y * (16.0 / 256.0), 16, 23);
    let v = n1 * 0.58 + n2 * 0.28 + n3 * 0.14;
    return 1.0 - clamp(abs(v - 0.50) * 19.0, 0.0, 1.0);
}

fn forest_field(x: i64, y: i64) -> f64 {
    let n1 = noise(x * (8.0 / 256.0), y * (8.0 / 256.0), 8, 31);
    let n2 = noise(x * (16.0 / 256.0), y * (16.0 / 256.0), 16, 32);
    return clamp((n1 * 0.65 + n2 * 0.35 - 0.35) * 2.2, 0.0, 1.0);
}

fn cell(x: i64, y: i64) -> i64 { (((y % SIZE) + SIZE) % SIZE) * SIZE + ((x % SIZE) + SIZE) % SIZE }

fn build_world() {
    for y in SIZE {
        for x in SIZE {
            let h = terrain(x, y);
            heights[cell(x, y)] = h;
        }
    }

    // Place scenic villages on lush hills away from coasts and from each other
    village_count = 0;
    for i in 450 {
        if village_count >= 10 { break; }
        let x = (lattice(i, 1, SIZE, 41) * SIZE) as i64;
        let y = (lattice(i, 2, SIZE, 42) * SIZE) as i64;
        let h = heights[cell(x, y)];
        let rv = river_field(x, y);
        var clear = true;
        for j in village_count {
            let dx = abs(x - village_x[j]);
            let dy = abs(y - village_y[j]);
            let wx = min(dx, SIZE - dx);
            let wy = min(dy, SIZE - dy);
            if wx * wx + wy * wy < 40.0 * 40.0 { clear = false; }
        }
        if clear && h > SEA + 0.07 && h < 0.68 && rv < 0.35 {
            village_x[village_count] = x as f64;
            village_y[village_count] = y as f64;
            village_seed[village_count] = lattice(i, 5, SIZE, 45) * 6.283;
            village_count = village_count + 1;
        }
    }

    // Pack toroidal height, river, and forest channels into the RGBA8 texture
    for y in SIZE {
        for x in SIZE {
            let c = cell(x, y);
            let h = heights[c];
            var rv = 0.0;
            if h >= SEA - 0.01 && h < 0.74 {
                rv = river_field(x, y) * smoothstep(0.74, 0.56, h);
            }
            var fr = 0.0;
            if h > SEA + 0.05 && h < 0.76 && rv < 0.35 {
                fr = forest_field(x, y);
            }
            // Clear forest directly on village plazas
            for j in village_count {
                let dx = abs(x - village_x[j]);
                let dy = abs(y - village_y[j]);
                let wx = min(dx, SIZE - dx);
                let wy = min(dy, SIZE - dy);
                if wx * wx + wy * wy < 4.5 * 4.5 { fr = 0.0; }
            }
            let i = c * 4;
            map_rgba[i] = clamp(h * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 1] = clamp(rv * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 2] = 0;
            map_rgba[i + 3] = clamp(fr * 255.0, 0.0, 255.0) as u8;
        }
    }

    // Start beside the village with the most surrounding grassland
    var best = 0;
    var best_score = -1;
    for i in village_count {
        var score = 0;
        let vx = village_x[i] as i64;
        let vy = village_y[i] as i64;
        for dy in 21 {
            for dx in 21 {
                let h = heights[cell(vx + dx * 2 - 20, vy + dy * 2 - 20)];
                if h > SEA + 0.04 && h < 0.70 { score = score + 1; }
            }
        }
        if score > best_score { best_score = score; best = i; }
    }
    if village_count > 0 {
        focus_x = (village_x[best] - 2.0 + SIZE) % SIZE;
        focus_y = (village_y[best] + 1.8 + SIZE) % SIZE;
    }
}

fn auto_zoom(time: f64) -> f64 {
    let t = time % 16.0;
    if t < 3.0 { return 0.0; }
    if t < 8.0 { return smoothstep(0.0, 1.0, (t - 3.0) / 5.0); }
    if t < 11.0 { return 1.0; }
    return 1.0 - smoothstep(0.0, 1.0, (t - 11.0) / 5.0);
}

export "flat-to-planet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        build_world();
        effect = screen_shader(PLANET_FS);
        world_tex = gfx::texture2d(SIZE, SIZE);
        world_smp = gfx::sampler(gfx::LINEAR, gfx::REPEAT);
        gfx::update_texture(world_tex, map_rgba[..]);
        built = true;
    }

    let bend = toggle("bend");
    let show_edge = toggle("edge");
    let slider = number_control("zoom", 0);
    if slider != last_zoom && last_zoom >= 0.0 { manual = true; }
    last_zoom = slider;
    let zoom = if manual { slider } else { auto_zoom(time) };

    var vx = 3.0 + 2.0 * sin(time * 0.21);
    var vy = 1.2 * cos(time * 0.13);
    if hover {
        vx = (px - 80.0) / 80.0 * 16.0;
        vy = (py - 50.0) / 50.0 * 16.0;
    }
    let step_dt = min(dt, 0.05);
    focus_x = (focus_x + vx * step_dt + SIZE) % SIZE;
    focus_y = (focus_y + vy * step_dt + SIZE) % SIZE;

    let pitch = mix(NEAR_PITCH, PI / 2.0, smoothstep(0.1, 0.9, zoom));
    let focal = mix(NEAR_FOCAL, FAR_FOCAL, smoothstep(0.0, 1.0, zoom));
    let K = NEAR_K * pow(FAR_K / NEAR_K, smoothstep(0.0, 1.0, zoom));
    let dist = NEAR_DIST * pow(FAR_DIST / NEAR_DIST, zoom);
    let fy = cos(pitch);
    let fz = -sin(pitch);
    let uy = sin(pitch);
    let uz = cos(pitch);
    let cam_y = -fy * dist;
    let cam_z = 1.0 - fz * dist;
    let cc = cam_y * cam_y + cam_z * cam_z;
    let cam_len = sqrt(cc);
    let altitude = cam_len - 1.0;
    let horizon = -sqrt(max(1.0 - 1.0 / cc, 0.0));
    let haze_amount = 1.0 - smoothstep(0.25, 1.0, altitude);
    let ring = K * acos(min(1.0, 1.0 / cam_len));

    var v_arr = [float4 { 0.0, 0.0, 0.0, 0.0 }; 10];
    for i in village_count {
        v_arr[i] = float4 { village_x[i] as f32, village_y[i] as f32, 3.5, village_seed[i] as f32 };
    }

    let pack = Numbers {
        float4 { time as f32, focus_x as f32, focus_y as f32, K as f32 },
        float4 { if bend { 1.0 } else { 0.0 }, if show_edge { 1.0 } else { 0.0 }, focal as f32, zoom as f32 },
        float4 { fy as f32, fz as f32, uy as f32, uz as f32 },
        float4 { cam_y as f32, cam_z as f32, horizon as f32, haze_amount as f32 },
        float4 { cam_len as f32, ring as f32, village_count as f32, 0.0 },
        v_arr,
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, world_tex, world_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    label("FLAT TORUS", 3.5, 53.5, "#cde4ff", 3.4);
}
