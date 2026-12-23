namespace shared_input_lesson;
import stage;
import std;
import math;

// A test chamber cut open from the front: two corridors, one above the other.
fn corridor(z: f64, c: const u8[:]) {
    shape3(BLOCK, 72, 44, z - 3, 148, 26, 6, "#5d6a96", GRAIN);
    shape3(BLOCK, 72, 57.2, z - 1.2, 148, 0.8, 1.6, c, NEON);
    for i in 13 {
        let x = 4 + i * 11.4;
        shape3(BLOCK, x, 44, z, 11, 24, 0.8, if i % 2 == 0 { "#e8ecf8" } else { "#dbe1f1" }, GRAIN);
        for k in 2 {
            shape3(BLOCK, x, 31, z + 6 + k * 11.2, 11, 1, 10.8, if (i + k) % 3 == 0 { "#c9d2ea" } else { "#d8dff2" }, GRAIN);
        }
    }
    shape3(BLOCK, 72, 31.6, z + 22, 148, 1.4, 1, c, NEON);
}

// The light over the plate, so you can see from anywhere whether it is held.
fn plate(x: f64, z: f64, on: bool, t: f64) {
    let c = if on { "#3df5a4" } else { "#ff5a6a" };
    shape3(DRUM, x, 44, z + 0.9, 17, 17, 1.2, "#3b4570", METAL);
    shape3(DRUM, x, 44, z + (if on { 1.2 } else { 1.9 }), 13, 13, 1.4, c, NEON);
    rod3(x, 31.8, z + 1, x, 31.8, z + 16, 0.5, c, NEON);
    shape3(BALL, x, 32, z + 17, 4.6, 2, 4.6, c, NEON);
    if on { hoop3(x, 44, z + 2 + 6 * ((t * 1.5) % 1.0), 8, 0.4 * (1 - (t * 1.5) % 1.0), c, NEON); }
}

// Both bodies consume the same displacements. Resolve a wall for each
// body separately. Lost motion stays lost after the input reverses.
export "shared-input" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let barrier = number_control("wall", 87);
    let separate = toggle("local");
    let time = t % 5;
    let right = min(80, time * 40);
    let back = clamp((time - 2.5) * 30, 0, 46);
    let command = if time < 2 { 1.0 } else if time > 2.5 && back < 46 { -1.0 } else { 0.0 };

    scene3(t, -0.07 + angle3(), 0.30, 1.06, "#2b2f63", "#5a5a9c", 74, 44, 24, 420);
    night3(0.95);
    // Ceiling lamps, so both corridors read clearly.
    for i in 2 { torch3(40 + i * 66.0, 84, 34, 0, 2 * PI, 120, "#77736c", 0.4); }
    for i in 14 {
        // Pipes and lamps of the building behind.
        let x = -30 + i * 17.0;
        shape3(BLOCK, x, 8, 26, 12, 4, 110, if i % 2 == 0 { "#454b86" } else { "#3d437b" }, GRAIN);
        shape3(BLOCK, x, 10.4, 10 + i * 23 % 50, 2, 0.6, 6, "#ffcf7a", NEON);
    }
    let floors = [29.0, 0.0];
    let coats = ["#ffb52e", "#22c3a6"];
    var lit = 0;
    for i in 2 {
        let z = floors[i];
        let limit = if i == 0 || !separate { barrier - 6 } else { 140.0 };
        let x = max(7, min(limit, 26 + right) - back);
        let spot = if i == 0 { 35.0 } else { 60.0 };
        let on = abs(x - spot) <= 5;
        if on { lit += 1; }
        corridor(z, coats[i]);
        plate(spot, z, on, t);
        let blocked = command > 0 && 26 + right > limit;
        push3(x + (if blocked { 0.5 * sin(t * 40) } else { 0.0 }), 44, z + 0.6 + (if on { 0.9 } else { 1.2 }), -PI / 2 * command, 0, 0, 1.05);
        bot3(x * 0.44, coats[i]);
        pop3();
        // The same command arrives at both robots.
        if command != 0 {
            for k in 3 {
                let u = (t * 2 + k / 3.0) % 1.0;
                shape3(CONE, x + command * (9 + 9 * u), 44, z + 9, 3.2 * (1 - u) + 0.6, 3.2 * (1 - u) + 0.6, 3.6, if blocked { "#ff5a6a" } else { "#ffffff" }, NEON, 0, 0, command * PI / 2);
            }
        }
    }
    // The upper wall, which only the upper robot meets.
    shape3(BLOCK, barrier + 4, 44, 39.4, 6, 23, 20, "#ff8a4c", GRAIN);
    for k in 5 { shape3(BLOCK, barrier + 4, 55.7, 32 + k * 4.2, 6.2, 0.5, 1.8, if k % 2 == 0 { "#2b2f55" } else { "#ffd9a8" }); }
    if !separate {
        // One shared result: the lower robot stops at a wall it cannot see.
        shape3(BLOCK, barrier + 4, 44, 10.4, 6, 23, 20, "#ff9f70", GHOST);
    }

    // Two doors that slide up once both plates are held.
    let open = if lit == 2 { 1.0 } else { 0.0 };
    for i in 2 {
        let z = floors[i];
        shape3(BLOCK, 144, 44, z + 11, 5, 26, 23, "#454e7e", METAL);
        shape3(BLOCK, 141, 44, z + 9 + 12 * open, 3, 18, 17 * (1 - 0.8 * open), if lit == 2 { "#3df5a4" } else { "#c24861" }, if lit == 2 { NEON } else { METAL });
        shape3(BLOCK, 141, 57.2, z + 11, 5, 0.6, 20, if lit == 2 { "#3df5a4" } else { "#ff5a6a" }, NEON);
    }
    finish3();

    round_rect(3, 88, 58, 9, 2.2, "rgba(20,22,54,0.90)");
    label("BOTH GET", 7, 90.4, "#b7bfe8", 4.4);
    label(if command > 0 { "RIGHT" } else if command < 0 { "LEFT" } else { "STOP" }, 57, 90.4, "#ffffff", 4.4, 2);
    round_rect(116, 88, 41, 9, 2.2, "rgba(20,22,54,0.90)");
    label(if lit == 2 { "DOOR OPEN" } else if lit == 1 { "1 OF 2 HELD" } else { "0 OF 2 HELD" }, 136.5, 90.4, if lit == 2 { "#7dffc6" } else { "#ff9fab" }, 4.4, 1);
}
