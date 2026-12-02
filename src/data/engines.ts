// Where each word lives in Godot and Unity. Every link was checked against the live docs.
export type DocLink = readonly [label: string, url: string];
export type EngineDocs = { godot?: DocLink[]; unity?: DocLink[]; note?: string };

const G = "https://docs.godotengine.org/en/stable/";
const gc = (cls: string, anchor = "") =>
  `${G}classes/class_${cls}.html${anchor && `#class-${cls.replace(/^@/, "")}-${anchor}`}`;
const gt = (path: string) => `${G}tutorials/${path}.html`;
const us = (api: string) => `https://docs.unity3d.com/ScriptReference/${api}.html`;
const um = (path: string) => `https://docs.unity3d.com/Manual/${path}.html`;
const urp = (page: string) =>
  `https://docs.unity3d.com/Packages/com.unity.render-pipelines.universal@17.0/manual/${page}.html`;
const cm = (page: string) =>
  `https://docs.unity3d.com/Packages/com.unity.cinemachine@3.1/manual/${page}.html`;

const AREA2D: DocLink = ["Using Area2D", gt("physics/using_area_2d")];
const TRIGGER_ENTER: DocLink = ["OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")];
const LIGHTS_2D: DocLink = ["2D lights and shadows", gt("2d/2d_lights_and_shadows")];
const URP_SHADOWS: DocLink = ["Shadows from 2D lights (URP)", urp("2DShadows")];
const CANVAS_SHADERS: DocLink = ["CanvasItem shaders", gt("shaders/shader_reference/canvas_item_shader")];
const SCREEN_SHADERS: DocLink = ["Screen-reading shaders", gt("shaders/screen-reading_shaders")];
const SPATIAL_SHADERS: DocLink = ["Spatial shaders", gt("shaders/shader_reference/spatial_shader")];
const POST_PROCESS: DocLink = ["Advanced post-processing", gt("shaders/advanced_postprocessing")];
const SHADER_GRAPH: DocLink = [
  "Shader Graph",
  "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/index.html",
];
const SG = (node: string, label: string): DocLink => [
  label,
  `https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/${node}.html`,
];
const CUSTOM_PASS: DocLink = [
  "Custom renderer feature (URP)",
  urp("renderer-features/create-custom-renderer-feature"),
];

const PLATFORM_MOVEMENT: EngineDocs = {
  godot: [["CharacterBody2D", gc("characterbody2d")]],
  unity: [["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")]],
};
const GRAVITY: EngineDocs = {
  godot: [
    ["CharacterBody2D", gc("characterbody2d")],
    ["Using CharacterBody2D", gt("physics/using_character_body_2d")],
  ],
  unity: [
    ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
    ["Physics2D.gravity", us("Physics2D-gravity")],
  ],
};

export const ENGINES: Record<string, EngineDocs> = {
  "z-fighting": {
    godot: [["Camera3D.near", gc("camera3d", "property-near")]],
    unity: [["Camera.nearClipPlane", us("Camera-nearClipPlane")]],
  },
  "shadow-acne": {
    godot: [["Light3D.shadow_bias", gc("light3d", "property-shadow-bias")]],
    unity: [["Light.shadowBias", us("Light-shadowBias")]],
  },
  "shadow-resolution": {
    godot: [["Shadow mapping", gt("3d/lights_and_shadows")]],
    unity: [["QualitySettings.shadowResolution", us("QualitySettings-shadowResolution")]],
  },
  mipmapping: {
    godot: [["Importing images (mipmaps)", gt("assets_pipeline/importing_images")]],
    unity: [["Texture.mipmapCount", us("Texture-mipmapCount")]],
  },
  "tile-seams": {
    note: "Pad each tile in the atlas by repeating its edge pixels, and keep the camera on whole pixels.",
    godot: [
      ["TileSetAtlasSource.use_texture_padding", gc("tilesetatlassource", "property-use-texture-padding")],
    ],
    unity: [["Sprite Atlas", um("sprite/atlas/atlas-landing")]],
  },
  "pixel-wobble": {
    godot: [["Multiple resolutions", gt("rendering/multiple_resolutions")]],
    unity: [["Pixel Perfect Camera (URP)", urp("2d-pixelperfect-ref")]],
  },
  "dark-halos": {
    godot: [["CanvasItemMaterial.blend_mode", gc("canvasitemmaterial", "property-blend-mode")]],
    unity: [["TextureImporter.alphaIsTransparency", us("TextureImporter-alphaIsTransparency")]],
  },
  "gamma-blending": {
    godot: [["Color.srgb_to_linear", gc("color", "method-srgb-to-linear")]],
    unity: [["Linear or gamma colour space", um("differences-linear-gamma-color-space")]],
  },
  "diagonal-speed": {
    godot: [["Input.get_vector", gc("input", "method-get-vector")]],
    unity: [["Vector2.ClampMagnitude", us("Vector2.ClampMagnitude")]],
  },
  "float-precision": {
    note: "When the player strays far from zero, shift every object back by the player's position so the player sits at the origin again.",
    godot: [["Large world coordinates", gt("physics/large_world_coordinates")]],
  },
  "screen-tearing": {
    godot: [["DisplayServer.window_set_vsync_mode", gc("displayserver", "method-window-set-vsync-mode")]],
    unity: [["QualitySettings.vSyncCount", us("QualitySettings-vSyncCount")]],
  },
  "ghost-collisions": {
    godot: [["CollisionPolygon2D (segments)", gc("collisionpolygon2d", "property-build-mode")]],
    unity: [["CompositeCollider2D", us("CompositeCollider2D")]],
  },
  "stable-dither": {
    note: "Look up the threshold with the view direction (a cube or sphere map around the camera) instead of the screen coordinate.",
    godot: [POST_PROCESS],
    unity: [CUSTOM_PASS],
  },
  "time-rewind": {
    note: "Not an engine feature. Push a snapshot of every moving object into a ring buffer each physics step, and pop them while rewinding.",
    godot: [["Idle and physics processing", gt("scripting/idle_and_physics_processing")]],
    unity: [["Time.fixedDeltaTime", us("Time-fixedDeltaTime")]],
  },
  "time-moves-when-you-move": {
    note: "Scale the time step of everything except the player by the player's speed, clamped to a small minimum.",
    godot: [["Engine.time_scale", gc("engine", "property-time-scale")]],
    unity: [["Time.timeScale", us("Time-timeScale")]],
  },
  "hit-flash": {
    note: "A sprite shader with a flash amount: mix every opaque pixel toward white, then animate the amount from 1 to 0 over a few frames.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  dissolve: {
    note: "Sample a noise texture, discard pixels below the threshold, and tint the band just above it.",
    godot: [CANVAS_SHADERS],
    unity: [SG("Simple-Noise-Node", "Simple Noise node"), SHADER_GRAPH],
  },
  shockwave: {
    godot: [SCREEN_SHADERS],
    unity: [CUSTOM_PASS],
  },
  "water-reflection": {
    note: "Flip the screen texture about the waterline and offset each row with a sine wave.",
    godot: [SCREEN_SHADERS],
    unity: [CUSTOM_PASS],
  },
  "grass-sway": {
    note: "Shear each blade's top vertices sideways by a wind wave plus a push away from the player; the roots stay put.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  bloom: {
    godot: [
      ["Environment.glow_enabled", gc("environment", "property-glow-enabled")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [["Bloom (URP)", urp("post-processing-bloom")]],
  },
  "sprite-stacking": {
    note: "No engine feature: draw each slice sprite rotated by the same angle, one pixel higher than the last.",
    godot: [["Node2D.rotation", gc("node2d", "property-rotation")]],
    unity: [["Transform.rotation", us("Transform-rotation")]],
  },
  "dither-fade": {
    godot: [SPATIAL_SHADERS],
    unity: [SG("Dither-Node", "Dither node"), SHADER_GRAPH],
  },
  "xray-silhouette": {
    note: "Draw the hero a second time with the depth test reversed, so only pixels hidden behind walls pass.",
    godot: [SPATIAL_SHADERS],
    unity: [
      ["Render Objects renderer feature (URP)", urp("renderer-features/renderer-feature-render-objects")],
    ],
  },
  "interior-mapping": {
    note: "In the window's fragment shader, intersect the view ray with an imaginary room box and colour by the face it hits.",
    godot: [SPATIAL_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "toon-outline": {
    godot: [POST_PROCESS],
    unity: [CUSTOM_PASS],
  },
  "palette-cycling": {
    note: "Store palette indices in the texture and look them up in a small palette texture whose offset you advance over time.",
    godot: [CANVAS_SHADERS],
  },
  "earthbound-backgrounds": {
    note: "In a fragment shader, offset UV.x by sin(UV.y × frequency + time) × amplitude.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "coyote-time": {
    note: "No engine has a coyote-time switch. Remember when the character last touched the ground and accept a jump for a few frames after.",
    godot: [
      ["CharacterBody2D.is_on_floor", gc("characterbody2d", "method-is-on-floor")],
      ["Timer", gc("timer")],
    ],
    unity: [["Time.deltaTime", us("Time-deltaTime")]],
  },
  "jump-buffer": {
    note: "Store the time of the last jump press. On landing, jump if that press is recent enough, then clear it.",
    ...PLATFORM_MOVEMENT,
  },
  "corner-correction": {
    note: "Neither engine does this for you. After a ceiling hit, test whether the body would fit a few pixels to either side, and move it there if so.",
    godot: [["PhysicsBody2D.test_move", gc("physicsbody2d", "method-test-move")]],
    unity: [["Rigidbody2D.Cast", us("Rigidbody2D.Cast")]],
  },
  "fall-gravity": {
    note: "Keep your own gravity value and multiply it while falling or after jump is released.",
    ...GRAVITY,
  },
  "apex-hang": {
    note: "Scale gravity down while jump is held and the vertical speed is close to zero.",
    ...GRAVITY,
  },
  "air-control": PLATFORM_MOVEMENT,
  "wall-jump": PLATFORM_MOVEMENT,
  "landing-shadow": {
    note: "Cast a ray straight down from the character and project a dark decal where it hits.",
    godot: [
      ["RayCast3D", gc("raycast3d")],
      ["Decal", gc("decal")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      ["Decals (URP)", urp("renderer-feature-decal")],
    ],
  },
  "attack-tokens": {
    note: "Not an engine feature. A small combat manager hands out a fixed number of tokens, and enemies ask for one before they attack.",
  },
  "aim-assist": {
    note: "Compare the angle between the aim direction and each target; bend the shot toward the closest one inside the cone.",
    godot: [["Vector2.angle_to", gc("vector2", "method-angle-to")]],
    unity: [["Vector2.Angle", us("Vector2.Angle")]],
  },
  "independent-upper-body": {
    godot: [["Node2D.look_at", gc("node2d", "method-look-at")]],
    unity: [["Transform.rotation", us("Transform-rotation")]],
  },
  "vision-cone": {
    godot: [["Vector2.dot", gc("vector2", "method-dot")]],
    unity: [["Vector2.Angle", us("Vector2.Angle")]],
  },
  "shadow-casting": {
    godot: [["LightOccluder2D", gc("lightoccluder2d")], LIGHTS_2D],
    unity: [URP_SHADOWS],
  },
  "roof-cutaway": {
    godot: [
      ["Area2D", gc("area2d")],
      ["CanvasItem.visible", gc("canvasitem", "property-visible")],
    ],
    unity: [TRIGGER_ENTER],
  },
  "fog-of-war": {
    godot: [["TileMapLayer", gc("tilemaplayer")]],
    unity: [["Tilemap", us("Tilemaps.Tilemap")]],
  },
  "bullet-hell-hitbox": {
    note: "Give the player a collider far smaller than its sprite, centred on the cockpit.",
    godot: [["CircleShape2D", gc("circleshape2d")]],
    unity: [["CircleCollider2D", us("CircleCollider2D")]],
  },
  hitbox: {
    godot: [["Area2D", gc("area2d")], AREA2D],
    unity: [["BoxCollider2D", us("BoxCollider2D")], TRIGGER_ENTER],
  },
  tunneling: {
    godot: [
      ["RigidBody2D.continuous_cd", gc("rigidbody2d", "property-continuous-cd")],
      ["RayCast2D", gc("raycast2d")],
    ],
    unity: [
      ["Rigidbody2D.collisionDetectionMode", us("Rigidbody2D-collisionDetectionMode")],
      ["Physics2D.Raycast", us("Physics2D.Raycast")],
    ],
  },
  "hit-stop": {
    godot: [["Engine.time_scale", gc("engine", "property-time-scale")]],
    unity: [["Time.timeScale", us("Time-timeScale")]],
  },
  "delta-time": {
    godot: [
      ["Idle and physics processing", gt("scripting/idle_and_physics_processing")],
      ["Engine.physics_ticks_per_second", gc("engine", "property-physics-ticks-per-second")],
    ],
    unity: [
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
      ["Handling variation in time", um("time-handling-variations")],
    ],
  },
  lerp: {
    note: "Use 1 − exp(−speed × delta) as the weight, not a constant.",
    godot: [["lerp()", gc("@globalscope", "method-lerp")]],
    unity: [
      ["Mathf.Lerp", us("Mathf.Lerp")],
      ["Mathf.Exp", us("Mathf.Exp")],
    ],
  },
  "squash-and-stretch": {
    godot: [["Tween.tween_property", gc("tween", "method-tween-property")]],
    unity: [["AnimationCurve", us("AnimationCurve")]],
    note: "Animate the sprite's scale around a pivot at its feet.",
  },
  "rubber-banding": {
    note: "Not an engine feature. Scale each rival's top speed by how far it is behind the leader.",
  },
  "dead-zone": {
    godot: [["Camera2D drag margins", gc("camera2d", "property-drag-horizontal-enabled")]],
    unity: [["Cinemachine Position Composer", cm("CinemachinePositionComposer")]],
  },
  "camera-look-ahead": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Camera", us("Camera")]],
  },
  "screen-shake": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Cinemachine Impulse", cm("CinemachineImpulse")]],
  },
  "palette-swap": {
    note: "Neither engine has a palette-swap switch. It's done with a small shader that looks up each colour in a palette texture.",
    godot: [CANVAS_SHADERS],
  },
  "texture-filtering": {
    godot: [
      ["CanvasItem.texture_filter", gc("canvasitem", "property-texture-filter")],
      ["Multiple resolutions", gt("rendering/multiple_resolutions")],
    ],
    unity: [
      ["Texture.filterMode", us("Texture-filterMode")],
      ["Texture import settings", um("class-TextureImporter")],
    ],
  },
  autotile: {
    godot: [["Terrain sets (autotiling)", `${gt("2d/using_tilesets")}#creating-terrain-sets-autotiling`]],
    unity: [
      ["Rule Tile", "https://docs.unity3d.com/Packages/com.unity.2d.tilemap.extras@4.0/manual/RuleTile.html"],
    ],
  },
};
