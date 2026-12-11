namespace interior_mapping_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Marvel's Spider-Man style Manhattan sunset skyscraper facade rendered at crisp 960 x 600
// on the GPU: limestone architectural piers, warm dusk sunset sky & city skyline reflections
// (Fresnel glass), and real-time ray-box parallax 3D furnished rooms behind every window.

let INTERIOR_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // cam_x, cam_y, back, time
        vec4 u_rot;   // cos_yaw, sin_yaw, pitch, rooms_on
    };

    const float CELL_W = 1.30;
    const float FLOOR_H = 1.00;
    const float ROOM_D = 1.18;
    const float WIN_W = 0.74;
    const float WIN_H = 0.67;
    const float SILL = 0.16;
    const float REVEAL = 0.12;
    const float EDGE = -3.15;
    const float ROOF = 5.05;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash13(vec3 p3) {
        p3 = fract(p3 * 0.1031);
        p3 += dot(p3, p3.zyx + 31.32);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
                   mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.55;
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = p * 2.05 + vec2(7.3, 13.1);
            a *= 0.5;
        }
        return v;
    }

    // Lush Manhattan dusk sunset sky with low golden sun glow and backlit twilight clouds.
    vec3 sunset_sky(vec3 d) {
        vec3 dn = normalize(d);
        float up = clamp(dn.y, -0.25, 1.0);
        vec3 horizon = vec3(0.99, 0.54, 0.34);
        vec3 mid_rose = vec3(0.76, 0.31, 0.45);
        vec3 zenith = vec3(0.13, 0.11, 0.28);

        vec3 col = mix(horizon, mid_rose, smoothstep(-0.04, 0.24, up));
        col = mix(col, zenith, smoothstep(0.16, 0.62, up));

        // Low golden Manhattan sunset sun disk and warm Mie atmospheric halo.
        vec3 sun_dir = normalize(vec3(-0.72, 0.09, 0.68));
        float sun_dot = max(0.0, dot(dn, sun_dir));
        col += vec3(1.0, 0.72, 0.38) * (0.48 * pow(max(sun_dot, 0.0), 5.0) + 0.55 * pow(max(sun_dot, 0.0), 36.0));
        col += vec3(1.0, 0.94, 0.80) * smoothstep(0.9965, 0.9992, sun_dot);

        // Soft drifting backlit dusk clouds.
        if (up > 0.01) {
            vec2 cuv = vec2(atan(dn.x, abs(dn.z) + 0.25) * 2.6, 0.35 / (up + 0.14));
            float cl = fbm(cuv * vec2(1.1, 0.85) + vec2(u_cam.w * 0.012, 0.0));
            float cloud_mask = smoothstep(0.46, 0.74, cl) * smoothstep(0.01, 0.14, up) * (1.0 - smoothstep(0.45, 0.82, up));
            vec3 c_dark = vec3(0.32, 0.18, 0.34);
            vec3 c_rim = mix(vec3(0.98, 0.52, 0.36), vec3(1.0, 0.82, 0.52), sun_dot * sun_dot);
            vec3 c_col = mix(c_dark, c_rim, smoothstep(0.42, 0.72, cl + 0.25 * sun_dot));
            col = mix(col, c_col, cloud_mask * 0.72);
        }
        return col;
    }

    // Distant Manhattan sunset skyline with Art Deco spires, towers, and twinkling dusk windows.
    vec3 skyline(vec3 d) {
        vec3 sky = sunset_sky(d);
        vec3 dn = normalize(d);
        float side = d.x / max(abs(d.z), 0.001);
        float up = dn.y;

        // Two depth layers of Manhattan towers: far hazy skyline first, closer towers in front.
        vec3 col = sky;
        for (int layer = 0; layer < 2; layer++) {
            float fl = float(layer);
            bool is_near = (layer == 1);
            float scale = is_near ? 14.0 : 21.0;
            float tx = side * scale + fl * 3.7;
            float id = floor(tx);
            float fx = fract(tx);
            float r1 = hash12(vec2(id, 3.0 + fl * 9.0));
            float r2 = hash12(vec2(id, 7.0 + fl * 9.0));
            float h = -0.04 + (is_near ? 0.15 : 0.19) * r1 * (0.45 + 0.75 * r2);

            // Art Deco stepped setbacks & spires on taller towers.
            float spire = (r1 > 0.72 && abs(fx - 0.5) < 0.05) ? 0.055 * r2 : 0.0;
            float crown = (r1 > 0.55 && abs(fx - 0.5) < 0.24) ? 0.022 : 0.0;
            float top = h + crown + spire;

            if (up < top) {
                vec3 b_col = is_near ? vec3(0.17, 0.11, 0.24) : vec3(0.28, 0.18, 0.32);
                // Warm sunset rim along the sun-facing edge of each tower.
                float rim = smoothstep(0.16, 0.02, fx);
                b_col += vec3(0.34, 0.17, 0.13) * rim * (is_near ? 0.85 : 0.45);
                // Tiny glowing dusk windows across the far skyscrapers.
                float wx_s = is_near ? 115.0 : 165.0;
                float wy_s = is_near ? 130.0 : 185.0;
                vec2 wcell = vec2(floor(side * wx_s), floor(up * wy_s));
                vec2 wf = fract(vec2(side * wx_s, up * wy_s));
                float wlit = step(0.84, hash12(wcell + fl * 31.0));
                float wpane = step(0.22, wf.x) * step(wf.x, 0.78) * step(0.25, wf.y) * step(wf.y, 0.75);
                if (up < h - 0.005) {
                    vec3 wc = mix(vec3(1.0, 0.78, 0.42), vec3(0.82, 0.92, 1.0), step(0.78, hash12(wcell + 17.0)));
                    b_col = mix(b_col, wc, wlit * wpane * (is_near ? 0.95 : 0.55));
                }
                // Warm sunset haze near the street horizon.
                float haze = clamp((is_near ? 0.48 : 0.74) - max(up, -0.04) * 3.8, 0.0, 0.88);
                col = mix(b_col, vec3(0.95, 0.54, 0.42), haze);
            }
        }
        return col;
    }

    // Neighboring brick/stone Manhattan mid-rise across the avenue with rooftop water tower.
    vec3 neighbour_building(float x, float y) {
        if (y > 2.75) {
            // Iconic NYC wooden rooftop water tower silhouette.
            float wx = x + 6.4;
            if (abs(wx) < 0.42 && y > 3.12 && y < 3.68) {
                float hoops = step(0.85, fract(y * 10.0));
                return mix(vec3(0.26, 0.19, 0.24), vec3(0.14, 0.10, 0.16), hoops);
            }
            if (y >= 3.68 && y < 3.92 && abs(wx) < 0.46 * (1.0 - (y - 3.68) / 0.24)) {
                return vec3(0.22, 0.15, 0.22);
            }
            if (y <= 3.12 && (abs(wx + 0.24) < 0.05 || abs(wx - 0.24) < 0.05)) {
                return vec3(0.16, 0.11, 0.19);
            }
            return vec3(-1.0);
        }
        vec2 wc = vec2(x / 0.88, y / 0.80);
        vec2 wid = floor(wc);
        vec2 wf = fract(wc);
        float lit = hash12(wid + vec2(11.3, 4.7));
        vec3 base = vec3(0.28, 0.20, 0.32);
        if (y > 2.60) {
            base = vec3(0.56, 0.38, 0.44);
        } else if (abs(wf.x - 0.5) < 0.24 && abs(wf.y - 0.54) < 0.25) {
            if (lit > 0.52) {
                vec3 warm = mix(vec3(1.0, 0.72, 0.38), vec3(0.84, 0.90, 1.0), step(0.82, lit));
                base = warm * (0.85 + 0.15 * sin(wf.y * 12.0));
            } else {
                base = vec3(0.18, 0.18, 0.32);
            }
        }
        return mix(base, vec3(0.92, 0.52, 0.42), 0.24);
    }

    vec3 wall_palette(float s) {
        int idx = int(floor(s * 5.0));
        if (idx == 0) return vec3(0.94, 0.88, 0.76);
        if (idx == 1) return vec3(0.82, 0.86, 0.77);
        if (idx == 2) return vec3(0.71, 0.83, 0.80);
        if (idx == 3) return vec3(0.92, 0.72, 0.62);
        return vec3(0.86, 0.76, 0.82);
    }

    // Ceiling light colour per apartment/office: warm lamp, cool office fluorescent, or dim TV room.
    vec3 room_lamp(vec2 id) {
        float r = hash12(id + vec2(3.7, 19.1));
        if (r < 0.30) return vec3(0.0);
        if (r < 0.46) return vec3(0.84, 0.92, 1.00);
        return vec3(1.00, 0.76, 0.48);
    }

    // Detailed back wall furnishings: sofas, framed paintings, bookshelves, potted plants, lamps.
    vec3 back_wall_art(float kind, float u, float v, vec3 wall_c, vec3 accent, vec2 id) {
        // Wooden baseboard trim & subtle crown molding.
        if (v < 0.065) return vec3(0.86, 0.80, 0.70);
        if (v > 0.94) return vec3(0.94, 0.91, 0.86);

        if (kind < 0.35) {
            // Mid-century plush sofa with cushions & framed artwork above.
            if (abs(u - 0.50) < 0.33) {
                float back_h = (abs(u - 0.50) < 0.27) ? 0.34 : 0.23;
                if (v < back_h) {
                    float seam = smoothstep(0.008, 0.022, abs(fract((u - 0.17) * 4.5) - 0.5));
                    float cush = (v < 0.16) ? 0.86 : 1.0;
                    return accent * cush * (0.85 + 0.15 * seam);
                }
            }
            // Gold-framed landscape painting centered over the sofa.
            if (abs(u - 0.50) < 0.15 && abs(v - 0.64) < 0.13) {
                if (abs(u - 0.50) < 0.125 && abs(v - 0.64) < 0.105) {
                    float py = (v - 0.535) / 0.21;
                    vec3 art = mix(vec3(0.28, 0.45, 0.56), vec3(0.94, 0.76, 0.48), smoothstep(0.35, 0.75, py));
                    if (py < 0.38 + 0.08 * sin(u * 35.0)) art = vec3(0.22, 0.32, 0.30);
                    return art;
                }
                return vec3(0.62, 0.48, 0.24);
            }
            // Standing warm floor lamp on the right.
            if (abs(u - 0.86) < 0.012 && v < 0.66) return vec3(0.35, 0.28, 0.22);
            if (abs(u - 0.86) < 0.065 && v > 0.62 && v < 0.76) return vec3(1.0, 0.90, 0.66);
        } else if (kind < 0.68) {
            // Tall wooden bookshelf packed with colorful books + framed poster beside it.
            if (u > 0.10 && u < 0.48 && v < 0.84) {
                float shelf = fract(v * 5.0);
                if (shelf < 0.14 || u < 0.13 || u > 0.45 || v > 0.81) {
                    return vec3(0.40, 0.26, 0.16);
                }
                float book_id = floor(u * 42.0);
                float row_id = floor(v * 5.0);
                float bh = 0.55 + 0.36 * hash13(vec3(book_id, row_id, id.x));
                if (shelf < bh) {
                    float bc = hash13(vec3(book_id, row_id, id.y + 6.0));
                    vec3 bcol = mix(accent, vec3(0.92, 0.84, 0.64), bc);
                    if (bc > 0.75) bcol = vec3(0.75, 0.28, 0.24);
                    return bcol * (0.85 + 0.15 * fract(u * 42.0));
                }
                return vec3(0.11, 0.08, 0.07);
            }
            // Cozy armchair & framed print on right half.
            if (u > 0.60 && u < 0.86 && v < 0.30) return accent * 0.92;
            if (abs(u - 0.73) < 0.11 && abs(v - 0.60) < 0.13) {
                if (abs(u - 0.73) < 0.09 && abs(v - 0.60) < 0.11) return mix(vec3(0.94, 0.90, 0.82), accent, step(0.58, v));
                return vec3(0.24, 0.18, 0.15);
            }
        } else {
            // Potted leafy plant in ceramic pot + wooden credenza + modern wall art.
            if (u > 0.14 && u < 0.62 && v < 0.26) {
                float drawer = smoothstep(0.01, 0.02, abs(v - 0.14));
                return vec3(0.48, 0.30, 0.19) * (0.86 + 0.14 * drawer);
            }
            // Ceramic pot + lush green plant foliage.
            if (abs(u - 0.79) < 0.068 && v < 0.16) return vec3(0.74, 0.42, 0.28);
            vec2 leaf_p = vec2((u - 0.79) * 1.45, v - 0.36);
            float ang = atan(leaf_p.y, leaf_p.x);
            float leaf_r = 0.155 + 0.035 * sin(ang * 7.0 + id.x * 3.0);
            if (length(leaf_p) < leaf_r) {
                float lv = hash12(floor(vec2(u * 38.0, v * 32.0)));
                return mix(vec3(0.14, 0.36, 0.21), vec3(0.32, 0.60, 0.34), lv);
            }
            // Wide modern diptych painting above the credenza.
            if (abs(u - 0.38) < 0.19 && abs(v - 0.58) < 0.14) {
                if (abs(u - 0.38) < 0.17 && abs(v - 0.58) < 0.12) {
                    vec3 c1 = vec3(0.86, 0.56, 0.36);
                    vec3 c2 = vec3(0.26, 0.42, 0.54);
                    return mix(c1, c2, smoothstep(0.22, 0.54, u + 0.2 * sin(v * 14.0)));
                }
                return vec3(0.25, 0.20, 0.18);
            }
        }
        return wall_c;
    }

    // Ray-box interior mapping: intersect the view ray with the 5 interior surfaces of a room cell.
    vec3 trace_room(vec2 id, vec2 orig, vec3 dir, float t) {
        float tx = (dir.x > 0.0) ? (CELL_W - orig.x) / dir.x : ((dir.x < 0.0) ? -orig.x / dir.x : 1e9);
        float ty = (dir.y > 0.0) ? (FLOOR_H - orig.y) / dir.y : ((dir.y < 0.0) ? -orig.y / dir.y : 1e9);
        float tz = ROOM_D / max(dir.z, 1e-4);
        float dist = min(tx, min(ty, tz));

        vec3 hp = vec3(orig.x + dir.x * dist, orig.y + dir.y * dist, dir.z * dist);
        float seed = hash12(id + vec2(1.7, 5.3));
        vec3 wall_c = wall_palette(seed);
        vec3 accent = wall_palette(fract(seed * 7.31)) * 0.58;

        vec3 alb;
        if (dist == tz) {
            alb = back_wall_art(fract(seed * 13.7), hp.x / CELL_W, hp.y / FLOOR_H, wall_c, accent, id);
        } else if (dist == ty && dir.y < 0.0) {
            // Oak hardwood floorboards + cozy woven area rug in the center of the room.
            float plank = fract(hp.x * 6.5);
            alb = mix(vec3(0.42, 0.27, 0.18), vec3(0.54, 0.36, 0.24), smoothstep(0.05, 0.15, plank));
            if (abs(hp.x - CELL_W * 0.5) < 0.42 && abs(hp.z - ROOM_D * 0.55) < 0.34) {
                float border = step(0.36, abs(hp.x - CELL_W * 0.5)) + step(0.28, abs(hp.z - ROOM_D * 0.55));
                alb = mix(accent * 1.15, vec3(0.88, 0.82, 0.72), clamp(border, 0.0, 1.0) * 0.55);
            }
        } else if (dist == ty) {
            // Plaster ceiling.
            alb = vec3(0.94, 0.92, 0.88);
        } else {
            // Left and right side walls with baseboard trim & optional framed mirror/picture.
            if (hp.y < 0.065) {
                alb = vec3(0.88, 0.83, 0.74);
            } else {
                alb = wall_c * 0.86;
                if (abs(hp.z - ROOM_D * 0.55) < 0.16 && abs(hp.y - 0.58) < 0.14) {
                    alb = (abs(hp.z - ROOM_D * 0.55) < 0.13 && abs(hp.y - 0.58) < 0.11)
                        ? mix(vec3(0.86, 0.80, 0.66), accent, 0.45)
                        : vec3(0.28, 0.21, 0.16);
                }
            }
        }

        // Soft 3D interior room corner ambient occlusion.
        float ao_x = smoothstep(0.0, 0.16, min(hp.x, CELL_W - hp.x));
        float ao_y = smoothstep(0.0, 0.14, min(hp.y, FLOOR_H - hp.y));
        float ao_z = smoothstep(0.0, 0.18, ROOM_D - hp.z);
        float room_ao = 0.68 + 0.32 * (0.4 + 0.6 * ao_x * ao_y * (0.55 + 0.45 * ao_z));

        vec3 lamp = room_lamp(id);
        if (lamp.r < 0.01) {
            // Dim evening room: dusk skylight + optional flickering blue-cyan TV glow!
            float has_tv = step(0.55, fract(seed * 3.17));
            float flicker = 0.65 + 0.25 * sin(t * 9.5 + id.x * 3.1) + 0.15 * sin(t * 23.0 + id.y * 7.3);
            float tv = has_tv * flicker / (1.0 + 5.0 * (hp.z - ROOM_D * 0.85) * (hp.z - ROOM_D * 0.85));
            vec3 dim_l = vec3(0.15 + 0.26 * tv, 0.16 + 0.44 * tv, 0.30 + 0.78 * tv);
            return alb * dim_l * room_ao;
        }

        // Glowing ceiling pendant / recessed office fixture.
        vec3 to_lamp = hp - vec3(CELL_W * 0.5, FLOOR_H, ROOM_D * 0.46);
        float d2 = dot(to_lamp, to_lamp);
        if (dist == ty && dir.y > 0.0 && d2 < 0.018) {
            return mix(vec3(1.0, 0.97, 0.88), vec3(0.94, 0.98, 1.0), step(0.95, lamp.b));
        }
        float atten = 0.54 + 1.55 / (1.0 + 2.9 * d2);
        return alb * lamp * atten * room_ao;
    }

    // Classical Manhattan limestone piers, cornice crown, and terracotta spandrels.
    vec3 facade_wall(float hy, float u, float v, vec3 glow) {
        vec3 shade_c = vec3(0.46, 0.43, 0.62);
        vec3 warm_sun = vec3(0.96, 0.66, 0.56);
        vec3 env = mix(shade_c, warm_sun, clamp((hy - 1.9) / 3.2, 0.0, 1.0));

        // Roof cornice molding & shadow frieze.
        if (hy > ROOF - 0.30) {
            float frieze = (hy < ROOF - 0.22) ? 0.52 : (hy > ROOF - 0.08 ? 1.12 : 0.96);
            return vec3(0.86, 0.76, 0.68) * env * frieze;
        }
        // Sculpted fluted limestone piers between window bays.
        float au = abs(u);
        if (au > WIN_W * 0.5 + 0.09) {
            float flute = 0.96 + 0.08 * cos((au - WIN_W * 0.5 - 0.09) * 34.0);
            float stone_blocks = 0.95 + 0.05 * smoothstep(0.02, 0.08, fract(hy * 2.5));
            return vec3(0.83, 0.72, 0.64) * env * flute * stone_blocks * (1.06 - 0.42 * (au - 0.44));
        }
        // Terracotta spandrels & carved limestone stringcourse bands.
        bool is_band = abs(v - 0.065) < 0.026 || abs(v - SILL - WIN_H - 0.075) < 0.022;
        vec3 base = is_band ? vec3(0.80, 0.70, 0.60) : vec3(0.56, 0.28, 0.25);
        // Subtle warm interior light spilling across the stone sill below each lit window.
        float sill_spill = max(0.0, 1.0 - abs(v - SILL) * 6.5) * 0.38;
        return base * env + glow * sill_spill;
    }

    vec3 trace_pixel(vec2 sxy, bool rooms_on, float t) {
        float cos_y = u_rot.x;
        float sin_y = u_rot.y;
        float pitch = u_rot.z;

        float ax = (sxy.x - 0.5) * 1.48;
        float ay = (0.5 - sxy.y) * 0.92 + pitch;
        vec3 dir = vec3(ax * cos_y + sin_y, ay, cos_y - ax * sin_y);

        float inv_z = 1.0 / max(dir.z, 0.001);
        float hx = u_cam.x + dir.x * u_cam.z * inv_z;
        float hy = u_cam.y + dir.y * u_cam.z * inv_z;

        // Past the skyscraper corner or above its cornice: Manhattan dusk skyline & neighboring mid-rise.
        if (hx < EDGE || hy > ROOF) {
            float far_t = (u_cam.z + 6.2) * inv_z;
            float nx = u_cam.x + dir.x * far_t;
            float ny = u_cam.y + dir.y * far_t;
            if (ny < 3.95 && nx > -13.5) {
                vec3 nb = neighbour_building(nx, ny);
                if (nb.x >= 0.0) return nb;
            }
            return skyline(dir);
        }

        vec2 cell_id = vec2(floor(hx / CELL_W), floor(hy / FLOOR_H));
        float u = hx - (cell_id.x + 0.5) * CELL_W;
        float v = hy - cell_id.y * FLOOR_H;
        vec3 glow = room_lamp(cell_id);

        if (abs(u) > WIN_W * 0.5 || v < SILL || v > SILL + WIN_H || hy > ROOF - 0.31) {
            return facade_wall(hy, u, v, glow);
        }

        // Step inside the recessed stone window reveal to reach the glass plane.
        float gu = u + dir.x * inv_z * REVEAL;
        float gv = v + dir.y * inv_z * REVEAL;
        vec3 shade_c = vec3(0.46, 0.43, 0.62);

        if (gu > WIN_W * 0.5 || gv < SILL) {
            // Sunlit window sill & right jamb catching warm room glow.
            return vec3(0.74, 0.61, 0.55) * shade_c + glow * 0.30;
        }
        if (gu < -WIN_W * 0.5 || gv > SILL + WIN_H) {
            // Deep shadowed lintel & left jamb.
            return vec3(0.35, 0.27, 0.33) * shade_c + glow * 0.16;
        }

        // Crisp bronze window frame, center vertical mullion, and upper transom bar.
        if (abs(gu) > WIN_W * 0.5 - 0.028 || abs(gu) < 0.013 || abs(gv - SILL - 0.64 * WIN_H) < 0.014) {
            return vec3(0.24, 0.19, 0.21);
        }

        // Interior mapping ON: true camera parallax ray into the 3D box.
        // Interior mapping OFF: fixed straight-on lookup (flat sticker behind glass).
        vec3 rdir = rooms_on
            ? dir
            : vec3(gu * 0.95, gv - SILL - WIN_H * 0.5, 1.85);

        // Curtains & blinds sit flush behind the glass so they stay flat while rooms shift behind them.
        float c_roll = hash12(cell_id + vec2(9.1, 2.7));
        bool has_curtain = c_roll < 0.32 && abs(gu) > WIN_W * 0.28;
        bool has_blinds = c_roll >= 0.32 && c_roll < 0.44 && gv > SILL + WIN_H * 0.68;

        vec3 inside;
        if (has_curtain) {
            vec3 curt_c = mix(vec3(0.86, 0.64, 0.54), vec3(0.84, 0.80, 0.72), step(0.16, c_roll));
            vec3 lit_k = (glow.r > 0.01) ? glow : vec3(0.22, 0.24, 0.38);
            float pleat = 0.76 + 0.24 * sin(gu * 95.0);
            inside = curt_c * lit_k * pleat * 0.92;
        } else if (has_blinds) {
            vec3 lit_k = (glow.r > 0.01) ? glow : vec3(0.22, 0.24, 0.38);
            float slat = 0.72 + 0.28 * sin(gv * 140.0);
            inside = vec3(0.88, 0.86, 0.80) * lit_k * slat * 0.88;
        } else {
            inside = trace_room(cell_id, vec2(gu + CELL_W * 0.5, gv), rdir, t);
        }

        // Physical Fresnel glass reflection of the Manhattan sunset sky (with subtle pane wobble).
        vec2 pane_tilt = (vec2(hash12(cell_id + 13.0), hash12(cell_id + 29.0)) - 0.5) * 0.035;
        vec3 glass_n = normalize(vec3(pane_tilt.x, pane_tilt.y, -1.0));
        vec3 view_n = normalize(dir);
        vec3 refl_dir = reflect(view_n, glass_n);
        vec3 refl = sunset_sky(vec3(refl_dir.x, refl_dir.y, -refl_dir.z));
        float ndv = clamp(dot(-view_n, glass_n), 0.0, 1.0);
        float fresnel = 0.065 + 0.64 * pow(max(1.0 - ndv, 0.0), 3.0);

        return mix(inside, refl, fresnel);
    }

    void main() {
        bool rooms_on = u_rot.w > 0.5;
        float t = u_cam.w;

        // Crisp 2-sample vertical/diagonal anti-aliasing keeps mullions & skyline spires razor-sharp.
        vec2 px = vec2(1.0 / 960.0, 1.0 / 600.0);
        vec3 c0 = trace_pixel(uv + vec2(-0.25 * px.x, -0.25 * px.y), rooms_on, t);
        vec3 c1 = trace_pixel(uv + vec2(0.25 * px.x, 0.25 * px.y), rooms_on, t);
        vec3 col = (c0 + c1) * 0.5;

        // Gentle filmic highlight rolloff so warm sunset & glowing ceiling fixtures shine cleanly.
        col = col / (1.0 + 0.18 * col);
        col = pow(max(col, vec3(0.0)), vec3(0.96));
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_cam: float4,
    u_rot: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "interior-mapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(INTERIOR_FS);
        built = true;
    }

    // Swing smoothly past the skyscraper on its own, or follow the pointer when hovering.
    let pan = if hover { (px - 80.0) / 48.0 } else { 1.15 * sin(time * 0.45) };
    let pitch = if hover { (50.0 - py) / 360.0 } else { 0.03 * sin(time * 0.35) };
    let yaw = -0.34 + 0.085 * pan;
    let rooms_on = if toggle("rooms") { 1.0 } else { 0.0 };

    let pack = Numbers {
        float4 { (pan * 1.65) as f32, 4.18, 3.85, time as f32 },
        float4 { cos(yaw) as f32, sin(yaw) as f32, pitch as f32, rooms_on },
    };

    fill_screen(effect, pack);
}
