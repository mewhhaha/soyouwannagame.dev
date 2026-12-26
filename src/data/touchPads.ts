import type { PadKey } from "../engine/runner";

export type TouchPad = {
  /** x: left and right. y: up and down. xy: all eight directions. lanes: four separate arrows. */
  move?: "x" | "y" | "xy" | "lanes";
  /** the buttons under the right thumb, named for what they do in this lesson */
  buttons: [key: PadKey, label: string][];
  /** what the keyboard hint says beyond which key is which */
  tip?: string;
};

const pad = (move: TouchPad["move"], buttons: TouchPad["buttons"] = [], tip?: string): TouchPad => ({
  move,
  buttons,
  tip,
});
const walk = pad("xy");
const steer = pad("x");
const run = pad("x", [["jump", "Jump"]]);

/** On-screen controls for each playable lesson. Lessons you play by touching the picture have none. */
export const TOUCH_PADS: Record<string, TouchPad> = {
  "diagonal-speed": walk,
  "grass-sway": run,
  "sand-trails": walk,
  "time-rewind": pad(
    "x",
    [
      ["action", "Rewind"],
      ["jump", "Jump"],
    ],
    "Hold Rewind to run time backwards.",
  ),
  "coyote-time": run,
  "corner-correction": run,
  "jump-buffer": run,
  "fall-gravity": pad("x", [["jump", "Jump"]], "Hold Jump to go higher."),
  "apex-hang": run,
  "air-control": run,
  "dash-trail": pad("xy", [
    ["action", "Dash"],
    ["jump", "Jump"],
  ]),
  "time-moves-when-you-move": walk,
  "bullet-hell-hitbox": pad("xy", [["action", "Focus"]], "Hold Focus to slow down and squeeze through."),
  "pickup-feedback": run,
  "juice-layers": steer,
  "gun-feel": pad("x", [["action", "Shoot"]]),
  "physics-sword": pad("xy", [["action", "Thrust"]], "With Canned swing on, Thrust swings."),
  "submarine-handling": walk,
  "ghost-replay": pad("x", [["action", "Gas"]]),
  "client-prediction": walk,
  "ghost-targeting": walk,
  "paddle-angle": steer,
  "screen-wrap": pad("x", [["up", "Thrust"]]),
  polarity: pad("xy", [["action", "Switch"]]),
  "invincibility-frames": run,
  "dodge-roll": pad("x", [["action", "Roll"]], "Roll toward the club."),
  "parry-window": pad(
    undefined,
    [["action", "Parry"]],
    "Press just before the red tick reaches the white line.",
  ),
  "air-juggle": pad(
    "x",
    [
      ["action", "Attack"],
      ["jump", "Jump"],
    ],
    "Launch it from the floor, then jump and keep hitting.",
  ),
  "percent-knockback": pad("x", [
    ["action", "Hit"],
    ["jump", "Jump"],
  ]),
  "trailing-hair": run,
  "ninja-rope": pad(
    "xy",
    [
      ["action", "Rope"],
      ["jump", "Jump"],
    ],
    "Rope fires or lets go. Left and right swing, up and down reel.",
  ),
  "soft-body": pad("x", [["jump", "Push up"]]),
  "procedural-legs": pad("xy", [], "Or touch the picture to make it follow you."),
  "active-ragdoll": pad(
    "x",
    [
      ["action", "Ball"],
      ["jump", "Jump"],
    ],
    "Ball throws one at you.",
  ),
  "one-way-platforms": pad("xy", [["jump", "Jump"]], "Hold down to drop through."),
  "moving-platforms": run,
  "slope-momentum": pad("x", [["jump", "Hop"]]),
  "pogo-bounce": pad(
    "xy",
    [
      ["action", "Strike"],
      ["jump", "Jump"],
    ],
    "Hold down and press Strike in the air.",
  ),
  "ledge-grab": pad("xy", [["jump", "Jump"]], "On a ledge, up climbs and down lets go."),
  "raycast-walls": walk,
  "pseudo-3d-road": pad("x", [
    ["down", "Brake"],
    ["up", "Gas"],
  ]),
  "lock-on-targeting": pad("xy", [["action", "Swing"]]),
  "destructible-terrain": pad("xy", [["action", "Fire"]], "Up and down aim."),
  "katamari-rolling": walk,
  "gravity-gun": pad(
    "xy",
    [
      ["action", "Pull"],
      ["jump", "Launch"],
    ],
    "Hold Pull to carry. Up and down aim.",
  ),
  "planet-gravity": run,
  "orbit-prediction": pad(undefined, [
    ["down", "Slow down"],
    ["up", "Speed up"],
  ]),
  "match-cascade": pad("xy", [["jump", "Pick"]], "Pick up a gem, then press a direction to swap it."),
  "rules-as-objects": pad("xy", [["jump", "Restart"]]),
  "gravity-flip": pad("x", [["action", "Flip"]]),
  "sliding-tiles": walk,
  "dynamic-split-screen": walk,
  "tank-controls": walk,
  "multi-target-camera": walk,
  "room-scroll": walk,
  "camera-collision": walk,
  "air-strafing": pad("x", [["up", "Push"]]),
  "rocket-jump": pad(
    "xy",
    [
      ["action", "Fire"],
      ["jump", "Jump"],
    ],
    "Up and down aim.",
  ),
  "recoil-pattern": pad("xy", [["action", "Fire"]], "Hold Fire and pull against the kick."),
  "regenerating-shield": walk,
  "bullet-time": pad(
    "x",
    [
      ["action", "Slow-mo"],
      ["jump", "Jump"],
    ],
    "Touch the picture to aim.",
  ),
  "alien-leash": walk,
  "enemy-telegraph": pad(
    "x",
    [
      ["action", "Counter"],
      ["jump", "Jump"],
    ],
    "Counter when it is open.",
  ),
  "lead-the-target": walk,
  "timed-hits": pad(undefined, [["action", "Hit"]], "Once per attack, just before the red line."),
  "typewriter-text": pad(undefined, [["action", "Skip"]]),
  "light-gem": pad("xy", [["action", "Creep"]]),
  "last-known-position": walk,
  "sound-propagation": pad("xy", [
    ["action", "Creep"],
    ["jump", "Run"],
  ]),
  "active-reload": pad(
    undefined,
    [["action", "Shoot"]],
    "Empty? Tap to reload, then tap again in the green zone.",
  ),
  "glory-kill": pad("xy", [["action", "Shoot"]], "Get close to a glowing enemy to finish it."),
  "combo-balance": pad(
    "xy",
    [
      ["action", "Trick"],
      ["jump", "Jump"],
    ],
    "Hold up as you land for a manual, then balance with left and right.",
  ),
  "damage-numbers": pad("y", [["action", "Fire"]]),
  "sticky-cursor": walk,
  "radial-menu": pad("xy", [["action", "Wheel"]], "Hold Wheel, then pick with a direction."),
  "offscreen-arrows": walk,
  "drift-boost": pad("x", [["jump", "Drift"]], "Hold Drift and steer as you land. Let go to boost."),
  "arcade-drift": pad("x", [["jump", "Drift"]]),
  "tire-grip": steer,
  "hover-suspension": pad("x", [["jump", "Kick up"]], "Left is slower, right is faster."),
  "note-highway": pad("lanes", [], "Tap each lane as its gem reaches the line."),
  "final-hit-drama": pad("x", [["action", "Fire"]]),
  "beat-window": pad(undefined, [["action", "Tap"]], "Tap on the beat."),
  "trajectory-preview": pad("xy", [["action", "Let go"]], "Up and down aim, left and right pull back."),
  "slide-hop": pad("x", [
    ["down", "Slide"],
    ["jump", "Jump"],
  ]),
  "climb-stamina": pad("xy", [["jump", "Leap"]], "Hold up to climb."),
  "rail-grind": run,
  "hill-diving": pad(undefined, [["jump", "Dive"]], "Hold to dive, let go to fly."),
  "offscreen-mercy": walk,
  "pickup-magnet": walk,
  "cloth-cape": run,
  "terrain-breath": pad(
    undefined,
    [
      ["jump", "Scoop"],
      ["action", "Pour"],
    ],
    "Touch the picture to choose where.",
  ),
  "god-hand": pad(undefined, [["jump", "Grab"]], "Touch the picture to move the hand."),
  "creature-training": pad(
    undefined,
    [
      ["jump", "Pet"],
      ["action", "Slap"],
    ],
    "Drag on the picture to lead it.",
  ),
  "posture-health": pad(undefined, [
    ["action", "Take a hit"],
    ["jump", "Potion"],
  ]),
  "ammo-on-the-gun": pad("xy", [
    ["action", "Shoot"],
    ["jump", "Reload"],
  ]),
  "paper-map": pad("xy", [["action", "Map"]], "Hold Map to read it. Left and right turn, up walks."),
  "fading-campfire": pad("xy", [], "Walk into a log to pick it up."),
  "coin-trail": run,
  "character-glance": pad("xy", [["action", "Search"]], "Watch where the hero looks."),
  "trap-demonstration": steer,
  "scorch-marks": walk,
  "safe-first-try": run,
  "tilt-the-floor": pad("xy", [], "Lean back early to slow down."),
  "axe-recall": pad(undefined, [["action", "Axe"]], "Press once to throw and again to call it back."),
  "unseen-statues": pad("xy", [], "Left and right turn the light. Look away and look back."),
  "mirror-shield": pad("xy", [], "Left and right turn the shield. Hold the beam on a sun."),
  "catch-bar": pad(undefined, [["action", "Reel"]], "Hold to lift the bar and let go to sink."),
  "points-of-sail": pad("x", [], "Keep the yellow dot out of the grey part of the ring."),
  "party-trail": walk,
};
