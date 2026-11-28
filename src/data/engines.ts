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
const SORTING_2D: DocLink = ["2D sorting", um("2DSorting")];
const CANVAS_SHADERS: DocLink = ["CanvasItem shaders", gt("shaders/shader_reference/canvas_item_shader")];

const PLATFORM_MOVEMENT: EngineDocs = {
  godot: [["CharacterBody2D", gc("characterbody2d")]],
  unity: [["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")]],
};

export const ENGINES: Record<string, EngineDocs> = {
  "pre-rendered-sprites": {
    godot: [["2D sprite animation", gt("2d/2d_sprite_animation")]],
    unity: [["Cut out sprites from a texture", um("sprite/sprite-editor/use-editor")]],
  },
  sprite: {
    godot: [["Sprite2D", gc("sprite2d")]],
    unity: [
      ["SpriteRenderer", us("SpriteRenderer")],
      ["Sprite Renderer component", um("class-SpriteRenderer")],
    ],
  },
  "sprite-sheet": {
    godot: [
      ["Sprite2D.hframes", gc("sprite2d", "property-hframes")],
      ["2D sprite animation", gt("2d/2d_sprite_animation")],
    ],
    unity: [["Cut out sprites from a texture", um("sprite/sprite-editor/use-editor")]],
  },
  "animation-frame": {
    godot: [
      ["AnimatedSprite2D", gc("animatedsprite2d")],
      ["SpriteFrames", gc("spriteframes")],
    ],
    unity: [
      ["Animator", us("Animator")],
      ["Mecanim animation system", um("AnimationOverview")],
    ],
  },
  "texture-atlas": {
    godot: [["AtlasTexture", gc("atlastexture")]],
    unity: [
      ["SpriteAtlas", us("U2D.SpriteAtlas")],
      ["Packing sprites into atlases", um("sprite/atlas/atlas-landing")],
    ],
  },
  pivot: {
    godot: [
      ["Sprite2D.centered", gc("sprite2d", "property-centered")],
      ["Sprite2D.offset", gc("sprite2d", "property-offset")],
    ],
    unity: [["Sprite.pivot", us("Sprite-pivot")]],
  },
  "nine-slice": {
    godot: [["NinePatchRect", gc("ninepatchrect")]],
    unity: [
      ["SpriteRenderer.drawMode", us("SpriteRenderer-drawMode")],
      ["9-slicing", um("9SliceSprites")],
    ],
  },
  alpha: {
    godot: [["CanvasItem.modulate", gc("canvasitem", "property-modulate")]],
    unity: [["SpriteRenderer.color", us("SpriteRenderer-color")]],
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
  tile: {
    godot: [["Using TileSets", gt("2d/using_tilesets")]],
    unity: [["Tile", us("Tilemaps.Tile")]],
  },
  tileset: {
    godot: [
      ["TileSet", gc("tileset")],
      ["Using TileSets", gt("2d/using_tilesets")],
    ],
    unity: [["Tilemaps", um("tilemaps/tilemaps-landing")]],
  },
  tilemap: {
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["Using TileMaps", gt("2d/using_tilemaps")],
    ],
    unity: [
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Tilemap component", um("class-Tilemap")],
    ],
  },
  autotile: {
    godot: [["Terrain sets (autotiling)", `${gt("2d/using_tilesets")}#creating-terrain-sets-autotiling`]],
    unity: [
      ["Rule Tile", "https://docs.unity3d.com/Packages/com.unity.2d.tilemap.extras@4.0/manual/RuleTile.html"],
    ],
  },
  parallax: {
    godot: [
      ["Parallax2D", gc("parallax2d")],
      ["2D parallax", gt("2d/2d_parallax")],
    ],
    note: "Unity has no parallax component. Move each background layer by a fraction of the camera's movement in a script.",
  },
  "y-sort": {
    godot: [["CanvasItem.y_sort_enabled", gc("canvasitem", "property-y-sort-enabled")]],
    unity: [["TransparencySortMode.CustomAxis", us("TransparencySortMode.CustomAxis")], SORTING_2D],
  },
  "draw-order": {
    godot: [
      ["CanvasItem.z_index", gc("canvasitem", "property-z-index")],
      ["Canvas layers", gt("2d/canvas_layers")],
    ],
    unity: [["Renderer.sortingOrder", us("Renderer-sortingOrder")], SORTING_2D],
  },
  isometric: {
    godot: [["TileSet.tile_shape", gc("tileset", "property-tile-shape")]],
    unity: [
      ["Isometric tilemaps", um("Tilemap-Isometric")],
      ["GridLayout.CellLayout.Isometric", us("GridLayout.CellLayout.Isometric")],
    ],
  },
  shadow: { godot: [LIGHTS_2D], unity: [URP_SHADOWS] },
  "blob-shadow": {
    note: "There's no special feature for this in either engine. It's an ordinary dark, see-through sprite kept on the ground under the character.",
    godot: [["Sprite2D", gc("sprite2d")]],
    unity: [["SpriteRenderer", us("SpriteRenderer")]],
  },
  "drop-shadow": {
    godot: [["Label shadow offset", gc("label", "theme-constant-shadow-offset-x")]],
    note: "For sprites, both engines do this by drawing a darkened copy behind the original.",
  },
  "cast-shadow": {
    note: "Usually built by hand: a darkened copy of the sprite, squashed and skewed away from the light.",
    godot: [["Node2D.skew", gc("node2d", "property-skew")]],
  },
  "shadow-casting": {
    godot: [["LightOccluder2D", gc("lightoccluder2d")], LIGHTS_2D],
    unity: [URP_SHADOWS],
  },
  "soft-shadow": {
    godot: [["Light2D.shadow_filter", gc("light2d", "property-shadow-filter")]],
    unity: [URP_SHADOWS],
  },
  "point-light": {
    godot: [["PointLight2D", gc("pointlight2d")]],
    unity: [["Create a 2D light (URP)", urp("2DLightProperties")]],
  },
  "ambient-light": {
    godot: [["CanvasModulate", gc("canvasmodulate")]],
    unity: [["2D lighting in URP (Global light)", urp("Lights-2D-intro")]],
  },
  "normal-map": {
    godot: [["Normal and specular maps", `${gt("2d/2d_lights_and_shadows")}#normal-and-specular-maps`]],
    unity: [["Add a normal map to a sprite (URP)", urp("SecondaryTextures")]],
  },
  "additive-blending": {
    godot: [["CanvasItemMaterial.blend_mode", gc("canvasitemmaterial", "property-blend-mode")]],
    unity: [["Blend command", um("SL-Blend")]],
  },
  bloom: {
    godot: [["Environment.glow_enabled", gc("environment", "property-glow-enabled")]],
    unity: [["Bloom (URP)", urp("post-processing-bloom")]],
  },
  camera: {
    godot: [["Camera2D", gc("camera2d")]],
    unity: [
      ["Camera", us("Camera")],
      ["Cinemachine", cm("index")],
    ],
  },
  "camera-follow": {
    godot: [["Camera2D.position_smoothing_enabled", gc("camera2d", "property-position-smoothing-enabled")]],
    unity: [
      ["Cinemachine Follow", cm("CinemachineFollow")],
      ["Vector3.SmoothDamp", us("Vector3.SmoothDamp")],
    ],
  },
  "dead-zone": {
    godot: [["Camera2D drag margins", gc("camera2d", "property-drag-horizontal-enabled")]],
    unity: [["Cinemachine Position Composer", cm("CinemachinePositionComposer")]],
  },
  "screen-shake": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Cinemachine Impulse", cm("CinemachineImpulse")]],
  },
  culling: {
    godot: [["VisibleOnScreenNotifier2D", gc("visibleonscreennotifier2d")]],
    unity: [
      ["OnBecameVisible", us("MonoBehaviour.OnBecameVisible")],
      ["Renderer.isVisible", us("Renderer-isVisible")],
    ],
  },
  "delta-time": {
    godot: [["Idle and physics processing", gt("scripting/idle_and_physics_processing")]],
    unity: [
      ["Time.deltaTime", us("Time-deltaTime")],
      ["Handling variation in time", um("time-handling-variations")],
    ],
  },
  lerp: {
    godot: [["lerp()", gc("@globalscope", "method-lerp")]],
    unity: [
      ["Mathf.Lerp", us("Mathf.Lerp")],
      ["Vector2.Lerp", us("Vector2.Lerp")],
    ],
  },
  easing: {
    godot: [["Tween.set_ease", gc("tween", "method-set-ease")]],
    unity: [
      ["AnimationCurve", us("AnimationCurve")],
      ["Mathf.SmoothStep", us("Mathf.SmoothStep")],
    ],
  },
  tween: {
    godot: [
      ["Tween", gc("tween")],
      ["Tween.tween_property", gc("tween", "method-tween-property")],
    ],
    unity: [["AnimationCurve", us("AnimationCurve")]],
    note: "Unity has no built-in tween. Most projects use a tweening package or drive values with an AnimationCurve.",
  },
  "squash-and-stretch": {
    godot: [["Tween.tween_property", gc("tween", "method-tween-property")]],
    unity: [["AnimationCurve", us("AnimationCurve")]],
    note: "Animate the sprite's scale around a pivot at its feet.",
  },
  gravity: {
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["Using CharacterBody2D", gt("physics/using_character_body_2d")],
    ],
    unity: [
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
      ["Physics2D.gravity", us("Physics2D-gravity")],
    ],
  },
  "vision-cone": {
    godot: [["Vector2.dot", gc("vector2", "method-dot")]],
    unity: [["Vector2.Angle", us("Vector2.Angle")]],
  },
  "independent-upper-body": {
    godot: [["Node2D.look_at", gc("node2d", "method-look-at")]],
    unity: [["Transform.rotation", us("Transform-rotation")]],
  },
  "line-of-sight": {
    godot: [["RayCast2D", gc("raycast2d")]],
    unity: [["Physics2D.Linecast", us("Physics2D.Linecast")]],
  },
  "twin-stick": {
    godot: [["Input.get_vector", gc("input", "method-get-vector")]],
    unity: [["Vector2", us("Vector2")]],
  },
  strafing: {
    godot: [["CharacterBody2D", gc("characterbody2d")]],
    unity: [["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")]],
  },
  "camera-look-ahead": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Camera", us("Camera")]],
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
  "jump-buffer": PLATFORM_MOVEMENT,
  "variable-jump-height": PLATFORM_MOVEMENT,
  "double-jump": PLATFORM_MOVEMENT,
  "wall-slide": PLATFORM_MOVEMENT,
  "wall-jump": PLATFORM_MOVEMENT,
  "moving-platform": PLATFORM_MOVEMENT,
  "air-control": PLATFORM_MOVEMENT,
  "one-way-platform": {
    godot: [["CollisionShape2D.one_way_collision", gc("collisionshape2d", "property-one-way-collision")]],
    unity: [["PlatformEffector2D", us("PlatformEffector2D")]],
  },
  "coyote-time": {
    note: "No engine has a coyote-time switch. Remember when the character last touched the ground and accept a jump for a few frames after.",
    godot: [
      ["CharacterBody2D.is_on_floor", gc("characterbody2d", "method-is-on-floor")],
      ["Timer", gc("timer")],
    ],
    unity: [["Time.deltaTime", us("Time-deltaTime")]],
  },
  "hit-stop": {
    godot: [["Engine.time_scale", gc("engine", "property-time-scale")]],
    unity: [["Time.timeScale", us("Time-timeScale")]],
  },
  particles: {
    godot: [
      ["GPUParticles2D", gc("gpuparticles2d")],
      ["2D particle systems", gt("2d/particle_systems_2d")],
    ],
    unity: [
      ["ParticleSystem", us("ParticleSystem")],
      ["Particle effects", um("ParticleSystems")],
    ],
  },
  trail: {
    godot: [["Line2D", gc("line2d")]],
    unity: [
      ["TrailRenderer", us("TrailRenderer")],
      ["Trail Renderer component", um("class-TrailRenderer")],
    ],
  },
  hitbox: {
    godot: [["Area2D", gc("area2d")], AREA2D],
    unity: [["BoxCollider2D", us("BoxCollider2D")], TRIGGER_ENTER],
  },
  hurtbox: {
    godot: [["Area2D", gc("area2d")], AREA2D],
    unity: [["Collider2D.isTrigger", us("Collider2D-isTrigger")], TRIGGER_ENTER],
  },
  aabb: {
    godot: [["Rect2.intersects", gc("rect2", "method-intersects")]],
    unity: [
      ["Rect.Overlaps", us("Rect.Overlaps")],
      ["Bounds.Intersects", us("Bounds.Intersects")],
    ],
  },
  "circle-collider": {
    godot: [["CircleShape2D", gc("circleshape2d")]],
    unity: [
      ["CircleCollider2D", us("CircleCollider2D")],
      ["Physics2D.OverlapCircle", us("Physics2D.OverlapCircle")],
    ],
  },
  raycast: {
    godot: [
      ["RayCast2D", gc("raycast2d")],
      ["Ray-casting", gt("physics/ray-casting")],
    ],
    unity: [["Physics2D.Raycast", us("Physics2D.Raycast")]],
  },
  trigger: {
    godot: [["Area2D", gc("area2d")], AREA2D],
    unity: [["Collider2D.isTrigger", us("Collider2D-isTrigger")], TRIGGER_ENTER],
  },
  dithering: {
    note: "Not an engine feature. It's drawn into the art, or done in a shader that compares each pixel with a small repeating pattern.",
    godot: [CANVAS_SHADERS],
  },
  outline: {
    note: "Usually a small shader that checks whether a neighbouring pixel is solid.",
    godot: [CANVAS_SHADERS],
  },
  "anti-aliasing": {
    godot: [["2D antialiasing", gt("2d/2d_antialiasing")]],
    unity: [["Anti-aliasing (URP)", urp("anti-aliasing")]],
  },
};
