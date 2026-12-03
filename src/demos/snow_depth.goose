namespace snow_depth_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let PRE = 300;          // the world runs 10 seconds before the lesson starts, so the first frame has trails
let GX = 80.0;          // the generator
let GY = 50.0;
let PEOPLE = 16;
let NODES = 11;
let SNOWH = 5.0;        // a snow depth of 1 is this many cells tall
let TILT = 1.0;         // the camera looks from the south: one cell of height lifts a point this far up the screen
let WALL = 10.0;        // house walls are this tall, and the roof ridge rises RIDGE above them
let RIDGE = 2.0;


// The picture is drawn by a fragment shader, a small program the graphics card runs for every
// pixel. The people, heat and snowfall stay on the CPU and keep editing the depth map. Each
// frame the map is uploaded as a texture. The shader reads it as a landscape: it looks along
// each pixel's line of sight until it hits the snow, then lights that spot from a low sun.
let SNOW = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scn;        // time, simulation tick, depth and shadows on, snow on the roof of building 4
        vec4 roofs4;     // snow on the roofs of buildings 0 to 3
        vec4 crowd[16];  // each person: feet x, feet y, height of the snow round them, walking phase (0 = standing)
        vec4 crowd2[16]; // each person: heading cos, heading sin, how hard they push through snow (0 to 1), coat and tool
    };
    // The depth map. The CPU keeps it and uploads it every frame. The graphics card blends the
    // four nearest cells for us, so the snow surface is smooth instead of square.
    layout(set = 2, binding = 0) uniform sampler2D depth_map;
    // Buildings, the generator and the piles never change, so they sit in a second height map that
    // is made once. Red is the height, green says what it is. Both are bound twice: blended, to
    // march through, and unblended, to read what the thing is.
    layout(set = 2, binding = 1) uniform sampler2D built_map;
    layout(set = 2, binding = 2) uniform sampler2D kind_map;

    // Everything works in map cells, (0, 0) top left to (160, 100) bottom right. Height is in cells too.
    const vec2 GEN = vec2(80.0, 50.0);  // the generator
    const float SNOWH = 5.0;    // a snow depth of 1 is this many cells tall
    const float TILT = 1.0;     // the camera looks from the south: one cell of height lifts a point this far up the screen
    const float TOP = 21.0;     // the tallest thing in the scene
    const float WALL = 10.0;
    const float RIDGE = 2.0;
    const float PS = 1.35;     // how much bigger than a unit person the people are drawn
    // The sun is low in the south west: it sits in the direction TOSUN on the ground, and climbs
    // half a cell for every cell you walk toward it. SUN is the same direction as a unit vector.
    const vec2 TOSUN = vec2(-0.8, 0.6);
    const vec3 SUN = vec3(-0.716, 0.537, 0.447);
    const vec3 SUNCOL = vec3(1.0, 0.8, 0.62) * 1.35;
    const vec3 SKY = vec3(0.15, 0.22, 0.43);
    // The five buildings: x, north edge, width and depth of the footprint on the ground.
    const vec4 HOUSE[5] = vec4[5](
        vec4(22.0, 28.0, 22.0, 9.0), vec4(112.0, 26.0, 24.0, 9.0), vec4(22.0, 67.0, 20.0, 9.0),
        vec4(116.0, 67.0, 22.0, 9.0), vec4(66.0, 18.0, 18.0, 9.0));
    const vec3 COAT[4] = vec3[4](vec3(0.17, 0.2, 0.34), vec3(0.5, 0.22, 0.16), vec3(0.2, 0.32, 0.4), vec3(0.34, 0.22, 0.36));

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

    // ---- The height maps ----

    // The depth map between the cells. Red and green hold the depth as two bytes, coarse and fine:
    // blending each byte on its own still gives the blended depth. Blue is 1 where there is snow.
    vec4 map_at(vec2 p) {
        return textureLod(depth_map, p / vec2(160.0, 100.0), 0.0);
    }
    float depth_of(vec4 m) {
        return (m.r + m.g / 255.0) * 1.2;
    }
    // How tall the snow stands at ground point p.
    float snow_h(vec2 p) {
        return depth_of(map_at(p)) * SNOWH;
    }
    // How tall the buildings, generator and piles stand there (0 on open ground), and which one it is.
    float built_h(vec2 p) {
        return textureLod(built_map, p / vec2(160.0, 100.0), 0.0).r * 24.0;
    }
    int kind_at(vec2 p) {
        return int(textureLod(kind_map, p / vec2(160.0, 100.0), 0.0).g * 255.0 / 16.0 + 0.5);
    }  // 0 nothing, 1 to 5 a house, 6 the generator, 7 a chimney, 8 to 11 a pile

    // The height of everything at p: whichever is taller, the snow or the thing standing in it.
    float world_h(vec2 p) {
        return max(snow_h(p), built_h(p));
    }

    // The surface the light sees: the snow, plus faint wind ripples where there is snow.
    float surf_h(vec2 p) {
        float d = depth_of(map_at(p));
        float ripple = 0.5 + 0.25 * sin(p.x * 0.11 + 2.0 * sin(p.y * 0.07)) + 0.25 * sin(p.y * 0.19 + p.x * 0.05 + 1.0);
        // Fine wind ripples, a shading detail only: little ridges across the wind, 3 cells apart.
        float fine = 0.035 * sin(p.x * 1.7 + 4.0 * vnoise(p * 0.25));
        return max(d * SNOWH + (clamp(ripple, 0.0, 1.0) - 0.5) * 0.25 * min(d * 4.0, 1.0) + fine * min(d * 4.0, 1.0), built_h(p));
    }

    // Which way the surface faces: compare the height a little to each side of the point.
    vec3 normal_at(vec2 g) {
        float e = 1.1;
        float dx = surf_h(g + vec2(e, 0.0)) - surf_h(g - vec2(e, 0.0));
        float dy = surf_h(g + vec2(0.0, e)) - surf_h(g - vec2(0.0, e));
        return normalize(vec3(-dx, -dy, 2.0 * e));
    }

    // ---- The relief march ----

    // A pixel at screen spot s looks at the ground at s.y plus the height times TILT: the higher a
    // point is, the further up the screen it appears. So walk down the line of sight from the top,
    // 72 steps. At each height ask where the ground would be, and stop at the first step that is
    // below the surface. Four halvings then pin the hit down. Near banks hide what is behind them,
    // trench walls show their faces, and buildings get real walls. Returns ground x, ground y, height.
    vec3 march(vec2 s) {
        float hr_prev = TOP;
        for (int i = 1; i <= 72; i++) {
            float hr = TOP * (1.0 - float(i) / 72.0);
            if (hr - world_h(vec2(s.x, s.y + hr * TILT)) <= 0.0) {
                float hi = hr_prev, lo = hr;
                for (int k = 0; k < 4; k++) {
                    float mid = 0.5 * (hi + lo);
                    if (mid - world_h(vec2(s.x, s.y + mid * TILT)) > 0.0) hi = mid; else lo = mid;
                }
                float hh = 0.5 * (hi + lo);
                return vec3(s.x, s.y + hh * TILT, hh);
            }
            hr_prev = hr;
        }
        return vec3(s.x, s.y, 0.0);
    }

    // ---- Shadows ----

    // The shadow march: walk from a point toward the sun in 32 steps that grow longer. The sun's ray
    // climbs half a cell per cell, so if the snow or a building is higher than the ray at some
    // step, the sun is blocked. The edge is soft, and gets softer the further the blocker is.
    float sun_shadow(vec2 p, float h) {
        float lit = 1.0;
        float jitter = hash(gl_FragCoord.xy) - 0.5;  // a little noise per pixel turns banding into grain
        for (int i = 0; i < 32; i++) {
            float t = 0.3 + float(i) * 0.35 + float(i * i) * 0.022 + jitter * (0.35 + 0.044 * float(i));
            float above = h + 0.5 * t - world_h(p + TOSUN * t);
            lit = min(lit, clamp(0.5 + 0.5 * above / (0.5 + 0.1 * t), 0.0, 1.0));
            if (lit < 0.02) break;
        }
        return lit;
    }

    // Each person throws a thin shadow away from the sun, over the snow.
    float people_shadow(vec2 g) {
        float s = 0.0;
        for (int i = 0; i < 16; i++) {
            vec2 d = g - crowd[i].xy;
            float along = dot(d, -TOSUN);
            float across = abs(dot(d, vec2(TOSUN.y, -TOSUN.x)));
            s = max(s, smoothstep(-0.5, 0.3, along) * (1.0 - smoothstep(3.0, 8.0, along)) * (1.0 - smoothstep(0.3, 0.9, across)));
        }
        return s;
    }

    // Lamplight from the generator and from the windows of every building.
    float lamps(vec2 p, float time) {
        float flick = 0.88 + 0.12 * sin(time * 9.0) * sin(time * 5.3 + 1.0) + 0.04 * sin(time * 23.0);
        float windows = 0.0;
        for (int i = 0; i < 5; i++) windows = max(windows, light_at(p, HOUSE[i].xy + vec2(HOUSE[i].z * 0.5, HOUSE[i].w + 3.0), 17.0));
        return light_at(p, GEN, 50.0) * flick * 0.9 + windows * 0.8;
    }

    // ---- Things people built ----

    // A roof: shingles, with snow that thins toward the eaves and where the generator warms it.
    vec3 roof_albedo(vec2 g, int k, vec3 n) {
        vec4 h = HOUSE[k];
        vec2 q = g - h.xy;
        float amount = k < 4 ? roofs4[k] : scn.w;
        float blob = 0.5 + 0.5 * sin(g.x * 0.7 + 3.0 * sin(g.y * 0.5));
        float clump = clamp((vnoise(g * 1.2 + vec2(3.0, 7.0)) - 0.5) * 1.6 + 0.5, 0.0, 1.0);
        float cover = amount * 1.25 - (0.6 * clump + 0.4 * blob) * 0.85;
        if (q.x < 1.0 || q.x > h.z - 1.0 || q.y < 0.7 || q.y > h.w - 0.7) cover -= 0.5;
        vec3 shingle = (q.y < h.w * 0.5 ? vec3(0.42, 0.3, 0.27) : vec3(0.25, 0.17, 0.2)) * (0.85 + 0.15 * sin(q.y * 3.0));
        return mix(shingle, vec3(0.92, 0.95, 1.0) * (0.9 + 0.1 * vnoise(g * 2.3)), smoothstep(0.15, 0.4, cover));
    }

    // A front wall: planks, two lit windows and a door in the middle. u is across the wall, v is up it.
    // Returns the colour; the windows also give out light (glow).
    vec3 wall_albedo(float u, float v, float w, out vec3 glow) {
        glow = vec3(0.0);
        bool door = abs(u - w * 0.5) < 1.6 && v < 6.2;
        bool window = (abs(u - 4.0) < 1.5 || abs(u - (w - 4.0)) < 1.5) && v > 5.2 && v < 7.8;
        if (window) { glow = vec3(1.0, 0.7, 0.32); return vec3(0.1); }
        if (door) return vec3(0.04, 0.03, 0.045);
        float plank = 0.8 + 0.2 * sin(u * 4.0 + sin(v * 0.7) * 2.0);
        return v > 8.6 ? vec3(0.1, 0.075, 0.09) : vec3(0.23, 0.17, 0.2) * plank;
    }

    // ---- People ----

    float box(vec2 p, vec2 b, float r) {
        vec2 d = abs(p) - b + r;
        return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
    }
    // Distance to a thick line from a to b.
    float seg(vec2 p, vec2 a, vec2 b, float r) {
        vec2 pa = p - a, ba = b - a;
        return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - r;
    }
    float cover_of(float sd) { return 1.0 - smoothstep(-0.12, 0.12, sd); }  // a soft edge about one pixel wide
    // Paint a shape over what is there: colour and coverage.
    vec4 paint(vec4 base, vec3 c, float cover) {
        return vec4(mix(base.rgb, c, cover), max(base.a, cover));
    }

    // One person seen from the south, as a flat cut-out standing upright: q is the sideways offset
    // and the height above their feet, in cells. Returns colour and coverage. Phase 0 is standing.
    // dir is the way they are heading, push is how hard they are working through deep snow (0 to 1):
    // pushing, they lean into it and heave themselves up and down with each stride.
    vec4 person(vec2 q, int style, float phase, vec2 dir, float push) {
        float swing = phase > 0.5 ? sin(phase) : 0.0;
        q.x -= push * 0.14 * dir.x * max(q.y - 2.0, 0.0);
        q.y -= (0.12 + 0.35 * push) * abs(swing);
        vec3 coat = COAT[style];
        float sgn = dir.x >= 0.0 ? 1.0 : -1.0;
        vec4 c = vec4(0.0);
        // A pack on the back for some, a shovel or a pick in the hand for others.
        if (style == 1 || style == 3) {
            vec2 at = vec2(-sgn * (0.75 + 0.3 * abs(dir.x)), 3.9);
            c = paint(c, vec3(0.36, 0.26, 0.15), cover_of(box(q - at, vec2(0.6, 1.0), 0.3)));
        }
        // Legs, then the coat with a belt, then arms ending in mittens.
        c = paint(c, vec3(0.1, 0.1, 0.14), max(cover_of(box(q - vec2(-0.45 + 0.3 * swing, 1.3), vec2(0.42, 1.3), 0.2)), cover_of(box(q - vec2(0.45 - 0.3 * swing, 1.3), vec2(0.42, 1.3), 0.2))));
        float body = cover_of(box(q - vec2(0.0, 3.7), vec2(1.05, 1.45), 0.55));
        c = paint(c, coat * (1.0 - 0.4 * (1.0 - smoothstep(0.1, 0.2, abs(q.y - 3.0)))), body);
        vec2 hand_l = vec2(-1.3, 2.7 + 0.5 * swing), hand_r = vec2(1.3, 2.7 - 0.5 * swing);
        c = paint(c, coat * 0.75, max(cover_of(seg(q, vec2(-1.1, 4.5), hand_l, 0.3)), cover_of(seg(q, vec2(1.1, 4.5), hand_r, 0.3))));
        c = paint(c, vec3(0.12, 0.1, 0.1), max(cover_of(length(q - hand_l) - 0.36), cover_of(length(q - hand_r) - 0.36)));
        // A scarf, a hood with a pale fur rim, and the face looking out of it.
        c = paint(c, vec3(0.78, 0.3, 0.24) * (0.8 + 0.1 * float(style)), cover_of(box(q - vec2(0.0, 4.95), vec2(0.8, 0.28), 0.22)));
        float hood = cover_of(length(q - vec2(0.0, 5.75)) - 0.92);
        c = paint(c, vec3(0.86, 0.8, 0.72), hood);
        c = paint(c, coat * 0.85, cover_of(length(q - vec2(0.0, 5.7)) - 0.74));
        c = paint(c, vec3(0.9, 0.72, 0.6), cover_of(length(q - vec2(0.0, 5.55)) - 0.5));
        c = paint(c, vec3(0.2, 0.14, 0.12), cover_of(box(q - vec2(0.0, 5.7), vec2(0.4, 0.08), 0.05)));  // the eyes, a dark line
        if (style == 0) {
            // Shovel: a wooden handle with a blade on top, held in the right hand.
            c = paint(c, vec3(0.45, 0.33, 0.2), cover_of(seg(q, hand_r + vec2(0.0, 0.0), vec2(1.9 + 0.3 * swing, 6.9), 0.12)));
            c = paint(c, vec3(0.6, 0.63, 0.7), cover_of(box(q - vec2(1.95 + 0.3 * swing, 7.2), vec2(0.5, 0.4), 0.1)));
        } else if (style == 2) {
            // Pick: a handle with a metal head across the top.
            c = paint(c, vec3(0.45, 0.33, 0.2), cover_of(seg(q, hand_r, vec2(1.8 + 0.3 * swing, 6.6), 0.12)));
            c = paint(c, vec3(0.55, 0.58, 0.66), cover_of(seg(q, vec2(1.0 + 0.3 * swing, 6.8), vec2(2.7 + 0.3 * swing, 6.5), 0.16)));
        }
        return c;
    }

    // Snow kicked up in front of someone breaking a fresh trail: puffs and flying grains thrown up
    // from the snow line. wl is the height of that line above their feet. Returns coverage, and
    // in shade how high in the cloud we are (0 low, 1 high) so the lower part can fall into shadow.
    float plume(vec2 q, vec2 dir, float push, float phase, float wl, out float shade) {
        float a = 0.0;
        shade = 0.0;
        for (int k = 0; k < 6; k++) {
            float fk = float(k);
            float rise = 0.25 + 0.55 * fract(phase * 0.16 + fk * 0.37);   // each puff climbs and is replaced
            float x = dir.x * (1.2 + 0.4 * fk) + (fk - 2.5) * 0.45 * (1.0 - abs(dir.x));
            float y = wl + 0.4 + rise * 2.6;
            float c = cover_of(length(q - vec2(x, y)) - (1.25 - 0.7 * rise - 0.07 * fk));
            if (c > a) { a = c; shade = rise; }
        }
        return a * smoothstep(0.35, 0.7, push);
    }

    // ---- Depth and shadows on: the oblique view ----

    // Light and colour for the spot a line of sight hit. s is the screen spot, hit its march result.
    vec3 relief_shade(vec2 s, vec3 hit, float amb) {
        vec2 g = hit.xy;
        float hh = hit.z;
        float time = scn.x;
        float pulse = 0.85 + 0.15 * sin(time * 6.0) * sin(time * 3.7);

        // What did the line of sight hit? Terrain, or a thing people built, and for a house, wall or roof?
        int kind = 0;
        vec2 probe = g + vec2(0.0, -0.4);
        if (hh > snow_h(g) + 0.3) {
            kind = kind_at(g);
            if (kind == 0) kind = kind_at(probe);
        }
        float top = max(built_h(g), built_h(probe));
        bool wall = kind > 0 && kind < 8 && hh < top - 0.45;
        vec3 n = normal_at(g);
        if (wall) n = kind == 6 ? vec3(normalize(g - GEN), 0.0) : vec3(0.0, 1.0, 0.0);

        // Colour of the surface (albedo) and light it gives out (glow).
        float d = depth_of(map_at(g));
        vec3 albedo;
        vec3 glow = vec3(0.0);
        bool snowy = false;
        float wet = 0.0;
        if (kind == 0) {
            // Bare ground is wet trodden mud; a little snow turns it to grey slush; deeper snow is white.
            float clump = vnoise(g * 3.1 + 7.0);
            vec3 mud = mix(vec3(0.19, 0.155, 0.15), vec3(0.15, 0.13, 0.145), vnoise(g * 0.7)) * (0.92 + 0.16 * clump);
            vec3 slush = vec3(0.5, 0.52, 0.6) * (0.8 + 0.4 * clump);
            vec3 white = vec3(0.93, 0.96, 1.0) * (0.95 + 0.07 * hash(floor(g * 5.0)));
            albedo = mix(mix(mud, slush, smoothstep(0.0, 0.08, d)), white, smoothstep(0.12, 0.45, d));
            snowy = d > 0.3;
            // Puddles lie in the hollows of the bare ground and mirror the fire.
            wet = (1.0 - smoothstep(0.0, 0.3, d)) * smoothstep(0.6, 0.8, vnoise(g * 0.9 + 3.0));
        } else if (kind <= 5) {
            if (wall) albedo = wall_albedo(g.x - HOUSE[kind - 1].x, hh, HOUSE[kind - 1].z, glow);
            else albedo = roof_albedo(g, kind - 1, n);
        } else if (kind == 6) {
            // The furnace tower. Steps: a wide foot, a waist with glowing vents, a top ring round a fire pit.
            vec2 rv = g - GEN;
            float r = length(rv);
            float ang = atan(rv.y, rv.x);
            float spokes = 0.85 + 0.15 * smoothstep(-0.2, 0.2, sin(ang * 12.0));
            if (wall) {
                float rib = 0.78 + 0.22 * smoothstep(-0.3, 0.3, sin(ang * 18.0));   // vertical ribs
                float course = smoothstep(0.38, 0.48, abs(fract(hh * 0.85) - 0.5)); // iron bands
                albedo = (hh < 3.7 ? vec3(0.34, 0.21, 0.19) : vec3(0.25, 0.23, 0.29)) * rib * (1.0 - 0.5 * course);
                float vent = smoothstep(0.55, 0.75, sin(ang * 7.0)) * smoothstep(4.6, 4.9, hh) * (1.0 - smoothstep(5.9, 6.2, hh));
                float door = (1.0 - smoothstep(0.25, 0.32, abs(ang - 1.5708))) * (1.0 - smoothstep(2.0, 2.6, hh)) * float(r > 6.0);
                glow = vec3(1.0, 0.5, 0.14) * vent * pulse * 1.7 + vec3(1.0, 0.62, 0.22) * door * pulse * 2.0;
                if (door > 0.5) albedo = vec3(0.05, 0.03, 0.03);
            } else if (r < 2.4) {
                albedo = vec3(0.1, 0.05, 0.03);
                glow = mix(vec3(1.0, 0.45, 0.12), vec3(1.0, 0.92, 0.6), 1.0 - r / 2.4) * pulse * 1.7;
            } else {
                albedo = (r < 3.0 ? vec3(0.08, 0.07, 0.09) : r < 4.4 ? vec3(0.32, 0.3, 0.36) : r < 6.2 ? vec3(0.28, 0.26, 0.33) : vec3(0.24, 0.2, 0.22)) * spokes;
                glow = vec3(1.0, 0.45, 0.12) * pulse * 0.5 * (1.0 - smoothstep(2.4, 3.4, r));
            }
        } else if (kind == 7) {
            // Chimneys and stacks: brick courses, a lighter lip and a sooty mouth.
            float course = smoothstep(0.4, 0.48, abs(fract(hh * 1.1) - 0.5));
            albedo = vec3(0.38, 0.22, 0.2) * (1.0 - 0.4 * course);
            if (!wall) albedo = hh > top - 0.1 && length(fract(g * 0.5) - 0.5) < 0.5 ? vec3(0.07, 0.07, 0.09) : vec3(0.5, 0.45, 0.48);
        } else {
            // Piles: coal, timber and scrap, with a little snow settled on top.
            vec3 base = kind == 9 ? vec3(0.34, 0.24, 0.17) : kind == 10 ? vec3(0.26, 0.27, 0.34) : vec3(0.08, 0.075, 0.1);
            base *= 0.7 + 0.5 * vnoise(g * 1.6);
            if (kind == 9) base *= 0.8 + 0.2 * sin(g.x * 5.0);
            albedo = mix(base, vec3(0.9, 0.94, 1.0), smoothstep(0.7, 0.95, n.z) * (0.4 + 0.6 * vnoise(g * 2.1 + 5.0)));
        }

        // Light: the sun where it reaches, the blue sky everywhere, and less sky inside a trench.
        float ndl = max(dot(n, SUN), 0.0);
        float shadow = 1.0;
        if (ndl > 0.0) shadow = sun_shadow(g + n.xy * 0.3, hh + 0.12 + n.z * 0.1);
        float ao = 1.0;
        float crest = 0.0;
        if (!wall && (kind == 0 || kind >= 8)) {
            // Compare the height a couple of cells away with this height. Lower here: a trench, less sky.
            // Higher here: a ridge, which catches a rim of light on the side toward the sun.
            float ring = 0.25 * (world_h(g + vec2(2.0, 0.0)) + world_h(g - vec2(2.0, 0.0)) + world_h(g + vec2(0.0, 2.0)) + world_h(g - vec2(0.0, 2.0)));
            ao = 1.0 - 0.75 * clamp((ring - hh) * 0.5, 0.0, 1.0);
            crest = clamp((hh - ring) * 0.9, 0.0, 1.0);
        }
        if (kind == 0) shadow *= 1.0 - 0.55 * people_shadow(g);
        vec3 lit = SUNCOL * ndl * shadow * (1.0 + 0.5 * crest) + SKY * ao * (0.55 + 0.45 * n.z);
        vec3 col = albedo * lit + glow;

        // Lamplight tints the surface orange, strongest where it faces the lamp. Wet ground also
        // mirrors the fire in its puddles.
        float warm = lamps(g, time);
        vec3 to_lamp = normalize(vec3(GEN - g, 4.0));
        col += albedo * vec3(0.75, 0.32, 0.1) * warm * (0.4 + 0.6 * max(dot(n, to_lamp), 0.0));
        col += vec3(0.1, 0.045, 0.0) * warm * (1.0 - float(snowy));
        col += wet * (vec3(1.0, 0.5, 0.16) * warm * pulse * 0.14 + vec3(0.03, 0.05, 0.09));
        // The furnace lights its own walls from the fire pit: stronger the higher up you look.
        if (kind == 6 || kind == 7) col += albedo * vec3(1.0, 0.5, 0.16) * pulse * (kind == 6 ? 1.3 : 0.3) * exp(-(9.5 - min(hh, 9.5)) * 0.2);
        col *= amb;

        // A few crystals catch the sun, each twinkling on its own beat.
        if (snowy && !wall) {
            float seed = hash(floor(g * 2.0) + vec2(9.0, 4.0));
            if (seed > 0.965 && ndl * shadow > 0.3 && fract(seed * 94.0 + floor(time * 4.0) * 0.618) > 0.6)
                col += 0.35 * smoothstep(0.5, 0.15, length(fract(g * 2.0) - 0.5));
        }

        // People stand upright at their feet. Where does this line of sight pass through a person's
        // flat cut-out? If that is nearer than the snow it hit, we see them. Snow in front hides
        // them, and snow round their waist hides their legs.
        float nearest = hh + 0.02;
        for (int i = 0; i < 16; i++) {
            vec4 f = crowd[i];
            float dx = s.x - f.x;
            if (abs(dx) > 3.4) continue;
            float cut_h = (f.y - s.y) / TILT;
            // They sink in: their feet are on the packed snow low down, not on the loose top layer.
            float feet = 0.25 * snow_h(f.xy);
            // Waist-deep: they sink to the larger of 65 percent of the snow they push through and 30 percent of the tallest snow within two cells of them.
            float around = max(max(snow_h(f.xy + vec2(2.4, 0.0)), snow_h(f.xy - vec2(2.4, 0.0))), max(snow_h(f.xy + vec2(0.0, 2.4)), snow_h(f.xy - vec2(0.0, 2.4))));
            float wade = max(max(0.65 * f.z, 0.3 * around) + 0.3 * (vnoise(vec2(dx * 3.0, cut_h * 2.0) + float(i)) - 0.5), feet);
            if (cut_h <= nearest || cut_h < wade || cut_h > feet + 10.0) continue;
            vec4 f2 = crowd2[i];
            vec2 q = vec2(dx, cut_h - feet) / PS;
            vec4 p = person(q, int(f2.w + 0.5), f.w, f2.xy, f2.z);
            float puff_shade;
            float puff = plume(q, f2.xy, f2.z, f.w, (wade - feet) / PS, puff_shade);
            if (p.a <= 0.0 && puff <= 0.0) continue;
            nearest = cut_h;
            float sunlit = sun_shadow(f.xy + TOSUN * 0.5, feet + 3.5);
            vec3 pc = p.rgb * (SUNCOL * 0.5 * sunlit + SKY * 1.2) + p.rgb * vec3(1.2, 0.5, 0.15) * lamps(f.xy, time);
            // Snow clings to the coat just above the line where they sink in.
            pc = mix(pc, vec3(0.7, 0.78, 0.95) * (0.6 + 0.4 * sunlit), 0.8 * (1.0 - smoothstep(wade, wade + 0.9, cut_h)));
            vec3 snowc = mix(vec3(0.5, 0.58, 0.82), vec3(1.0, 0.95, 0.88), puff_shade) * (0.6 + 0.5 * sunlit);
            col = mix(col, pc * amb, p.a);
            col = mix(col, snowc * amb * 1.15, 0.95 * puff);
        }
        return col;
    }

    // ---- Depth and shadows off: the flat top-down map ----

    vec3 flat_view(vec2 p, float amb) {
        vec4 m = map_at(p);
        float time = scn.x;
        // Without lighting the snow is all or nothing. Draw its edge where the blended snow flag
        // crosses one half: a clean line, not a staircase of cells.
        float edge = max(fwidth(m.b), 0.0005);
        float cover = smoothstep(0.5 - edge, 0.5 + edge, m.b);
        float gr = hash(floor(p * 3.0));
        float warm = lamps(p, time);
        vec3 ground = vec3(0.09 + 0.03 * gr, 0.09 + 0.03 * gr, 0.13 + 0.03 * gr) * amb + vec3(0.47 * (0.75 + gr * 0.25), 0.24 * (0.75 + gr * 0.25), 0.08) * warm;
        vec3 col = mix(ground, vec3(0.66, 0.71, 0.83) * amb + vec3(0.47, 0.19, 0.0) * warm, cover);
        int kind = kind_at(p);
        if (kind >= 1 && kind <= 5) {
            vec4 h = HOUSE[kind - 1];
            float amount = kind < 5 ? roofs4[kind - 1] : scn.w;
            col = amount > 0.35 ? vec3(0.78, 0.82, 0.91) * amb : vec3(0.44, 0.31, 0.3) * amb;
            if (p.y > h.y + h.w - 1.2) col *= 0.7;
        } else if (kind == 6 || kind == 7) {
            col = (kind == 6 && length(p - GEN) < 2.4 ? vec3(1.0, 0.55, 0.2) : vec3(0.22, 0.2, 0.27)) * (0.6 + 0.4 * amb);
        } else if (kind >= 8) {
            col = (kind == 9 ? vec3(0.34, 0.24, 0.17) : kind == 10 ? vec3(0.28, 0.29, 0.36) : vec3(0.1, 0.09, 0.12)) * amb;
        }
        for (int i = 0; i < 16; i++) {
            vec2 d = p - crowd[i].xy;
            float disc = 1.0 - smoothstep(1.0, 1.4, length(d));
            col = mix(col, COAT[i % 4] * 1.6, disc);
        }
        return col;
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        // Darker toward the crater rim.
        vec2 v = (p - vec2(80.0, 50.0)) / vec2(84.0, 56.0);
        float amb = 1.0 - 0.55 * clamp((dot(v, v) - 0.5) / 0.7, 0.0, 1.0);
        vec3 col;
        if (scn.z > 0.5) {
            vec3 hit = march(p);
            col = relief_shade(p, hit, amb);
            // There is no multisampling, so smooth the edges ourselves. Where the hit height jumps
            // between neighbouring pixels (the rim of a roof, the crest of a bank), or the brightness
            // jumps (a shadow edge, a window), look along four more sight lines spread inside the
            // pixel and average all five. Only edge pixels pay for the extra lines.
            float jump = fwidth(hit.z);
            float edge = fwidth(dot(col, vec3(0.3, 0.6, 0.1)));
            float px = fwidth(p.x);  // one pixel in cells (taken out here: derivatives need every pixel to take part)
            if (jump > 0.8 || edge > 0.14) {
                for (int k = 0; k < 4; k++) {
                    vec2 o = (k == 0 ? vec2(-0.375, -0.125) : k == 1 ? vec2(0.125, -0.375) : k == 2 ? vec2(0.375, 0.125) : vec2(-0.125, 0.375)) * px;
                    col += relief_shade(p + o, march(p + o), amb);
                }
                col /= 5.0;
            }
        } else {
            col = flat_view(p, amb);
        }
        // A touch of noise hides banding in the dark gradients.
        color = vec4(col + (hash(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { scn: float4, roofs4: float4, crowd: float4[16], crowd2: float4[16] }

var effect = gfx::Pipeline { 0 };
var depth_map = gfx::Texture { 0 };
var built_map = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };
var nearest_sampler = gfx::Sampler { 0 };

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[16000] = [0.0; 16000];
var heat: f32[16000] = [0.0; 16000];   // how much depth the generator melts from each cell per step
var solid: u8[16000] = [0; 16000];     // 1 where a building, the generator or a pile stands
var lay: f32[16000] = [0.0; 16000];    // how deep the snow settles where nobody has walked: the drifts
var cap: f32[16000] = [0.0; 16000];    // the same, thinned toward the generator: snow settles up to this depth
var near: u8[16000] = [0; 16000];      // 1 within a cell or so of one: people keep out
var pixels: u8[64000] = [0; 64000];    // the map packed as RGBA, ready to upload as a texture
var built_px: u8[1024000] = [0; 1024000];  // the buildings' height map, 4 texels per cell each way

var roof_snow: f64[5] = [0.0; 5];
var roof_melt: f64[5] = [0.0; 5];      // how much of its snow the generator melts from each roof per step
var heat_radius = -1.0;
var seed = 1;
var tick = 0;
var ready = false;
var built = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aim_hx = 0.0;
var aim_hy = 1.0;
var aiming = false;

// People. Each one walks to a goal, picks its own way there step by step, and waits a while on arrival.
var wx: f64[16] = [0.0; 16];
var wy: f64[16] = [0.0; 16];
var wface: f64[16] = [0.0; 16];     // the direction they are heading, in radians
var wwant: f64[16] = [0.0; 16];     // the direction they have chosen; they turn toward it
var wgoal: f64[16] = [0.0; 16];     // node number they are walking to
var wwait: f64[16] = [0.0; 16];     // seconds left to stand still
var wbase: f64[16] = [14.0; 16];    // speed on bare ground
var warr: f64[16] = [3.0; 16];      // how close counts as arrived
var wade: f64[16] = [0.0; 16];      // how deep the snow is that they are pushing through, smoothed
var wphase: f64[16] = [0.0; 16];    // stride cycle, for the swing of the arms and legs
var wmove: f64[16] = [0.0; 16];     // 1 while walking
var wstuck: f64[16] = [0.0; 16];    // ticks spent blocked by a building

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hash2(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Where a trip can start or end: building doors, the generator's two doors, and a spot beside each pile.
fn node_x(n: i64) -> f64 {
    let xs = [33.0, 124.0, 32.0, 127.0, 75.0, 71.0, 89.0, 24.0, 137.0, 58.0, 104.0];
    return xs[n];
}
fn node_y(n: i64) -> f64 {
    let ys = [38.0, 36.0, 78.0, 78.0, 28.0, 62.0, 62.0, 47.0, 46.0, 83.0, 83.0];
    return ys[n];
}

// What stands at a point on the ground. This mirrors the shader: 0 nothing, 1 to 5 a house,
// 6 the generator, 7 a chimney, 8 to 11 a pile.
fn house_x(b: i64) -> f64 { let v = [22.0, 112.0, 22.0, 116.0, 66.0]; return v[b]; }
fn house_y(b: i64) -> f64 { let v = [28.0, 26.0, 67.0, 67.0, 18.0]; return v[b]; }
fn house_w(b: i64) -> f64 { let v = [22.0, 24.0, 20.0, 22.0, 18.0]; return v[b]; }
fn pile_x(n: i64) -> f64 { let v = [14.0, 147.0, 58.0, 104.0]; return v[n]; }
fn pile_y(n: i64) -> f64 { let v = [46.0, 44.0, 91.0, 91.0]; return v[n]; }

// The generator is a stepped furnace tower 8 cells wide at the foot. Four pipes stand on it: two tall
// chimneys at the back and a short stack on each side.
fn pipe_at(x: f64, y: f64) -> bool {
    let a = x >= GX - 5.2 && x <= GX - 2.4 && y >= GY - 6.2 && y <= GY - 3.4;
    let b = x >= GX + 3.4 && x <= GX + 6.2 && y >= GY - 7.2 && y <= GY - 4.4;
    let c = y >= GY - 0.9 && y <= GY + 0.9 && ((x >= GX - 7.4 && x <= GX - 5.6) || (x >= GX + 5.6 && x <= GX + 7.4));
    return a || b || c;
}

fn kind_at(x: f64, y: f64) -> i64 {
    var k = 0;
    for b in 5 {
        let qx = x - house_x(b);
        let qy = y - house_y(b);
        if qx >= 0 && qx <= house_w(b) && qy >= 0 && qy <= 9 { k = 1 + b; }
    }
    if hypot(x - GX, y - GY) < 8 { k = 6; }
    if pipe_at(x, y) { k = 7; }
    for n in 4 {
        let dx = (x - pile_x(n)) / 6.5;
        let dy = (y - pile_y(n)) / 4.0;
        if dx * dx + dy * dy < 1 { k = 8 + n; }
    }
    return k;
}

// Snow only keeps out of the core of a pile. Its sloping edge is buried, so the heap pokes out of the snow.
fn standing_at(x: f64, y: f64) -> bool {
    let k = kind_at(x, y);
    if k < 8 { return k > 0; }
    let dx = (x - pile_x(k - 8)) / 6.5;
    let dy = (y - pile_y(k - 8)) / 4.0;
    return dx * dx + dy * dy < 0.6;
}

fn built_height(k: i64, x: f64, y: f64) -> f64 {
    if k == 0 { return 0.0; }
    if k <= 5 {
        let q = (y - house_y(k - 1)) / 9.0 * 2.0 - 1.0;
        return WALL + RIDGE * (1 - abs(q));
    }
    if k == 6 {
        // Steps up toward the middle: foot, waist, top, and a sunken fire pit.
        let r = hypot(x - GX, y - GY);
        return if r < 2.4 { 9.2 } else if r < 4.4 { 10.5 } else if r < 6.2 { 7.5 } else { 3.5 };
    }
    if k == 7 { return if y > GY - 2 { 6.2 } else if x < GX { 17.0 } else { 19.5 }; }
    let dx = (x - pile_x(k - 8)) / 6.5;
    let dy = (y - pile_y(k - 8)) / 4.0;
    return 8.5 * sqrt(max(1 - dx * dx - dy * dy, 0.0));
}

// ---- Drifts ----

// The wind blows from the west, toward +x. Where it meets something standing, snow piles up on the
// windward side, a hollow is scoured right behind it, and a low tail trails off downwind.
// dx, dy are measured from the thing's centre, hw and hd are its half sizes.
fn drift_obstacle(dx: f64, dy: f64, hw: f64, hd: f64) -> f64 {
    let ax = abs(dx) - hw;
    let ay = abs(dy) - hd;
    let dist = hypot(max(ax, 0.0), max(ay, 0.0));
    let along = 1 - clamp(ay / 9.0, 0.0, 1.0);
    if dx < 0 { return 0.3 * exp(-(dist * dist) / 20.0) * along; }
    let side = max(ay, 0.0);
    return -0.42 * exp(-(dist * dist) / 16.0) * along + 0.1 * exp(-((ax - 11) * (ax - 11)) / 30.0) * exp(-(side * side) / 16.0);
}

// How deep the snow wants to lie at a spot when nobody has walked there: a gentle landscape of
// long ridges across the wind, plus the drifts and hollows round buildings and piles.
fn drift(x: f64, y: f64) -> f64 {
    var d = 0.92;
    let ph = x * 0.2 + 2.4 * sin(y * 0.045 + 1.0) + 1.1 * sin(y * 0.12 + x * 0.015);
    let env = 0.5 + 0.5 * sin(y * 0.04 + x * 0.018 + 2.0);
    d += 0.06 * (0.35 + env) * (sin(ph) + 0.4 * sin(2 * ph + 0.9));
    for b in 5 { d += drift_obstacle(x - (house_x(b) + house_w(b) * 0.5), y - (house_y(b) + 4.5), house_w(b) * 0.5, 4.5); }
    for n in 4 { d += drift_obstacle(x - pile_x(n), y - pile_y(n), 5.0, 3.2); }
    return clamp(d, 0.35, 1.19);
}

// Made once: the buildings' height map for the shader (a texel is a quarter of a cell), and
// the list of cells nobody can walk or snow into.
fn build_statics() {
    for ty in 400 {
        for tx in 640 {
            let x = (tx + 0.5) / 4;
            let y = (ty + 0.5) / 4;
            let k = kind_at(x, y);
            let i = (ty * 640 + tx) * 4;
            built_px[i] = clamp(built_height(k, x, y) / 24.0 * 255.0 + 0.5, 0.0, 255.0) as u8;
            built_px[i + 1] = (k * 16) as u8;
            built_px[i + 2] = 0;
            built_px[i + 3] = 255;
        }
    }
    for y in 100 {
        for x in 160 {
            var inside = 0;
            var close = 0;
            for oy in 3 {
                for ox in 3 {
                    if standing_at(x + 0.5 + (ox - 1) * 0.4, y + 0.5 + (oy - 1) * 0.4) { inside = 1; }
                    if kind_at(x + 0.5 + (ox - 1) * 1.3, y + 0.5 + (oy - 1) * 1.3) > 0 { close = 1; }
                }
            }
            solid[y * 160 + x] = inside as u8;
            near[y * 160 + x] = close as u8;
            var depth_here = 0.0;
            if inside == 0 { depth_here = drift(x + 0.5, y + 0.5); }
            lay[y * 160 + x] = depth_here as f32;
        }
    }
    gfx::update_texture(built_map, built_px[..]);
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.6 * radius + 3.0;
    for y in 100 {
        for x in 160 {
            let d = hypot(x - GX, y - GY);
            let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
            var h = 0.05 * t * t;
            // A small heater at every door keeps the doorstep clear.
            for n in 5 {
                let dd = hypot(x + 0.5 - node_x(n), y + 0.5 - node_y(n) + 1.0);
                h = max(h, 0.002 * clamp(1 - dd / 5.0, 0.0, 1.0));
            }
            heat[y * 160 + x] = h as f32;
            // Snow settles thinner and thinner toward the generator: slush, then a wet bare patch.
            cap[y * 160 + x] = (lay[y * 160 + x] * (1 - smoothstep(0.03, 0.62, t))) as f32;
        }
    }
    for b in 5 {
        let d = hypot(house_x(b) + house_w(b) * 0.5 - GX, house_y(b) + 4.0 - GY);
        let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
        roof_melt[b] = 0.05 * t * t * 30.0;
    }
    heat_radius = radius;
}

// ---- People: choosing a goal, and the way there ----

fn angle_diff(a: f64, b: f64) -> f64 {
    var d = (a - b) % TAU;
    if d > PI { d = d - TAU; }
    if d < -PI { d = d + TAU; }
    return d;
}

// Where to go next: mostly a pile to work at, or the generator to warm up, sometimes home or a visit.
fn next_goal(i: i64) -> i64 {
    let r = rnd();
    var g = 0;
    if r < 0.4 { g = 7 + floor(rnd() * 4) as i64; }
    else if r < 0.58 { g = 5 + floor(rnd() * 2) as i64; }
    else if r < 0.82 { g = i % 4; }
    else { g = floor(rnd() * 5) as i64; }
    if g == (wgoal[i] as i64) { g = (g + 3) % NODES; }
    return g;
}

fn snow_at(x: f64, y: f64) -> f64 {
    let cx = clamp(floor(x), 0.0, 159.0) as i64;
    let cy = clamp(floor(y), 0.0, 99.0) as i64;
    return snow[cy * 160 + cx] as f64;
}

fn blocked_at(x: f64, y: f64) -> bool {
    let cx = floor(x) as i64;
    let cy = floor(y) as i64;
    if cx < 1 || cx > 158 || cy < 1 || cy > 98 { return true; }
    return near[cy * 160 + cx] > 0;
}

// The path choice. Look a few cells ahead in nine directions around the bearing to the goal.
// Each direction costs the snow along it (deep snow is slow work, so a trench is cheap), plus a
// charge for turning away from the goal, plus a small charge for turning away from where they
// already face, plus a big charge for running into a building. Take the cheapest.
// `follow` says how much the snow matters: at 0 people walk straight, higher they seek trenches.
fn steer(i: i64, follow: f64) {
    let bearing = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
    let turns = [-1.9, -1.3, -0.8, -0.4, 0.0, 0.4, 0.8, 1.3, 1.9];
    let weights = [0.5, 0.3, 0.2];
    var best = 1000000.0;
    var best_angle = bearing;
    for k in 9 {
        let a = bearing + turns[k];
        var snowy = 0.0;
        var hits = 0.0;
        for s in 3 {
            let reach = 2.5 + 3.0 * s;
            let sx = wx[i] + cos(a) * reach;
            let sy = wy[i] + sin(a) * reach;
            snowy += weights[s] * snow_at(sx, sy);
            if blocked_at(sx, sy) { hits += weights[s]; }
        }
        let cost = follow * 2.4 * snowy + 0.9 * abs(turns[k]) + 0.3 * abs(angle_diff(a, wface[i])) + 5.0 * hits;
        if cost < best { best = cost; best_angle = a; }
    }
    // A little wander, so no two people draw the same line.
    wwant[i] = best_angle + 0.12 * sin(tick * 0.05 + i * 1.7);
}

// ---- Ploughing ----

// How much of the pushed snow lands at a spot beside the walker, or just ahead of them. a is how far
// to the side, f how far ahead, r the width of the furrow; both rise to a peak and fall to nothing.
fn side_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (a - r) / (0.9 * r);
    let l = 1 - (f * f) / (2.25 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}
fn ahead_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (f - 1.1 * r) / (1.2 * r);
    let l = 1 - (a * a) / (1.21 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}

// The plough rule. Under the feet (a furrow r wide, a little longer than wide) the snow is
// pressed down toward the ground, never quite to it. That snow is not deleted: 60 percent goes up
// into banks along both sides, 20 percent in a heap just ahead, and the rest is packed away.
// hx, hy is the direction of travel and press is how much of the depth to press out.
fn plough(cx: f64, cy: f64, hx: f64, hy: f64, r: f64, press: f64) {
    let reach = r * 2.6 + 1.0;
    let x0 = max(floor(cx - reach) as i64, 0);
    let x1 = min(ceil(cx + reach) as i64, 159);
    let y0 = max(floor(cy - reach) as i64, 0);
    let y1 = min(ceil(cy + reach) as i64, 99);
    var removed = 0.0;
    var side_total = 0.0;
    var ahead_total = 0.0;
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                let q = (a * a) / (r * r) + (f * f) / (1.44 * r * r);
                if q < 1 {
                    let d = snow[i] as f64;
                    let bottom = 0.05 + 0.2 * q;
                    if d > bottom {
                        let cut = (d - bottom) * press * (1 - q);
                        snow[i] = (d - cut) as f32;
                        removed += cut;
                    }
                }
                side_total += side_weight(a, f, r);
                ahead_total += ahead_weight(a, f, r);
            }
        }
    }
    if removed <= 0 { return; }
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                var add = 0.0;
                if side_total > 0 { add += removed * 0.6 * side_weight(a, f, r) / side_total; }
                if ahead_total > 0 { add += removed * 0.2 * ahead_weight(a, f, r) / ahead_total; }
                if add > 0 { snow[i] = min(1.35, snow[i] + add) as f32; }
            }
        }
    }
}

// Snow stands up on its own only so steeply. Where one cell is more than 0.2 higher than its
// neighbour, move a share of the excess down, so banks slump and stay soft.
fn settle(a: i64, b: i64) {
    if solid[a] > 0 || solid[b] > 0 { return; }
    let diff = (snow[a] - snow[b]) as f64;
    // A little of every difference evens out, which also smooths away the grid. Above the steep
    // limit a much bigger share goes.
    let m = diff * 0.008 + (if diff > 0.2 { (diff - 0.2) * 0.3 } else if diff < -0.2 { (diff + 0.2) * 0.3 } else { 0.0 });
    snow[a] = (snow[a] - m) as f32;
    snow[b] = (snow[b] + m) as f32;
}

fn slump() {
    for y in 100 {
        for x in 159 { settle(y * 160 + x, y * 160 + x + 1); }
    }
    for y in 99 {
        for x in 160 { settle(y * 160 + x, y * 160 + x + 160); }
    }
}

// One tick for one person.
fn walk(i: i64, follow: f64) {
    wmove[i] = 0;
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let gx = node_x(wgoal[i] as i64);
    let gy = node_y(wgoal[i] as i64);
    if hypot(gx - wx[i], gy - wy[i]) < warr[i] {
        // Arrived. Stand for a while, then pick the next goal.
        let g = wgoal[i] as i64;
        wwait[i] = if g >= 7 { 2.5 + 2.5 * rnd() } else if g >= 5 { 2.5 + 3 * rnd() } else { 1 + 2 * rnd() };
        wgoal[i] = next_goal(i);
        return;
    }
    if (tick + i) % 3 == 0 { steer(i, follow); }
    wface[i] = wface[i] + clamp(angle_diff(wwant[i], wface[i]), -0.14, 0.14);
    let hx = cos(wface[i]);
    let hy = sin(wface[i]);
    // Wading: the deeper the snow under and just ahead of them, the slower they go.
    let deep = min(1.0, 0.5 * (snow_at(wx[i], wy[i]) + snow_at(wx[i] + hx * 2, wy[i] + hy * 2)));
    let speed = wbase[i] * (1 - 0.7 * deep);
    let nx = wx[i] + hx * speed * STEP;
    let ny = wy[i] + hy * speed * STEP;
    if blocked_at(nx, ny) {
        wstuck[i] = wstuck[i] + 1;
        wface[i] = wface[i] + 0.4;
        if wstuck[i] > 40 { wstuck[i] = 0; wgoal[i] = next_goal(i); }
        return;
    }
    wstuck[i] = 0;
    wx[i] = nx;
    wy[i] = ny;
    wmove[i] = 1;
    wphase[i] = (wphase[i] + speed * STEP * 3.9) % TAU;
    // How deep the snow they are pushing through is (before they plough it), for the picture.
    wade[i] = wade[i] + (snow_at(wx[i] + hx * 2.5, wy[i] + hy * 2.5) - wade[i]) * 0.2;
    plough(wx[i], wy[i], hx, hy, 1.8, 0.4 * speed * STEP);
}

// ---- Snapshots ----

// Jumping back in time would mean simulating again from the start. Instead the whole simulation
// state (the snow map, roof snow, every person, the random seed) is copied every 5 seconds as it
// runs. A jump back restores the latest copy at or before the target and catches up from there.
// The rules are deterministic, so the frame you reach is the same as the one you played through.
let SNAPS = 12;
let SNAP_EVERY = 150;      // ticks: 5 seconds
let SNAP_SIZE = 200;       // numbers per snapshot besides the snow map
var snap_snow: f32[192000] = [0.0; 192000];
var snap_data: f64[2400] = [0.0; 2400];
var snap_have: u8[12] = [0; 12];
var recording = false;
var last_amount = -1.0;
var last_radius = -1.0;
var last_follow = -1.0;

fn snap_clear() {
    for k in SNAPS { snap_have[k] = 0; }
}

fn save_snap(k: i64) {
    for i in 16000 { snap_snow[k * 16000 + i] = snow[i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { snap_data[o + b] = roof_snow[b]; }
    snap_data[o + 5] = seed;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        snap_data[q] = wx[i];
        snap_data[q + 1] = wy[i];
        snap_data[q + 2] = wface[i];
        snap_data[q + 3] = wwant[i];
        snap_data[q + 4] = wgoal[i];
        snap_data[q + 5] = wwait[i];
        snap_data[q + 6] = wbase[i];
        snap_data[q + 7] = warr[i];
        snap_data[q + 8] = wade[i];
        snap_data[q + 9] = wphase[i];
        snap_data[q + 10] = wmove[i];
        snap_data[q + 11] = wstuck[i];
    }
    snap_have[k] = 1;
}

fn load_snap(k: i64) {
    for i in 16000 { snow[i] = snap_snow[k * 16000 + i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { roof_snow[b] = snap_data[o + b]; }
    seed = snap_data[o + 5] as i64;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        wx[i] = snap_data[q];
        wy[i] = snap_data[q + 1];
        wface[i] = snap_data[q + 2];
        wwant[i] = snap_data[q + 3];
        wgoal[i] = snap_data[q + 4];
        wwait[i] = snap_data[q + 5];
        wbase[i] = snap_data[q + 6];
        warr[i] = snap_data[q + 7];
        wade[i] = snap_data[q + 8];
        wphase[i] = snap_data[q + 9];
        wmove[i] = snap_data[q + 10];
        wstuck[i] = snap_data[q + 11];
    }
    tick = k * SNAP_EVERY;
}

fn build_world(fall: f64, follow: f64) {
    seed = 11;
    tick = 0;
    built = true;
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            snow[i] = cap[i];
        }
    }
    for b in 5 { roof_snow[b] = 0.3 + 0.05 * b; }
    let starts = [0, 1, 2, 3, 4, 7, 8, 9, 10, 5, 6, 0, 1, 2, 3, 7];
    for i in PEOPLE {
        let n = starts[i];
        wx[i] = node_x(n) + (rnd() - 0.5) * 3;
        wy[i] = node_y(n) + 0.5 + rnd() * 2;
        wgoal[i] = n;
        wgoal[i] = next_goal(i);
        wface[i] = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
        wwant[i] = wface[i];
        wwait[i] = 0.45 * i + rnd();    // people leave one after another, not all at once
        wbase[i] = 15 + 5 * rnd();
        warr[i] = 2.6 + 1.6 * rnd();
        wade[i] = 1.0;
        wphase[i] = 0;
        wmove[i] = 0;
        wstuck[i] = 0;
    }
    let was_aiming = aiming;
    aiming = false;
    recording = false;
    for n in PRE { world_step(fall, follow); }
    aiming = was_aiming;
    tick = 0;
    snap_clear();
    recording = true;
    save_snap(0);
}

// One step of the whole world.
fn world_step(fall: f64, follow: f64) {
    for i in PEOPLE { walk(i, follow); }
    if aiming {
        plough(aim_x, aim_y, aim_hx, aim_hy, 2.2, 0.25);
        snap_clear();   // the visitor changed the snow, so earlier copies no longer match
    }
    // Snowfall adds a little everywhere, heat takes some away, and a ridge that is too high settles.
    for i in 16000 {
        if solid[i] > 0 {
            snow[i] = 0.0;
        } else {
            var v = snow[i] as f64;
            // New snow settles up to the drift surface; anything higher slowly settles down to it.
            let c = cap[i] as f64;
            if v < c { v = min(c, v + fall); } else if v > c { v = max(c, v - 0.0006); }
            v = v - heat[i];
            if v < 0 { v = 0.0; }
            snow[i] = v as f32;
        }
    }
    if tick % 2 == 0 { slump(); }
    // Roofs collect snow too, and the generator's heat thins it on roofs it can reach.
    for b in 5 {
        roof_snow[b] = clamp(roof_snow[b] + fall * 1.2 - roof_melt[b], 0.0, 1.3);
    }
    tick += 1;
    if recording && tick % SNAP_EVERY == 0 && tick / SNAP_EVERY < SNAPS && !aiming { save_snap(tick / SNAP_EVERY); }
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

// The pointer is a spot on the screen, but the snow it touches is on the ground. Do the shader's
// march on the CPU: walk down the line of sight until it dips below the snow.
fn pick_ground(sx: f64, sy: f64) {
    aim_x = sx;
    aim_y = sy;
    for k in 60 {
        let hr = 12.0 - 0.2 * k;
        let gy = sy + hr * TILT;
        if hr <= snow_at(sx, gy) * SNOWH {
            aim_y = gy;
            break;
        }
    }
}

fn draw_generator(time: f64, wind: f64, rise: f64) {
    // The generator itself is in the shader. Here is a faint haze over its fire pit, and the steam:
    // puffs rise from the chimneys and the fire pit, grow and thin out as they go, and lean with the wind.
    additive(true);
    let pulse = 0.85 + 0.15 * sin(time * 6.0) * sin(time * 3.7);
    glow(GX, GY - 9.2 * rise, 8 * pulse, 110, 50, 12);
    additive(false);
    for n in 9 {
        // Chimney tops: where they stand on the ground, minus their height, which lifts them up the screen.
        var cx = GX - 3.8;
        var top = GY - 4.8 - 17.0 * rise;
        if n % 3 == 1 { cx = GX + 4.8; top = GY - 5.8 - 19.5 * rise; }
        if n % 3 == 2 { cx = GX; top = GY - 9.2 * rise; }
        let u = ((time * 0.3 + n * 0.37) % 1.0);
        save();
        opacity((1 - u) * (1 - u) * (if n % 3 == 2 { 0.25 } else { 0.5 }));
        ell(cx + wind * u * 2.2 + 1.6 * sin(n * 2.1 + time * 1.3), top - u * 26, 1.8 + u * 4.6, 1.5 + u * 3.6, "#c4cee6");
        restore();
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
    let follow = number_control("follow", 1.0);
    let sloped = toggle("slope");
    if !ready {
        effect = screen_shader(SNOW);
        depth_map = gfx::texture2d(160, 100);
        built_map = gfx::texture2d(640, 400);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        nearest_sampler = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        build_statics();
        ready = true;
        heat_radius = -1;
    }
    if abs(radius - heat_radius) > 0.01 { build_heat(radius); }

    // The pointer plough: find the ground under the pointer, and which way it is moving.
    if hover {
        let rise = if sloped { TILT } else { 0.0 };
        let lx = aim_x;
        let ly = aim_y;
        if rise > 0 { pick_ground(px, py); } else { aim_x = px; aim_y = py; }
        let dx = aim_x - lx;
        let dy = aim_y - ly;
        let len = hypot(dx, dy);
        if aiming && len > 0.3 && len < 30 {
            aim_hx = 0.7 * aim_hx + 0.3 * dx / len;
            aim_hy = 0.7 * aim_hy + 0.3 * dy / len;
            let n = max(hypot(aim_hx, aim_hy), 0.01);
            aim_hx = aim_hx / n;
            aim_hy = aim_hy / n;
        }
    }
    aiming = hover;

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    let fall = 0.0008 * amount;
    // A control that changes the rules makes the old copies wrong.
    if amount != last_amount || radius != last_radius || follow != last_follow { snap_clear(); }
    last_amount = amount;
    last_radius = radius;
    last_follow = follow;
    if !built {
        build_world(fall, follow);
    } else if target < tick * STEP - 0.05 {
        // Jumped back: restore the latest snapshot at or before the target, if there is one.
        var found = -1;
        let first = min(floor(target / (SNAP_EVERY * STEP)) as i64, SNAPS - 1);
        for j in SNAPS {
            if first - j >= 0 && found < 0 && snap_have[first - j] > 0 { found = first - j; }
        }
        if found >= 0 { load_snap(found); } else { build_world(fall, follow); }
    }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2000 } else { 90 };
    for n in min(behind, cap) { world_step(fall, follow); }

    upload_map();
    var crowd = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    var crowd2 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    for i in PEOPLE {
        let phase = if wmove[i] > 0 { 1.0 + wphase[i] } else { 0.0 };
        crowd[i] = float4 { wx[i] as f32, wy[i] as f32, (wade[i] * SNOWH * 0.85) as f32, phase as f32 };
        // Heading, and how hard they are pushing: 0 on bare ground, 1 in fresh deep snow.
        let push = if wmove[i] > 0 { clamp(wade[i], 0.0, 1.0) } else { 0.0 };
        crowd2[i] = float4 { cos(wface[i]) as f32, sin(wface[i]) as f32, push as f32, (i % 4) as f32 };
    }
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, built_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 2, built_map, nearest_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, tick as f32, if sloped { 1.0 } else { 0.0 }, roof_snow[4] as f32 },
        float4 { roof_snow[0] as f32, roof_snow[1] as f32, roof_snow[2] as f32, roof_snow[3] as f32 },
        crowd,
        crowd2,
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    let wind = 5 + 3 * sin(time * 0.4);
    draw_generator(time, wind, if sloped { TILT } else { 0.0 });
    if hover {
        // A soft ring where the plough is.
        additive(true);
        glow(px, py, 5, 255, 170, 70);
        additive(false);
    }
    draw_flakes(time, wind, amount);
}
