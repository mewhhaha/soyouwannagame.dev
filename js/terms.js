// The vocabulary. Each word: a one-line answer, a short explanation, and a live demo.
export const AREAS = [
  { id: 'sprites', name: 'Sprites and images', kw: 'sprite image picture art graphic texture' },
  { id: 'tiles', name: 'Tiles and worlds', kw: 'tile level map world background layer depth' },
  { id: 'shadows', name: 'Shadows', kw: 'shadow shade dark' },
  { id: 'light', name: 'Light and glow', kw: 'light lighting glow lamp bright' },
  { id: 'camera', name: 'Camera', kw: 'camera view screen scroll' },
  { id: 'motion', name: 'Motion and feel', kw: 'motion movement animation feel juice jump physics move' },
  { id: 'collision', name: 'Collision', kw: 'collision collide hit touch overlap physics detect' },
  { id: 'look', name: 'Pixel look', kw: 'pixel art look style edges crisp' },
];

export const ASKS = [
  ['What’s a sprite?', 'sprite'],
  ['What kinds of shadows are there?', 'shadows'],
  ['Why does my pixel art look blurry?', 'blurry pixel art'],
  ['How does the camera follow the player?', 'camera follow'],
  ['What makes a jump feel good?', 'jump feel'],
];

const toggle = (key, label, def = true) => ({ key, label, type: 'toggle', def });
const range = (key, label, min, max, step, def) => ({ key, label, type: 'range', min, max, step, def });

export const TERMS = [
  /* ---------- sprites ---------- */
  { id: 'sprite', name: 'Sprite', area: 'sprites', kids: 'Working with sprites',
    aka: ['2D image', 'billboard'], kw: 'character picture image graphic object draw',
    short: 'A 2D picture the game can move around the screen.',
    body: 'Characters, coins, bullets and buttons are usually sprites: a rectangle of pixels with see-through parts, drawn at a position every frame. Move the position and the picture moves. The magenta box is the sprite’s full rectangle, including the empty corners.',
    hint: 'Move your pointer over the stage to drag the sprite.', related: ['alpha', 'tile', 'hitbox'] },
  { id: 'sprite-sheet', name: 'Sprite sheet', area: 'sprites', parent: 'sprite',
    aka: ['spritesheet', 'sheet', 'strip'], kw: 'frames grid animation file image walk cycle',
    short: 'One image file holding every frame of an animation, laid out in a grid.',
    body: 'Instead of loading a separate file for each pose, the game loads one sheet and shows one cell at a time. Stepping through the cells quickly makes the character move.',
    related: ['animation-frame', 'texture-atlas'] },
  { id: 'animation-frame', name: 'Animation frame', area: 'sprites', parent: 'sprite',
    aka: ['frame', 'cel', 'flipbook'], kw: 'fps frame rate animation speed pose timing',
    short: 'One still picture in an animation. Show them in order and you get movement.',
    body: 'Frame-by-frame animation is a flipbook. How many frames you show per second sets the feel: 4 looks chunky and retro, 12 looks smooth. This is separate from the game’s own frame rate.',
    controls: [range('fps', 'Frames per second', 1, 12, 1, 4)], related: ['sprite-sheet', 'delta-time', 'tween'] },
  { id: 'texture-atlas', name: 'Texture atlas', area: 'sprites',
    aka: ['atlas', 'packed texture', 'sprite atlas'], kw: 'pack packing batch draw call performance memory',
    short: 'Many different images packed tightly into one big image.',
    body: 'A sprite sheet is a tidy grid for one character; an atlas packs anything that fits, at any size. The game remembers the rectangle for each piece. Drawing from one image is much faster for the graphics card than switching between hundreds.',
    related: ['sprite-sheet', 'tileset'] },
  { id: 'pivot', name: 'Pivot', area: 'sprites', parent: 'sprite',
    aka: ['origin', 'anchor', 'anchor point', 'registration point'], kw: 'rotate rotation scale centre center position point',
    short: 'The point on a sprite that its position, rotation and scale are measured from.',
    body: 'Put the pivot at the feet and the character stands on the ground however you scale or tilt it. Put it in the centre and it spins like a coin. Turn the toggle off to see the feet swing through the floor.',
    controls: [toggle('feet', 'Pivot at the feet')], related: ['sprite', 'squash-and-stretch'] },
  { id: 'nine-slice', name: 'Nine-slice', area: 'sprites',
    aka: ['9-slice', '9-patch', 'nine patch', 'slice scaling'], kw: 'ui panel button window box border stretch resize corners',
    short: 'A way to stretch a panel to any size without smearing its corners.',
    body: 'The image is cut into a 3 × 3 grid. Corners never scale, edges stretch in one direction, and the middle fills the rest. One small image can then make every dialog box and button in the game.',
    controls: [toggle('on', 'Nine-slice')], related: ['sprite'] },
  { id: 'alpha', name: 'Alpha', area: 'sprites',
    aka: ['transparency', 'opacity', 'alpha channel'], kw: 'transparent see through fade ghost translucent rgba',
    short: 'How see-through a pixel is, from fully solid to invisible.',
    body: 'Every pixel stores red, green, blue and a fourth number, alpha. At full alpha the pixel covers what’s behind it; at zero it’s invisible; in between, the two colours mix. It’s how sprites get non-rectangular shapes, and how things fade.',
    controls: [range('alpha', 'Opacity', 0, 1, .05, .5)], related: ['sprite', 'additive-blending', 'draw-order'] },
  { id: 'palette-swap', name: 'Palette swap', area: 'sprites', parent: 'sprite',
    aka: ['recolor', 'recolour', 'color swap', 'palette'], kw: 'colour color variation enemy skin team tint',
    short: 'Reusing one sprite with a different set of colours.',
    body: 'The drawing stays the same; only the colour table changes. It’s how old games made a red enemy tougher than the blue one without drawing anything new, and it’s still the cheapest way to make variants and team colours.',
    related: ['sprite', 'dithering'] },
  { id: 'texture-filtering', name: 'Texture filtering', area: 'look',
    aka: ['nearest neighbour', 'nearest neighbor', 'point filtering', 'bilinear', 'linear filtering'], kw: 'blurry blur smooth crisp sharp scale zoom fuzzy soft pixel art upscale',
    short: 'How the game fills in pixels when an image is drawn bigger than it was made.',
    body: 'Nearest-neighbour copies each pixel into a crisp block, which is what pixel art wants. Linear filtering blends neighbouring pixels, which suits photos but turns pixel art to mush. If your pixel art looks blurry, this setting is almost always why.',
    related: ['anti-aliasing', 'sprite'] },

  /* ---------- tiles ---------- */
  { id: 'tile', name: 'Tile', area: 'tiles', kids: 'Built from tiles',
    aka: ['block', 'cell'], kw: 'grid square level block ground',
    short: 'A small square image made to sit in a grid next to others.',
    body: 'Most 2D levels are built like a mosaic: a few dozen small squares repeated thousands of times. Tiles are the same size, so the game can find “what’s at this spot?” with simple arithmetic.',
    hint: 'Point at the level to pick out a single tile.', related: ['sprite', 'isometric'] },
  { id: 'tileset', name: 'Tileset', area: 'tiles', parent: 'tile',
    aka: ['tile sheet', 'tile palette'], kw: 'grass dirt stone set collection level art',
    short: 'The collection of tiles a level is painted from.',
    body: 'Think of it as a paintbox. The whole level only ever uses the handful of tiles in the set, so memory stays small and the art stays consistent.',
    related: ['tilemap', 'texture-atlas'] },
  { id: 'tilemap', name: 'Tilemap', area: 'tiles', parent: 'tile',
    aka: ['tile map', 'level grid', 'map'], kw: 'level layout grid array editor design',
    short: 'A grid of numbers saying which tile goes in each cell of a level.',
    body: 'The level itself isn’t an image. It’s a table: row 5, column 3 holds “grass”. The game reads the table and stamps the matching tile in each cell, which makes levels tiny to store and easy to edit.',
    related: ['tileset', 'autotile', 'culling'] },
  { id: 'autotile', name: 'Autotile', area: 'tiles', parent: 'tile',
    aka: ['auto-tiling', 'rule tile', 'terrain brush', 'bitmasking'], kw: 'edges corners neighbours automatic terrain grass top rule',
    short: 'Tiles that pick their own edges by looking at their neighbours.',
    body: 'You paint “ground”; the game works out which cells need a grassy top, a corner, or plain dirt. Without it you’d place every edge piece by hand. Turn it off to see the same terrain with no rules applied.',
    hint: 'Point at the terrain to push it up.', controls: [toggle('on', 'Autotile')], related: ['tilemap', 'tileset'] },
  { id: 'parallax', name: 'Parallax scrolling', area: 'tiles',
    aka: ['parallax', 'parallax background', 'background layers'], kw: 'depth background scroll layers distance mountains far near 3d',
    short: 'Far-away layers scroll slower than near ones, faking depth.',
    body: 'Look out of a train window: fences rush by, hills drift, the moon barely moves. Scroll each background layer at its own speed and a flat scene gains distance. Turn it off and everything slides as one painted board.',
    controls: [toggle('on', 'Parallax')], related: ['camera', 'draw-order'] },
  { id: 'y-sort', name: 'Y-sorting', area: 'tiles',
    aka: ['y sort', 'depth sorting', 'sort by y'], kw: 'top-down behind in front order overlap tree depth rpg',
    short: 'Drawing things lower on the screen later, so they appear in front.',
    body: 'In a top-down game, something further down the screen is closer to you. Sort everything by the y of its feet and the character walks behind the tree, then in front of it, with no extra work. Turn it off and the character is always on top.',
    hint: 'Move your pointer to walk around the tree.', controls: [toggle('on', 'Y-sorting')], related: ['draw-order', 'pivot'] },
  { id: 'draw-order', name: 'Draw order', area: 'tiles',
    aka: ['z-order', 'z-index', 'layers', 'sorting layer', 'render order', 'painter’s algorithm'], kw: 'in front behind overlap layer stack depth on top',
    short: 'The order things are painted in. Whatever is drawn last ends up on top.',
    body: 'A 2D game paints like a person with opaque paint: back to front. Layers and z-values are just ways of deciding that order. The pips count the order each card was painted in.',
    related: ['y-sort', 'alpha', 'parallax'] },
  { id: 'isometric', name: 'Isometric', area: 'tiles',
    aka: ['iso', '2.5D', 'dimetric', 'three-quarter view'], kw: 'diamond angle perspective view tiles strategy city',
    short: 'A tilted view where square tiles are drawn as diamonds.',
    body: 'The world is still a plain grid; it’s only drawn at an angle so you see the tops and two sides of things. The maths converts between grid cells and diamond positions on screen.',
    hint: 'Point at a tile to stand on it.', related: ['tile', 'y-sort'] },

  /* ---------- shadows ---------- */
  { id: 'shadow', name: 'Shadow', area: 'shadows', kids: 'Kinds of shadow',
    aka: ['shadows', 'shading'], kw: 'dark ground grounded height depth floating',
    short: 'A dark shape that tells you where something is in space.',
    body: 'In 2D a shadow isn’t decoration, it’s information. Both critters here are hopping exactly the same way, but only the left one looks like it leaves the ground. Without a shadow the eye can’t tell height from position.',
    related: ['point-light', 'ambient-light'] },
  { id: 'blob-shadow', name: 'Blob shadow', area: 'shadows', parent: 'shadow',
    aka: ['fake shadow', 'circle shadow', 'contact shadow'], kw: 'ellipse oval simple cheap jump height under feet',
    short: 'A plain dark oval under a character. The cheapest shadow, and often enough.',
    body: 'No light is calculated at all. The oval stays on the ground while the character jumps, and shrinks and fades with height, so you can always see where they’ll land.',
    hint: 'Move your pointer up and down to lift the critter.', related: ['cast-shadow', 'squash-and-stretch'] },
  { id: 'drop-shadow', name: 'Drop shadow', area: 'shadows', parent: 'shadow',
    aka: ['offset shadow'], kw: 'ui text panel button copy silhouette float lifted',
    short: 'A dark copy of a shape, nudged sideways and drawn behind it.',
    body: 'It makes things look like they float just above the surface. Common on text, interface panels and top-down sprites. The further the offset, the higher the thing appears to hover.',
    hint: 'Move your pointer to change the offset.', related: ['blob-shadow', 'outline'] },
  { id: 'cast-shadow', name: 'Cast shadow', area: 'shadows', parent: 'shadow',
    aka: ['projected shadow', 'skewed shadow', 'sprite shadow'], kw: 'sun direction long stretch silhouette slant time of day',
    short: 'The sprite’s own silhouette, flattened and slanted away from the light.',
    body: 'Take the sprite, paint it black, squash it and lean it over. A low light gives a long shadow, a high one a short shadow. It’s still a trick, but it responds to where the light is.',
    hint: 'Move your pointer to move the light.', related: ['blob-shadow', 'shadow-casting'] },
  { id: 'shadow-casting', name: 'Shadow casting', area: 'shadows', parent: 'shadow',
    aka: ['2D shadows', 'occluder', 'light occlusion', 'visibility polygon', 'line of sight'], kw: 'walls block light real dynamic stealth dungeon field of view fov',
    short: 'Walls really block a light, leaving dark wedges behind them.',
    body: 'From the light, the game stretches each wall edge outward and fills the area behind it with darkness. Unlike the shortcuts above, this is worked out from the scene, so it’s used for torches in dungeons and for line of sight in stealth games.',
    hint: 'Move your pointer to carry the light.', related: ['soft-shadow', 'point-light', 'raycast'] },
  { id: 'soft-shadow', name: 'Soft shadow', area: 'shadows', parent: 'shadow',
    aka: ['penumbra', 'hard shadow', 'shadow blur'], kw: 'blurry edge fuzzy sharp gradient size of light',
    short: 'A shadow with a blurred edge, because the light has a size.',
    body: 'A pin-point light gives a knife-edge shadow. A bigger light is partly hidden near the edge, so the shadow fades out gradually; that fading band is the penumbra. Turn it off to compare with a hard shadow.',
    hint: 'Move your pointer to move the light.', controls: [toggle('on', 'Soft shadow')], related: ['shadow-casting'] },

  /* ---------- light ---------- */
  { id: 'point-light', name: 'Point light', area: 'light',
    aka: ['2D light', 'light source', 'torch', 'radial light'], kw: 'lamp glow dark radius falloff lantern cave night lighting',
    short: 'A light that shines in all directions from one spot and fades with distance.',
    body: 'The scene is drawn normally, then covered in darkness with a soft hole cut out around the light. How quickly the light fades toward its edge is called falloff.',
    hint: 'Move your pointer to carry the light.', related: ['ambient-light', 'shadow-casting', 'normal-map'] },
  { id: 'ambient-light', name: 'Ambient light', area: 'light',
    aka: ['global light', 'base light', 'darkness level'], kw: 'night day brightness overall mood dark time of day',
    short: 'The base brightness everything gets, even where no light reaches.',
    body: 'It sets the mood before any lamps are placed. High ambient is a sunny day; low ambient is a cave where only the torch matters. Drag the slider from midnight to noon.',
    controls: [range('ambient', 'Ambient light', 0, 1, .05, .3)], related: ['point-light'] },
  { id: 'normal-map', name: 'Normal map', area: 'light',
    aka: ['normals', 'bump map', '2D normal map'], kw: 'surface direction bumpy depth lighting texture relief 3d shading',
    short: 'A second image telling the game which way each pixel’s surface faces.',
    body: 'With that information, a flat sprite can be lit as if it had bumps and grooves: pixels facing the light get brighter, pixels facing away get darker. Turn it off to see the same wall lit as a flat sheet.',
    hint: 'Move your pointer to move the light.', controls: [toggle('on', 'Normal map')], related: ['point-light'] },
  { id: 'additive-blending', name: 'Additive blending', area: 'light',
    aka: ['additive', 'add blend', 'blend mode', 'blending'], kw: 'glow fire laser magic bright overlap colours mix spark',
    short: 'Adding colours together instead of covering them, so overlaps get brighter.',
    body: 'Normal drawing replaces what’s underneath. Additive drawing adds light to it, the way two torch beams make a brighter spot where they cross. It’s what makes fire, lasers and magic look like they glow.',
    controls: [toggle('on', 'Additive')], related: ['bloom', 'particles', 'alpha'] },
  { id: 'bloom', name: 'Bloom', area: 'light',
    aka: ['glow', 'light bleed'], kw: 'bright halo blur neon post-processing effect shine',
    short: 'Bright areas bleed a soft glow into their surroundings.',
    body: 'The game copies only the brightest parts of the picture, blurs the copy, and adds it back on top. It imitates how a camera lens or your eye smears very bright light.',
    controls: [toggle('on', 'Bloom')], related: ['additive-blending', 'point-light'] },

  /* ---------- camera ---------- */
  { id: 'camera', name: 'Camera', area: 'camera', kids: 'Camera techniques',
    aka: ['viewport', 'view', 'scrolling'], kw: 'screen window world scroll visible see',
    short: 'The window onto the world. It decides which part you see.',
    body: 'The level is far bigger than the screen. The camera is a rectangle that slides over it; whatever is inside the rectangle gets drawn. Top: the whole world. Bottom: what the camera shows.',
    related: ['parallax', 'culling'] },
  { id: 'camera-follow', name: 'Camera follow', area: 'camera', parent: 'camera',
    aka: ['smooth follow', 'camera smoothing', 'camera lerp', 'damping', 'lag'], kw: 'player track chase smooth lag catch up',
    short: 'The camera chases the player, usually with a little lag so it glides.',
    body: 'Locking the camera rigidly to the player feels stiff and makes every twitch shake the whole screen. Instead the camera closes a fraction of the gap each frame, so it eases in behind them. The dashed line is the centre of the screen.',
    controls: [toggle('smooth', 'Smoothing')], related: ['dead-zone', 'lerp'] },
  { id: 'dead-zone', name: 'Dead zone', area: 'camera', parent: 'camera',
    aka: ['camera window', 'deadzone'], kw: 'box free move margin push platformer',
    short: 'A box in the middle of the screen where the player can move without moving the camera.',
    body: 'Small movements stay inside the box and the view holds still. Only when the player pushes against an edge does the camera scroll. It keeps the picture calm in games with lots of quick back-and-forth.',
    related: ['camera-follow'] },
  { id: 'screen-shake', name: 'Screen shake', area: 'camera', parent: 'camera',
    aka: ['camera shake', 'shake', 'trauma'], kw: 'impact explosion juice hit punch rumble feel',
    short: 'Jolting the camera for a moment to sell an impact.',
    body: 'The camera is nudged by a small random offset that quickly dies away. A little goes a long way: too much is tiring, and good games let players turn it down.',
    controls: [range('strength', 'Strength', 0, 8, 1, 4)], related: ['hit-stop', 'squash-and-stretch'] },
  { id: 'culling', name: 'Culling', area: 'camera', parent: 'camera',
    aka: ['frustum culling', 'off-screen culling', 'view culling'], kw: 'performance skip off screen invisible optimise fast draw',
    short: 'Not drawing what the camera can’t see.',
    body: 'A level may hold thousands of objects, but only a few dozen are on screen. The game checks each one against the camera rectangle and skips the rest. The squares count which trees are being drawn.',
    hint: 'Move your pointer to slide the camera.', related: ['camera', 'aabb', 'tilemap'] },

  /* ---------- motion ---------- */
  { id: 'delta-time', name: 'Delta time', area: 'motion',
    aka: ['dt', 'frame time', 'frame rate independence', 'time step'], kw: 'fps frame rate speed lag slow fast computer consistent seconds',
    short: 'The time since the last frame. Multiply movement by it and speed stays the same on any computer.',
    body: 'The bar shows the frame rate dropping from 60 to 12. The top critter moves a fixed step each frame, so it slows to a crawl. The bottom one moves by speed × delta time: choppier, but it covers the same ground.',
    related: ['animation-frame', 'gravity'] },
  { id: 'lerp', name: 'Lerp', area: 'motion',
    aka: ['linear interpolation', 'interpolation', 'mix', 'blend'], kw: 'between two values percent fraction smooth move from a to b',
    short: 'Finding the value part-way between two others.',
    body: 'Lerp takes a start, an end and a fraction t. At t = 0 you get the start, at 1 the end, at 0.5 the midpoint. It works on anything made of numbers: positions, colours, volume, zoom.',
    hint: 'Move your pointer left and right to set t.', related: ['easing', 'tween', 'camera-follow'] },
  { id: 'easing', name: 'Easing', area: 'motion',
    aka: ['ease in', 'ease out', 'easing curve', 'easing function'], kw: 'smooth accelerate slow down curve natural bounce overshoot',
    short: 'Changing speed along the way, so motion starts and stops naturally.',
    body: 'All three balls leave and arrive at the same moment. The top one moves at constant speed and feels robotic. The middle eases in and out. The bottom overshoots and settles. The small graphs are the curves.',
    related: ['tween', 'lerp'] },
  { id: 'tween', name: 'Tween', area: 'motion',
    aka: ['tweening', 'in-betweening', 'keyframe'], kw: 'animate property over time start end ui transition move scale rotate',
    short: 'Animating a value from a start to an end over a set time.',
    body: 'You give the two ends and a duration; the game fills in everything in between. Here one tween drives position, size, rotation and colour at once. It’s how menus slide and pickups pop without anyone drawing frames.',
    related: ['easing', 'lerp', 'animation-frame'] },
  { id: 'squash-and-stretch', name: 'Squash and stretch', area: 'motion',
    aka: ['squash', 'stretch'], kw: 'bounce juice cartoon elastic jump land impact feel weight',
    short: 'Stretching a sprite when it moves fast and squashing it on impact.',
    body: 'An animation principle borrowed from cartoons. The sprite gets taller in the air and flattens when it lands, keeping roughly the same area. Turn it off and the same bounce looks like a rigid cut-out.',
    controls: [toggle('on', 'Squash and stretch')], related: ['pivot', 'screen-shake', 'easing'] },
  { id: 'gravity', name: 'Gravity', area: 'motion',
    aka: ['velocity', 'acceleration', 'jump arc'], kw: 'jump fall physics speed arc floaty heavy feel platformer',
    short: 'A constant downward pull added to speed every frame, which bends a jump into an arc.',
    body: 'Position changes by velocity; velocity changes by gravity. Weak gravity gives a long, floaty jump; strong gravity gives a short, snappy one. The magenta arrow is the critter’s velocity.',
    controls: [range('g', 'Gravity', 250, 1200, 50, 600)], related: ['coyote-time', 'delta-time'] },
  { id: 'coyote-time', name: 'Coyote time', area: 'motion',
    aka: ['ledge forgiveness', 'grace period', 'jump forgiveness', 'jump buffer'], kw: 'jump feel good platformer edge ledge late forgiving responsive fair',
    short: 'A split second after running off a ledge when you can still jump.',
    body: 'Players press jump a few frames late more often than they realise. Honouring that press makes the game feel fair instead of fussy. The square lights when jump is pressed, just past the edge. Turn the grace period off to see that press ignored.',
    controls: [toggle('on', 'Coyote time')], related: ['gravity', 'hit-stop'] },
  { id: 'hit-stop', name: 'Hit stop', area: 'motion',
    aka: ['hit pause', 'freeze frame', 'hitlag', 'hit freeze'], kw: 'impact punch weight feel juice combat attack pause',
    short: 'Freezing the action for a few frames at the moment of impact.',
    body: 'A pause of a tenth of a second gives the eye time to register the hit, which makes it feel heavier. Fighting and action games lean on it heavily. Turn it off and the same hit passes almost unnoticed.',
    controls: [toggle('on', 'Hit stop')], related: ['screen-shake', 'hitbox'] },
  { id: 'particles', name: 'Particles', area: 'motion',
    aka: ['particle system', 'particle emitter', 'emitter', 'vfx'], kw: 'sparks smoke fire dust explosion rain effects many small',
    short: 'Lots of tiny short-lived sprites that together read as sparks, smoke or dust.',
    body: 'An emitter spits out particles, each with a random direction, speed and lifetime. Each one follows simple rules, here gravity and fading, and then disappears. The effect comes from the crowd, not from any single particle.',
    hint: 'Move your pointer to move the emitter.', related: ['additive-blending', 'trail'] },
  { id: 'trail', name: 'Trail', area: 'motion',
    aka: ['motion trail', 'afterimage', 'ghost trail', 'ribbon'], kw: 'speed dash fast streak follow behind swoosh',
    short: 'Fading copies left behind a moving thing, showing where it has been.',
    body: 'The game remembers the last few positions and draws a fainter mark at each. It makes fast movement readable and gives dashes and projectiles a sense of speed.',
    hint: 'Move your pointer to draw with the trail.', related: ['particles', 'alpha'] },

  /* ---------- collision ---------- */
  { id: 'hitbox', name: 'Hitbox', area: 'collision',
    aka: ['hit box', 'attack box', 'collision box', 'collider'], kw: 'attack damage sword combat hit rectangle invisible shape',
    short: 'An invisible shape that deals a hit when it touches something.',
    body: 'Games don’t check the artwork pixel by pixel. They check simple invisible boxes. The red box appears only while the attack is active; when it overlaps the other critter’s green box, the hit lands.',
    related: ['hurtbox', 'aabb', 'hit-stop'] },
  { id: 'hurtbox', name: 'Hurtbox', area: 'collision', demo: 'hitbox',
    aka: ['hurt box', 'damage box', 'body box'], kw: 'take damage vulnerable body receive hit',
    short: 'The invisible shape on a character that can be hit.',
    body: 'The green boxes are hurtboxes. They’re often a little smaller than the sprite so near-misses go the player’s way. A hit happens when someone’s hitbox overlaps someone else’s hurtbox.',
    related: ['hitbox', 'aabb'] },
  { id: 'aabb', name: 'AABB', area: 'collision',
    aka: ['axis-aligned bounding box', 'bounding box', 'box collider', 'rectangle collision', 'overlap test'], kw: 'rectangle overlap check touch detect simple fast box',
    short: 'A rectangle that never rotates. The simplest and fastest collision shape.',
    body: 'Two such boxes overlap only if their shadows overlap on both the horizontal and the vertical axis. The bars along the edges show each test; the boxes collide when both pairs turn magenta.',
    hint: 'Move your pointer to move the yellow box.', related: ['circle-collider', 'hitbox', 'culling'] },
  { id: 'circle-collider', name: 'Circle collider', area: 'collision',
    aka: ['circle collision', 'radius check', 'distance check'], kw: 'round ball distance radius overlap touch bullet',
    short: 'A round collision shape, tested by comparing distance with radius.',
    body: 'Two circles touch when the distance between their centres is less than their radii added together. It’s one line of maths, and it’s the natural fit for balls, bullets and explosions.',
    hint: 'Move your pointer to move the yellow circle.', related: ['aabb', 'trigger'] },
  { id: 'raycast', name: 'Raycast', area: 'collision',
    aka: ['ray', 'line cast', 'line of sight', 'hitscan'], kw: 'laser aim shoot see wall first hit line bullet ground check',
    short: 'Shooting an invisible line and asking what it hits first.',
    body: 'Used for instant bullets, for checking whether an enemy can see you, and for finding the ground under a character’s feet. The solid line stops at the first wall; the dotted line is where it would have gone.',
    hint: 'Move your pointer to aim the ray.', related: ['shadow-casting', 'aabb'] },
  { id: 'trigger', name: 'Trigger', area: 'collision',
    aka: ['trigger zone', 'trigger volume', 'sensor', 'area'], kw: 'zone enter detect door checkpoint pickup event overlap pass through',
    short: 'A zone you can walk through that notices when you do.',
    body: 'Unlike a wall, a trigger doesn’t block anything. It only reports that something entered or left. Doors that open, checkpoints, pickups and cutscene starts are all triggers.',
    hint: 'Move your pointer to walk the critter in and out.', related: ['hitbox', 'circle-collider'] },

  /* ---------- look ---------- */
  { id: 'dithering', name: 'Dithering', area: 'look',
    aka: ['dither', 'ordered dither', 'bayer'], kw: 'gradient shading pattern checker few colours retro banding',
    short: 'Mixing two colours in a pattern to fake the shades in between.',
    body: 'Both halves use exactly two colours. The top switches from one to the other in a single hard step. The bottom scatters them in a regular pattern, and your eye blends the dots into a smooth fade.',
    related: ['palette-swap', 'anti-aliasing'] },
  { id: 'outline', name: 'Outline', area: 'look',
    aka: ['stroke', 'sprite outline', 'selection outline'], kw: 'border edge readable stand out highlight select contrast',
    short: 'A solid line around a sprite so it stands out from the background.',
    body: 'A green critter on green grass disappears. Draw its silhouette in a contrasting colour, shifted one pixel in each direction, and it pops out again. Also used to show which thing is selected.',
    hint: 'Move your pointer to move the critter.', controls: [toggle('on', 'Outline')], related: ['drop-shadow', 'sprite'] },
  { id: 'anti-aliasing', name: 'Anti-aliasing', area: 'look',
    aka: ['AA', 'jaggies', 'aliasing', 'smoothing'], kw: 'jagged stairs edge smooth pixels curve blurry soft',
    short: 'Softening jagged edges with in-between shades.',
    body: 'A pixel grid can’t draw a true curve, so edges come out as staircases. Anti-aliasing shades each edge pixel by how much of it the shape covers. Left: every pixel is on or off. Right: partial pixels are partly filled.',
    related: ['texture-filtering', 'dithering'] },
];

export const byId = Object.fromEntries(TERMS.map(t => [t.id, t]));
export const areaById = Object.fromEntries(AREAS.map(a => [a.id, a]));
export const kidsOf = id => TERMS.filter(t => t.parent === id);
export const inArea = id => TERMS.filter(t => t.area === id);

/* ---------- search ---------- */
const STOP = new Set('a an the is are was be there what whats which who how do does did i my me you your it its of in on to for and or with can about why when where make made mean means kind kinds type types sort sorts different game games 2d thing things get got like so some any'.split(' '));
const stem = w => (w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? w.slice(0, -1) : w);
export const words = str => str.toLowerCase().normalize('NFKD').replace(/[’']/g, '').split(/[^a-z0-9.]+/).filter(Boolean).map(stem);

const INDEX = TERMS.map(t => ({
  t,
  fields: [
    [words(t.name), 10],
    [(t.aka || []).flatMap(words), 8],
    [words(t.kw || ''), 5],
    [words(areaById[t.area].name + ' ' + areaById[t.area].kw), 2],
    [words(t.short), 1.5],
  ],
  names: [t.name, ...(t.aka || [])].map(n => words(n).join(' ')),
}));

export function search(query) {
  const all = words(query);
  const q = all.filter(w => !STOP.has(w));
  const tokens = q.length ? q : all;
  if (!tokens.length) return [];
  const phrase = tokens.join(' ');
  const out = [];
  for (const { t, fields, names } of INDEX) {
    let score = 0, matched = 0;
    for (const tok of tokens) {
      let best = 0;
      for (const [ws, weight] of fields) for (const w of ws) {
        if (w === tok) best = Math.max(best, weight);
        else if (tok.length >= 2 && w.startsWith(tok)) best = Math.max(best, weight * .6);
        else if (tok.length >= 4 && tok.startsWith(w) && w.length >= 4) best = Math.max(best, weight * .4);
      }
      if (best) matched++;
      score += best;
    }
    if (!matched) continue;
    score *= matched / tokens.length;
    if (names[0] === phrase) score += 30; else if (names.includes(phrase)) score += 20;
    else if (names.some(n => n.startsWith(phrase))) score += 6;
    if (t.kids) score += .5; // prefer the head word of a family on ties
    out.push({ t, score });
  }
  return out.sort((a, b) => b.score - a.score).map(r => r.t);
}
