# Expedition art

GPT Image via the built-in generator. Transparent character sheets, opaque textures and additive effects. Fire and burst GIFs are packed left to right into the two rows of fire.webp for deterministic timeline playback.

## combat.webp

Production game sprite atlas, landscape 3:2 transparent PNG. EXACT 3 columns by 2 rows evenly spaced square cells. Six DISTINCT isolated full body original action game sprites. One character per cell centered, each subject entirely contained in its own square cell with 10 percent clear margin on ALL sides. No borders, no labels, no background, no cast shadows. Meticulous 2D hand inked cel shaded videogame illustration, bold black silhouette outlines, crisp angular highlights, dramatic rim light, expressive exaggerated proportions. Side-on view.
TOP LEFT: facing RIGHT crouched outlaw gunslinger in blue duster with red scarf and wide brim dark cowboy hat aiming a large brass pistol straight right at chest height.
TOP MIDDLE: facing LEFT huge burly desert bandit boss, orange trousers, bone white gasmask with cyan eyes, exposed tattooed muscular arms, intimidating raised fists fists, spiky shoulder armor.
TOP RIGHT: facing LEFT a hovering fiery round red horned lava demon, snarling large mouth of teeth, burning yellow eyes, small bat wings.
BOTTOM LEFT: facing RIGHT a heavy blue gunmetal armored futuristic commando braced and aiming a bulky assault rifle straight RIGHT, cyan visor.
BOTTOM MIDDLE: facing LEFT a stocky menacing red and grey robotic infantry mech with glowing red eye holding a cannon aimed left.
BOTTOM RIGHT: facing LEFT same hovering fiery round red horned lava demon as above but mouth wide open roaring and wings raised up.
All feet fully visible. Clean real alpha.

## stone.webp, cliff.webp, turf.webp, meadow.webp

Square 2 by 2 texture atlas for a lavish side scrolling fantasy platform game, four equal square seamless pattern textures touching precisely in middle with absolutely no borders, labels, margins or gutters. Straight front view. Beautiful painterly pixel art with rich depth, bold shapes, crispy highlights, shadows in cracks. All panels fully opaque and filling their quadrant edge-to-edge.
TOP LEFT: seamless texture of dark indigo blue-gray old castle masonry with individual chunky rectangular carved stone blocks about four rows, thin moss in cracks, cool purple shadows.
TOP RIGHT: seamless texture natural fractured alpine cliff of angular stratified warm ochre rocks, sunlit top edges, deep blue-violet shaded cracks, sparse little tufts grass, natural stone.
BOTTOM LEFT: side-on thick turf platform top strip texture across full width, top edge is bright lime long grass and small white and yellow wildflowers in sunlight filling the width, middle is lush hanging emerald moss, trailing vines, ferns, bottom half fades into dark indigo castle stone masonry matching top left. No sky.
BOTTOM RIGHT: 2D straight overhead rich meadow ground cover, dense flowing green grass, clusters of clover white daisies, little golden yellow and pink flowers in sun, no sky.

## flame.gif, burst.gif

VFX game texture sheet on pure solid black #000000 for additive blending, wide landscape rectangle ratio 2:1, exact 4 columns by 2 rows of equal square frames. Eight separate centered individual frames, all with at least 12% pitch black margin all sides. Absolutely no text, marks, dividers or objects. Top row: four successive distinct animation frames of one vivid orange gold campfire flame sprite with pale incandescent center and twisting red tips flicking left and right, sparks, no logs no ground. Bottom row: four successive frames of one explosive circular fiery burst from small sharp white flash to orange fireball to exploding orange ring to fading sparks. High contrast, premium stylized 2D hand drawn action game visual effects, beautifully animated expressive sharp shapes. Each effect is entirely contained inside its square with pure black space between frames.

## rest.webp

Transparent PNG sprite sheet. Six poses of the same original petite mountain rescue climber, cherry red puffer jacket with yellow scarf, red knit hat, dark brown ponytail, dark blue pants, chunky dark boots and small yellow backpack. Hand-inked richly colored cel shaded game sprites, bold clean silhouette and dark contour lines. Exactly 3 columns by 2 rows of equal cells. Landscape 3:2 sheet. Every pose same scale centered fully within own square with padding, feet near bottom, isolated clean alpha. Pure side view always facing RIGHT. Top row three poses: relaxed standing, running with left foot forward, running with right foot forward. Bottom row three poses: climbing an invisible vertical cliff on right, left arm extended high right knee up; climbing middle arms bent hands at face height knees bent; climbing right arm extended high left knee up. Both hands reaching towards right, side on, no climbing gear or ropes, no walls or scenery, no shadows, absolutely no text or dividing lines.

The standing pose in rest.webp comes from the first cell of the original ascent sheet.

## trail-run.gif

GPT Image via the built-in generator with the original ascent sheet as the reference. The top row of the sheet supplies the four transparent running poses at 135 × 180 pixels each.

The reference shows our original game character. Draw a new transparent animation atlas of her, EXACTLY 4 COLUMNS x 2 ROWS, eight poses in equal cells, LANDSCAPE 3:2 canvas. Each cell portrait aspect. No border no guides no background no floor no wall, no text. Center every figure in its own box with clear margins on all sides. Retain the same red beanie, red puffy jacket, yellow scarf & backpack, black ponytail, navy trousers and hiking boots, crisp inked cel shading and proportions. Every pose in side view facing to the RIGHT. Do not copy the arrangement in the reference.
TOP ROW: four keyframes of a running cycle on level ground. 1. heel strike long stride right leg forward, left arm forward. 2. Passing pose right leg vertical supporting weight, left heel kicks up to bottom, both arms down by side. 3. Long stride left leg forward, RIGHT arm forward. 4. Passing pose left leg supporting, right knee high in front, arms passing each other.
BOTTOM ROW: climbing an invisible vertical wall immediately on the right, dynamic hand-over-hand action. Show four distinct poses. 1. Stretch up tall near arm reaching above head, opposite knee high. 2. Haul up, both elbows bent and both knees bent with boots against cliff. 3. Opposite arm extended overhead, arm closest to viewer pulled down towards waist, closest knee very high, other leg long. 4. Crouch against wall preparing to spring, hands at face level, both boots braced. Both hands always toward the right. Every figure full body, isolated transparent background.

## summit.gif

The native GPT Image GIF contains eight 440 × 440 frames at 150 ms each. The lesson uses the silhouette for each frame in summit-mask.svg to separate the climber from the mountain. It applies the same palette to the running, resting and climbing poses. The scenery in alpenglow.svg and basalt.svg scrolls independently.

> Seamless looping animated GIF of an original orange-jacketed adult rock climber ascending a steep slate-blue rock wall in a fluid alternating hand and foot climbing cycle. Side-on game illustration with bold silhouettes and soft painted detail. Keep the whole climber centered while the wall scrolls downward, matching the first pose at the loop boundary. One full scene, no panels, no lettering.

For browsers without GIF decoding support in canvas, rebuild the fallback strips from public/art/expedition.

```sh
for gif in trail-run.gif summit.gif; do
  magick "$gif" -coalesce +append -define webp:lossless=true "${gif%.gif}.webp"
done
```
