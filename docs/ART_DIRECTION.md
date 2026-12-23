# Realmbreakers — Art Direction and Style Guide

| Field | Value |
| --- | --- |
| Document version | 0.4 (Rusk and Mission 1 environment sets, Phase 6) |
| Date | 2026-12-22 |
| Status | Binding art direction for every phase. No production game art has been approved yet. |
| References | 1. Approved "Class Selection" concept image (attached to the project brief).<br>2. Approved Hero and Bandit line-up reference (attached 2026-12-21): heroes on the left, bandits and their leader on the right, at a forest palisade gate.<br>3. Character and environment descriptions in the [Narrative Bible](NARRATIVE_BIBLE.md). |
| Related documents | [Narrative Bible](NARRATIVE_BIBLE.md), [Game Design Document](GAME_DESIGN.md), [Technical Architecture](TECHNICAL_ARCHITECTURE.md), [Phase 0 Report](PHASE_0_REPORT.md) |

**Approved direction:** modern pixel art inspired by Metal Slug. Detailed pixel-art characters, smooth and expressive animation, rich colour palettes, layered environments, distinctive enemies, large bosses and dynamic combat effects. All gameplay is 2D. Blender may be used for reference or rendering studies only; the shipped game uses 2D pixel-art assets with one consistent pixel density.

---

## 0. Project-Wide Art Rule (Binding)

This rule applies to **every phase**, every asset and every art placement in the project: hero and enemy sprites, animation frames, bosses, civilians, effects, backgrounds, foregrounds, props, UI art, icons and menu scenes.

**We must make and place art only in this approved look:**

- Modern, detailed **2D pixel art** inspired by Metal Slug.
- Detailed pixel-art characters with **smooth, expressive animations** built from multiple frames.
- **Rich colour palettes** with deliberate shading, highlights and selective dark outlines.
- High-quality pixel-art environments with **layered backgrounds and foregrounds**.
- **Distinct enemy designs** with clear faction identity and silhouettes.
- A **large, impressive pixel-art boss** that is clearly bigger than regular enemies.
- **Dynamic combat effects** with readable shapes, colours and impact.
- **Consistent pixel density and body proportions** across every asset in the game.
- **2D gameplay and 2D art only.** No 3D gameplay.

**We must not do any of the following:**

- Mix art styles, rendering styles or levels of finish.
- Change pixel density, character proportions or scale relationships between assets.
- Use 3D models, 3D lighting or 3D gameplay in the shipped game.
- Present blurry scaled art, smoothed pixel art, low-detail shapes or unfinished placeholders as production art.
- Introduce random palette, outline or animation rules that differ from this guide.

**Reference images and numeric specs:** the two attached reference images control look, palette, character identity, faction contrast and overall density. The numeric specifications in this document (640 × 360 grid, cell sizes, pivot points, 64 px hero height, boss scale, tiers and palettes) control production dimensions. A reference image does not override those numbers. Do not crop or paste the reference images directly as game art.

### Drift check before any art work starts

Before starting any art task, compare the planned method and result with this rule and this guide. If any part of the plan would drift from the approved look, **stop and flag it before doing the work**. State the planned drift, why it differs from this guide, its impact on the game and a compliant alternative. Wait for approval before continuing. Do not deliver drifting art first and explain it later.

Examples of drift that must be flagged before work begins:

- vector, flat, painted or 3D-rendered art instead of hand-authored pixel art;
- art that is smaller or simpler than the Metal Slug-level detail target;
- mixed pixel density, mixed body proportions or inconsistent hero/enemy scale;
- a boss that does not read as substantially larger than regular enemies;
- flat single-layer backgrounds or missing foreground layers;
- limited palettes, no shading ramps, weak outlines or unclear silhouettes;
- missing animation frames, stiff sliding poses or animations that do not match the data timing;
- combat effects that do not clearly show impact, direction or danger.

This rule and the drift check are mandatory for all current and future phases.

### Reference details to confirm before hero sprite work

- The two approved references agree on the overall look: detailed modern pixel art, rich warm palettes, strong silhouettes, forest fortress setting, friendly heroes against rough bandits and a much larger bandit leader.
- They differ in some hero costume details. The Class Selection reference shows a hooded green Marksman. The Hero and Bandit line-up reference shows the archer with visible purple hair, a green sleeveless outfit and a long bow. Confirm the canonical Archer look before sprite production. Treat this as a flagged reference ambiguity under the drift rule; do not guess silently.
- **Resolved 2026-12-21 (user decision):** the canonical Archer keeps the **hooded green cloak look** from the Class Selection reference (green hood, cream cloth mantle and wraps, leather browns, brass buckles, long recurve bow, quiver on the back). The purple-haired, sleeveless archer variant is **not** used. The approved Metal Slug-inspired detailed pixel-art style from both references applies to the rendering.
- Class names printed in the reference images are not the game roster. The roster names, roles and abilities in the Game Design Document and `shared/data` control the game.

---

## 1. Visual Pillars

1. **Readable at a glance.** At 640 × 360, the player must identify the hero, the enemy type, the boss, the projectile and the danger zone in a fraction of a second.
2. **Chunky, detailed pixel craft.** Modern pixel art, not low-resolution retro. Sprites have deliberate clusters, selective dark outlines and 3–4 tone shading ramps. No blur, no soft airbrush, no mixed pixel densities.
3. **Metal Slug energy.** Strong silhouettes, exaggerated weapon size, squash-and-stretch on attacks, dust puffs, muzzle flashes, hit flashes, crisp explosions and short hit-stop.
4. **Warm fantasy, cold danger.** Environments use rich, slightly desaturated forest greens, earth browns and stone blues with warm torch/firelight. Danger and enemy faction accents use crimson, amber and hot iron.
5. **Both approved references set the look.** The Class Selection reference is the north star for menus: five tall cards in a torchlit stone hall, warm parchment panels, a glowing gold frame on the selected card, clear names and role/stat lines, and strong bottom buttons. The Hero and Bandit line-up reference is the north star for character and enemy tone, hero-versus-bandit contrast, boss scale, warm forest light and layered foreground/background foliage. Our five heroes use the game roster, adapted to 16:9.

---

## 2. Resolution, Pixel Density and Scaling

| Setting | Value |
| --- | --- |
| Logical game canvas | **640 × 360** pixels, 16:9 |
| Default display | 1280 × 720 (exactly 2× logical pixels) |
| Full-HD display | 1920 × 1080 (exactly 3× logical pixels) |
| Window scaling | `canvas_items`, aspect `keep`, browser canvas fills the window; letterbox with the dark UI background when the window is not 16:9 |
| Texture filtering | Nearest, always. Mipmaps off. |
| Pixel snap | 2D transforms and vertices snapped to the logical pixel grid |
| Art pixel unit | 1 texture pixel = 1 logical pixel. Design sprites at 1×, never at 2× or 4×. |
| Rotation | Avoid arbitrary rotation for sprites. Animate projectile and debris frames. Effects that must rotate are pixel-snapped and checked. |
| Camera | Smooth follow is allowed, but render positions snap to whole logical pixels. No sub-pixel shimmer. |

Rules:

- Do not upscale individual assets by 1.5× or mix 16 px and 32 px detail in one sprite.
- UI text uses integer font sizes: 8, 16, 24 and 32 px with the approved pixel font. The Phase 0 proof uses Silkscreen (SIL OFL 1.1) at 8/16/24 px and is the baseline for UI tone.
- Large portrait art in menus, if added later, must still follow the 640 × 360 pixel grid. Do not paste high-resolution painted art over pixel UI.
- Browser zoom and non-integer windows may make physical pixels uneven. The game never compensates by blurring. Prefer exact 2× or 3× windows in screenshots and QA.

---

## 3. Sprite Specifications

All heights are visible character heights in logical pixels. Sprite cells include room for weapons, cloaks, jump squash and attack anticipation. Collision bodies are independent and come from gameplay data, not from the art cell.

| Entity | Frame cell | Visible height | Collision body (from data) | Pivot / anchor |
| --- | --- | ---: | --- | --- |
| Heroes (all five) | 96 × 96 px | 64 px | Per hero, set in `client` data at Phase 1/3 | Feet centre, 8 px above cell bottom: `(48, 88)` |
| Bandit Swordsman | 96 × 96 px | 64 px | 28 × 52 px | `(48, 88)` |
| Bandit Archer | 96 × 96 px | 64 px | 26 × 52 px | `(48, 88)` |
| Bandit Brute | 128 × 112 px | 84 px | 50 × 70 px | `(64, 104)` |
| Bandit Commander | 96 × 96 px | 72 px | 34 × 56 px | `(48, 88)` |
| **Rusk, the Bandit Captain (boss)** | **224 × 192 px** | **128 px** | 92 × 120 px | `(112, 186)` |
| Captured Villager | 96 × 96 px | 58 px | 28 × 50 px, rope hurtbox 30 × 52 px | `(48, 88)` |
| Barrels / crates / chests | 64 × 64 px | 32–40 px | From `loot.json` | Bottom centre |
| Projectiles | 16 × 16 or 24 × 24 px | 5–14 px hit visual | From ability data | Centre |

Boss scale: Rusk is **2×** the height of a regular 64 px bandit or hero. He has much greater width and weapon mass. He must dominate the fortress hall and be visibly taller than the 84 px Brute. Drakmor and Nharos, designed in later phases, are larger still.

Hero silhouette and colour identity:

| Hero | Silhouette cue | Accent colour | Material notes |
| --- | --- | --- | --- |
| Archer | Hooded cloak, long bow, quiver on back | `#6fae4b` forest green | Leather browns, cream wraps, brass buckles, green hood |
| Templar | Broad pauldrons, tower shield, straight sword | `#d7b56d` antique gold over steel | Cool steel plate, crimson tabard, gold trim, cream cloth |
| Berserker | Wide bare arms, twin axes, fur/hide wraps | `#e2663a` hot orange | Dark leather, iron grey, war-paint red-orange, bronze bracers |
| Healer | Tall staff, open hood/halo motif, flowing robe | `#7fe0c4` mint-teal | Ivory and pale teal cloth, gold trim, warm skin tones |
| Mage | Pointed hat, long robe, floating flame and tome | `#6c8ef5` arcane blue | Royal blue and violet cloth, gold stars, cyan crystal, warm fire accent |

The five cards must remain distinguishable in the character-select lineup even at thumbnail size. Vary pose, hat/helmet shape, weapon silhouette and dominant colour, not only costume details.

Bandit design language:

- **Regular bandits:** ragged leather, rusted iron, ochre wraps, deep red sashes, visible faces or simple hoods. No heavy plate.
- **Brute:** larger belly and shoulders, iron-bound club or maul, broken shield plate, dark leather harness.
- **Commander:** crimson officer coat or cape, plumed hat or crested helm, twin knives, brass gorget; visually louder than regular bandits but far smaller than Rusk.
- **Rusk, the Bandit Captain:** a massive frame, scarred face, thick beard, battered metal shoulder armour, a fur-lined cloak, an enormous two-handed cleaver, a gold-buckled belt and heavy boots. He is about twice the height of a regular bandit. He is a unique design, not a scaled-up Swordsman. The fur cloak widens his upper silhouette and moves as secondary animation.
- **Civilians:** earthy village clothes with no weapons, light rope bindings in warm hemp, distinct silhouettes per role in Mission 1 (Woodcutter, Cook, Scout, Merchant).

---

## 4. Palette

The palette uses rich ramps with warm highlights and cool, hue-shifted shadows. Use these as anchors; every material still needs a small ramp designed for it. Do not add pure black or pure white in large areas.

### 4.1 Core environment and UI swatches

| Role | Swatch | Notes |
| --- | --- | --- |
| Night/UI background deep | `#070d18` | Phase 0 proof background; safe letterbox colour |
| Top bar / deep panel | `#0e1a2e` | Header strip, deep recesses |
| Panel fill | `#0c1627` | UI panel body |
| Panel border | `#2b4264` | 1 px UI border |
| Panel highlight | `#42608f` | Top inner line, corner pins |
| Parchment / primary UI text | `#f4e8cf` | Warm cream, high contrast on navy |
| Secondary UI text | `#cfd9e8` | Cool light grey-blue |
| Muted UI text | `#7f94b2` | Labels, hints |
| Antique gold | `#e2b85b` | Selected card frame, headings, important accents |
| Success / healed | `#7de08f` | Positive status, heal numbers |
| Arcane cyan | `#7ad9e6` | Shields, ice, magic highlights |
| Warning amber | `#f0c05a` | Telegraphs, pending states |
| Danger red | `#ff7c78` | Failure, boss danger, damage text |
| Arcane blue | `#6c8ef5` | Mage glow, mana |
| Forest deep green | `#16352c` | Shadow foliage, cave moss |
| Forest mid green | `#2f6b44` | Canopy midtone |
| Moss highlight | `#7fae4b` | Lit foliage, hero accent link |
| Earth deep brown | `#3b271d` | Tree trunks, soil shadow |
| Earth mid brown | `#6c4630` | Dirt, timber |
| Sunlit warm timber | `#b9844f` | Bridge planks, lit edges |
| Stone shadow blue | `#33415a` | Castle shadow, cool stone |
| Stone mid grey | `#66758a` | Walls, towers |
| Stone lit edge | `#9aa7b5` | Top-left light plane |
| Torch orange | `#ff9b3d` | Firelight, torch bloom, explosions |
| Fire yellow core | `#ffe07a` | Brightest fire highlight |

### 4.2 Bandit and danger ramp

| Role | Swatch |
| --- | --- |
| Bandit cloth shadow | `#3c1d24` |
| Bandit crimson | `#8f2f3c` |
| Bandit crimson highlight | `#cf4a4a` |
| Bandit leather dark | `#2d2420` |
| Bandit leather mid | `#5e4532` |
| Bandit leather light | `#94704c` |
| Bandit iron dark | `#262b33` |
| Bandit iron mid | `#4c5561` |
| Bandit iron light | `#8893a1` |
| Rusk fur cloak deepest | `#2a1018` |
| Rusk belt and buckle gold | `#d9a441` |
| Rage and danger ember glow | `#ff6a35` |

### 4.3 Magic and VFX semantics

| Effect family | Core colours |
| --- | --- |
| Fire (Fireball, torches, burning settlements) | `#ffe07a` core → `#ff9b3d` → `#e2522e` → `#6e1f24` smoke |
| Ice (Ice Blast, freeze overlay) | `#f4fbff` core → `#a7e4f4` → `#5fa6d8` → `#314f8a` shadow |
| Healing | `#f5ffe3` core → `#a8f0b6` → `#58c99a` sparkles |
| Shield / bubble | `#d9fbff` rim → `#7ad9e6` body → `#3e8fc4` shadow |
| Enrage / danger | `#ffe07a` hot core → `#ff6a35` → `#b3262e` aura |
| Loot / reward | `#fff4c2` glint → `#e2b85b` gold → `#9b6a2e` shade |
| Rope cut / rescue | `#f6dc9a` hemp fibers → `#c58d4f` rope → `#7de08f` friendly pulse |
| Arcane / mana | `#e6f2ff` core → `#7ab8ff` → `#4f6fe0` |
| Poison / future DoT (reserved) | `#d7f26a` → `#7fae3a` → `#3f5c2c` |

### 4.4 Shading and outline rules

- **Outline:** 1 px selective outer outline in a hue-shifted dark colour (deep brown, navy or plum), not pure black. Internal lines use darker shades of the local material. Do not outline every interior shape with the same weight.
- **Ramps:** 3–4 tones per major material, plus one specular highlight on metal/glass only. Light comes from upper-left in neutral scenes; local torches may add a warm rim on the facing side.
- **Clusters:** shape first, then shade in readable pixel clusters. Avoid noisy single-pixel confetti inside large areas.
- **No pillow shading.** Shadow follows form and light source. No blurred drop shadows; use a hard pixel shadow or a small ellipse of dithered dark pixels.
- **Metal vs cloth vs leather:** metal gets sharp, narrow highlights and dark reflected bands; cloth gets broader ramps and folds; leather gets short, warm highlights and dark creases.
- **Dithering:** use sparingly for large gradients, magical energy and distant parallax haze. Do not dither character skin, UI text or readability-critical edges.
- **Faces:** 1–2 px eyes work for regular enemies; heroes get cleaner 2–3 px eye shapes and stronger hair/helm shapes. Rusk has more detailed face shading because of his larger cell and close-up intro.

---

## 5. Animation Conventions

Animation is hand-keyed frame animation at a consistent pixel grid. Timing in gameplay comes from `shared/data`; art must match the designed wind-up, active and recovery beats, not the other way round.

| Motion type | Playback rate | Notes |
| --- | ---: | --- |
| Idle / breathing | 8–10 fps | Subtle 1 px movement; cloaks, hair and idle props move in secondary loops |
| Walk / run | 12–14 fps | Feet plant cleanly; run has forward lean and a clear up/down bounce |
| Jump / fall | 10–12 fps or held frames | Launch squash, airborne loop, fall hold; landing dust VFX covers the transition |
| Primary melee | 14–16 fps | Wind-up, 2–3 frame smear/active pose, recovery; weapon arc is readable |
| Primary ranged | 14–16 fps | Draw/charge pose, release snap, recoil; projectile spawns on the release frame |
| Abilities | 12–16 fps | Distinct anticipation and signature pose; VFX carries the scale |
| Enemy attacks | 10–14 fps | Longer telegraph frames for heavy attacks; clear silhouette change before the hit |
| Boss attacks | 10–14 fps | Heavy holds and 1–2 px screen shake on impact; every dangerous move has a readable pose and ground/flash telegraph |
| Hit reactions | 12–15 fps, 2–4 frames | Short flinch; palette flash adds impact without changing sprite proportions |
| Death / downed | 10–12 fps | Clear collapse pose; downed loop stays readable next to revive progress |
| VFX | 12–18 fps | Fast attack frames, slower dissipate; loop only for auras, bubbles and burning effects |

### 5.1 Frame budget and timing contract

- A primary attack animation is roughly 6–10 frames. It must fit the hero's data interval: Archer 0.38 s, Templar 0.55 s, Berserker 0.42 s, Healer 0.60 s, Mage 0.62 s. Wind-up plus active occurs early; recovery can be cut short by the next action.
- Ability animations are 8–14 frames plus VFX. Cast times are 0.25–0.45 s; the gameplay effect starts when the server reaches the active beat.
- Regular enemy attacks are 5–9 frames with a telegraph of 0.30–0.80 s.
- Boss attacks are 8–14 frames per phase, with heavy enemies holding key poses for readability.
- Every animation uses the same `SpriteFrames` pivot. Weapons may leave the cell only if the animation is authored for the larger cell and does not clip.
- Loops: idle, run, fall, tied idle, freed idle, status auras, active shield, burning/fire loops, boss idle and walk. Everything else is one-shot and returns to idle or the next state.
- Do not fake gameplay hits with animation alone. If an attack misses, it still animates; if it hits, the target reacts and a hit VFX plays at the contact point.

### 5.2 Required animation list

**Heroes (five):**

- `idle` (loop), `run` (loop), `jump` (one-shot rise), `fall` (loop), `land` (optional short transition), `attack_primary`, `ability_1` (the hero's one right-click ability), `hurt`, `downed` (loop), `revive`, `victory` (loop or hold), `showcase` (selection-screen loop).
- `showcase` is a 1.5–2.5 s signature loop: Archer draws and aims, Templar raises shield and sword, Berserker spins an axe and roars, Healer lifts staff with a mint glow, Mage conjures a flame and ice crystal. It must read at card size and loop without a visible cut.
- **Aiming rule (2026-12-21):** from Phase 2 heroes face and attack toward the mouse cursor while moving, crouching or jumping. `attack_primary` needs clear left-facing and right-facing reads, with up and down variants where the hero's attack supports an arc. Facing is not tied to movement direction.

**Regular enemies and commander:**

- `idle`, `walk`, `alert` (short), `attack_*` per attack, `hurt`, `die`, plus `behavior_rally` for the Commander.
- Bandit Archer additionally needs `retreat` or uses `walk` with a distinct pose; the AI state is visible from facing and animation.

**Rusk, the Bandit Captain:**

- `intro_throne` (sits on the throne, stands, laughs and raises his cleaver), `idle`, `walk`, `attack_cleave`, `attack_slam`, `attack_charge_windup`, `attack_charge`, `attack_wall_stun`, `attack_rage`, `attack_summon`, `enrage_transition`, `stagger`, `hurt` (armour flash, no knockback flinch), `die` (falls to his knees, laughs and throws the Ashen Crown insignia).
- The attack animations match the data fields: `attack_cleave`, `attack_slam`, `attack_charge`, `attack_rage`, `attack_summon`. The `intro_throne` animation belongs to the `rusk_intro` boss cinematic. The boss needs more frames and secondary motion (fur cloak, belt, ash/embers) than regular enemies. His animations must never read as a recoloured regular enemy.

**Civilians:**

- `tied_idle` (loop, rope visible), `rope_hit`, `rope_break`, `rescue_stand`, `freed_idle` (loop with a small interaction-ready pose), `thank_you`.

**Environmental / prop animations:** torch flame loops, banner sway loops, moving water/windmill if used, container open/break, barricade break, dust, leaves, rope bridge sway, and fortress hall doors or banners moving in Rusk's intro if used.

### 5.3 Impact and game feel

- **Hit-stop:** 40–80 ms freeze on heavy hits and boss slams, driven by the presentation layer. Never stops the server simulation.
- **Hit flash:** one or two frames of bright warm-white silhouette overlay on damaged enemies. Boss uses a short armour glint instead of full-body flash.
- **Screen shake:** whole logical pixels only, strongest for boss slam/explosion, shortest for basic hits. Settings may add a reduced shake option in Phase 9.
- **Anticipation and follow-through:** every attack gets a wind-up and a recovery pose. Even a 0.32 s telegraph needs an unmistakable silhouette change.
- **Dust and debris:** footstep dust on hard stops, landing puffs, weapon sparks, wood splinters, rope fibers, ice shards and barrel debris. Particles are square/pixel shapes, soft particles are not used.

---

## 6. Environment Design

### 6.1 Construction

- Base tile: **32 × 32 px** for terrain, platforms and walls. Small props use 16 × 16 or 32 × 32; large props use 64 × 64 or larger hand-built sprites.
- Tilesets are modular: ground top, ground fill, inner corners, platform tops, bridge planks, ropes, cliff edges, wall bricks, stairs, ruin fragments and foliage overlays.
- Ground collision aligns to visible walkable surfaces. No invisible ledges that contradict the art.
- Decor is layered in front of and behind collision tiles. Foreground foliage may frame the screen but must never cover the heroes' feet, enemy telegraphs, pickups or interaction prompts for more than a moment.
- Lighting is painted into the pixel ramps. A global additive glow layer is allowed on torches, windows and magic, but it must not blur sprites. No 3D normals or dynamic 3D lights are required.

### 6.2 Mission 1 sections and palette shifts

| Section | Mood and palette | Signature elements |
| --- | --- | --- |
| Royal Castle Throne Room | Warm torchlight on stone, royal crimson and antique gold, deep blue shadows | Throne dais, Eldoria banners, columns, royal guards, long carpet |
| Forest Trail | Morning forest, deep teal shadows, moss greens, warm sun shafts | Giant trunks, root platforms, ferns, fallen logs, abandoned huts, smoking village edge, distant ridge layers |
| First Captive | Small clearing with trampled grass and cold campfire remnants | Rope post, torn banners, hidden path |
| Outer Camp | Smoke, ochre canvas, torch orange, crimson cloth | Tents, cookfire, weapon racks, barricades, watchtower silhouette |
| Broken Bridge | Cool ravine blues and windswept leaves | Plank bridge, snapping ropes, far-bank camp, deep foreground gorge |
| Hidden Cave | Low-key blue-grey stone with warm lantern pools and green glow deep inside | Stalactites, contraband crates, smugglers' cache, hidden exit |
| Fortress Gate | Dusk, hard stone greys, crimson banners, torch fire | Palisade, great gate, wall walk, archer slits |
| Before the Keep | Quieter courtyard edge, cooler light, gold window glow | Stairs, statues, training dummies, view of the fortress gate |
| Rusk's Fortress Hall | Night fortress hall, cold moon rim and warm torch pools, deep brown fur, red-orange embers | Throne of stolen weapons and treasure, braziers, arena walls, timber-and-stone hall, embers, moonlit smoke |

### 6.3 Parallax layers

Use 5–6 layers in scrolling sections. Values are horizontal scroll multipliers relative to the camera, starting points for tuning:

| Layer | Scroll factor | Content |
| --- | ---: | --- |
| Sky / haze | 0.02–0.05 | Gradient, moon/sun, distant weather tint; no detail competing with actors |
| Far mountains / fortress silhouette | 0.12–0.18 | Low-contrast blue-grey shapes, atmospheric haze |
| Far forest / walls | 0.30–0.40 | Canopy masses, distant towers, reduced saturation |
| Midground | 0.60–0.70 | Large trees, ruins, tents, watchtowers behind the playfield |
| Gameplay plane | 1.00 | Tiles, platforms, actors, interactables |
| Foreground | 1.10–1.25 | Dark grass, leaves, beams, ropes; sparse and partly transparent-looking through dark values, never fully opaque over important info |

Parallax layers must tile cleanly or cover the full camera range, loop without a visible seam and repeat only at large intervals. Layer contrast gets lower with distance.

---

## 7. Combat VFX

VFX carries the game's impact and explains danger. Every effect has a clear colour meaning, a short readable lifetime and a defined gameplay meaning.

| VFX | Visual description | Gameplay read |
| --- | --- | --- |
| Arrow shot / enemy arrow | 2–3 frame arrow streak, pale feather fletching; enemy arrows add crimson fletching | Direction and ownership |
| Sword slash / axe slash | 3–5 frame crescent smear in steel/white; Berserker axe trail adds orange; bandit slashes are dull red-grey | Melee reach and active window |
| Weapon clash / block | White-gold star spark and 2–3 metal flecks | Attack blocked or hit metal |
| Fireball | White-yellow core, orange body, ember trail; 36 px splash burst on impact | Mage primary, area damage |
| Ice Blast | Ground ring grows for 0.45 s, crystal shards erupt, then frost mist; frozen targets get a blue overlay and ice-block foot pixels | Freeze area and timing |
| Frozen target | Cyan-white rim, frost pixels on shoulders/feet, frozen pose; no idle motion | Target is immobilised; breaks shatter slightly |
| AOE Heal (Healer) | Mint ring on the ground at the cursor area, rising leaf-shaped sparkles around each healed ally, soft green-white flash | Heal area and who it lands on |
| Shield (Templar) | Transparent cyan-gold sphere with bright rim around the shielded hero (self or ally), 1–2 rotating highlight pixels, crack flashes as it absorbs damage, pop shatter on break/expiry; gold-white pulse on cast | Absorb pool and remaining time; who is shielded |
| Enrage | Orange-red ground embers rising around the Berserker, red rim light on sprite, small heat distortion pixels (no blur) | Damage/attack-speed window active |
| Explosion | 5–7 frames: white core, yellow-orange fireball, dark red smoke, square debris; screen shake | AoE damage; danger has ended after the core fades |
| Rope cut / rescue | Hemp fibers snap outward, gold-green pulse, brief exclamation/indicator over the freed civilian | Rope is broken; civilian can be interacted with |
| Loot pickup | Gold-white glint and small rising squares; buff activation adds the buff colour burst | Reward claimed; buff applied |
| Damage numbers | Pixel font, small white/cream numbers; player damage red, critical hits larger gold-orange, healing green | Exact feedback after server hit |
| Telegraphs | Ground ring/rectangle fill, warning line, weapon glint or directional cone in amber `#f0c05a` → danger red `#ff7c78`; fill grows over the telegraph duration | Where and when damage will land |
| Buff orb (temporary buffs) | Small floating pixel diamond in the buff colour above the buffed character, with a short rise-and-fade on activation and a fade on expiry | A temporary buff is active; colour follows the buff table |

**Placeholder VFX in the Phase 2 arena:** until production sprites exist, `client/src/arena/arena_fx.gd`, `arena_world.gd` and `arena_hud.gd` draw simple procedural stand-ins that follow this table's colours and meanings: reticle and aim/area preview, arrow and fireball streaks, Volley tick columns, Ice Blast area ring and ice block, Heal rising pulse, sword and axe slash arcs, Shield bubble with rim, Enrage and buff orbs, hit flashes, telegraph arc on the sparring dummy, floating damage and heal numbers. They are placeholders, not production VFX.

VFX rules:

- Telegraphs render below actors and never get hidden by foreground foliage or additive explosions.
- Player attacks may be bright and saturated, but must not obscure enemy telegraph rings.
- Particle counts stay modest for browser performance. Use pixel-shaped particles, pooled effects, and fixed lifetime caps.
- An effect's colour must never be the only cue: shape and position combine with colour (for example, a ring for an AOE, a lane for Shoulder Charge).
- White flash overlays are brief and must not wash out UI or telegraphs.

---

## 8. User Interface Style

The Phase 0 proof screen is the first implementation of this UI language: deep navy panels, antique gold accents, 1 px pixel borders, Silkscreen uppercase headings, generous contrast and no rounded glossy buttons.

### 8.1 Type and components

- **Font:** Silkscreen Regular and Bold (SIL Open Font License, already bundled under `client/assets/fonts/silkscreen/`). Sizes at 8 px body/small labels, 16 px headers/buttons, 24 px screen titles, 32 px reserved for hero title/logo. Disable antialiasing and use integer positions.
- **Panels:** navy/ink fill, 1 px blue-grey border, 1 px lighter top inner line, small gold corner pin on primary panels, 2 px hard shadow. Parchment/tan panels are reserved for hero cards and character-select portrait frames, echoing the reference image.
- **Buttons:** rectangular 1 px-bordered pixel buttons, uppercase label, warm gold hover border, no gradients. Primary action uses gold fill or gold border; destructive/exit uses crimson; secondary uses navy.
- **Focus:** bright gold 2 px outline, not a soft glow. Hover and focus must differ from selected state.
- **Icons:** 16 × 16 or 24 × 24 pixel icons for potions, buffs and abilities with a dark outline for legibility on any background.
- **No smooth vector icons, no default rounded Godot controls, no blurry font fallback.** Fallback fonts are allowed only for unsupported glyphs, with the same size constraints.

### 8.2 Main menu

The menu sits in a torchlit stone hall inspired by the reference: back wall with banners, fireplace/candles, a hero line-up or key art in the midground, foreground floor and vignette built from dark pixel tiles. The game logo sits top-centre. Buttons are a vertical stack or bottom-centre row: Play Solo, Multiplayer, Settings, Credits. Play Solo is the primary gold action. The scene must not cover the logo or shrink the buttons below 24 px logical height. A small build/version line sits bottom-left, and the browser audio-unlock prompt is styled as part of the scene.

### 8.3 Character selection (layout target)

Adapt the reference composition to 640 × 360:

- Background: torchlit stone hall with banners, hearth, banner colours and guard silhouettes from the artwork reference; the five hero cards sit in front and are the highest-contrast layer.
- Title top-centre: `CHOOSE YOUR HERO` at 24 px gold, with a small `SOLO` or `LOBBY — PICK YOUR HERO` mode label.
- Five cards across the middle: each about 112 px wide, 230 px tall, 8 px gap, parchment interior with a carved dark-wood frame. The portrait area is about 96 px tall and shows the hero's animated `showcase` loop (plus selection-ready pose).
- Card contents: hero name, short role line, compact HP / DMG / MANA bars or values, and ability names. On hover/focus, the card lifts visually (gold top pin, brighter frame, 1 px upward accent), plays the showcase loop, and the lower detail strip shows the full role, description and ability explanation.
- Selected card: thick gold frame, bright inner glow made of pixel steps, corner pins and a check/selected ribbon. Unavailable hero in multiplayer: desaturated card with a clear `PICKED` label and locked state. Never hide the reason.
- Bottom controls: Back, Start Mission / Ready. Keyboard/gamepad focus uses the same gold outline.
- The screen reads all heroes from `heroes.json`; five cards are a layout for today, not a hardcoded assumption.

### 8.4 Lobby

Four player cards in a row on a torchlit hall backdrop. Each card shows slot number, player name, selected hero portrait, hero name, host crown/tag, ready tick and connection state (connected, reconnecting, disconnected). An empty slot shows `OPEN`. Room code and invite link sit in a top panel with a copy button. Hero picker uses the same card art as selection. The host's Start Mission button is gold when every connected player is ready and otherwise shows the exact blocking reason.

### 8.5 HUD

- Top-left: local hero portrait/name, HP bar (red/green with dark backplate), mana bar (blue), buff icons with duration pips, potion count with three bottle slots.
- Bottom-left or bottom-centre: ability strip with input glyphs, icon art, cooldown radial/bar and `NO MANA` state. Keyboard and controller glyph sets switch with the last input device.
- **Phase 2 arena HUD (placeholder):** the top-left panel shows hero name, HP bar with shield segment and `+N BONUS HP` marker, and mana bar with numbers; a buff list sits under it (coloured diamond, name, seconds); the bottom strip holds the primary and ability slots (per-kind pixel glyph, name, key label, mana cost, cooldown overlay with seconds and recovering bar, ready pip) and the potion slot (flask glyph, key, count). Status flags (FROZEN, STUNNED, SLOWED, BLOCKING) and a controls hint sit at the top centre; toasts sit under the MENU button. Production icon art replaces the glyphs in Phase 8.
- Top-right: compact teammate cards with HP/mana and downed banners. A downed teammate gets a pulsing skull/downed marker and a world-space arrow at the screen edge.
- Boss bar: top-centre, 320 px wide, ornate dark frame with gold end caps, red fill, boss name in cream, phase tick at 50%. Enter with a short wipe-in after the intro.
- Interaction prompts: world-space key/button bubble near civilians, chests and supply boxes; revive ring/progress bar around the downed hero and reviver.
- Mission: chapter/mission name and current objective in a small top strip; boss intro can temporarily hide the regular HUD.

### 8.6 Results

`MISSION SUCCESS` or `MISSION FAILED` in 24–32 px pixel type over a darkened scene. A parchment panel lists mission time, civilians rescued (x/4), kills, potions collected and per-hero summary. Buttons use the standard style: Next Mission / confirming checklist in multiplayer, More Missions Coming Soon when no next mission exists, Replay Mission, Return to Main Menu.

---

## 9. Asset Organisation and Pipeline

### 9.1 Source and export folders

```text
art_src/                                  # outside client/, never packed into the game
alseprite/
  heroes/<hero>/<hero>_<anim>.aseprite
  enemies/<enemy>/<enemy>_<anim>.aseprite
  boss/rusk/...
  civilians/...
  environment/...
  vfx/...
  ui/...
exports/                                  # generated 1x frame strips and preview sheets (review only)

client/assets/sprites/                    # production sprites packed into the PCK
  heroes/archer/archer_<anim>_<right|left>.png + archer_frames.tres + archer_meta.json
  enemies/bandit_swordsman/...
  bosses/rusk/...
  civilians/villager/...
  environment/forest/...
  props/containers/...
  effects/...
  ui/...
```

Aseprite or LibreSprite source files are the editable master. Export frame strips at 1× with fixed frame widths from the cell table. Godot `SpriteFrames` resources store frame order, durations, loop flags and animation names. If a project uses atlas sheets instead of strips, the same naming and pivot rules apply.

### 9.2 Naming conventions

- Files and animation names use lowercase snake_case: `hero_archer_idle.png`, `enemy_bandit_brute_attack_slam.png`, `boss_rusk_attack_cleave.png`.
- Animation resource names match the `animation` fields in data, plus shared states `idle`, `run`, `jump`, `fall`, `showcase`, `tied_idle`, `reward`. Current hero ability animations (after the Phase 2 data update): `attack_primary` (every primary), `ability_volley` (Archer), `ability_shield` (Templar), `ability_enrage` (Berserker), `ability_heal` (Healer), `ability_ice_blast` (Mage); enemy examples `attack_slam`, `attack_charge`. Data and art must agree.
- VFX files use the `vfx` names from data. Current ability VFX names: `arrow_shot`, `sword_slash`, `volley`, `axe_slash`, `enrage_aura`, `radiant_bolt`, `heal_aoe`, `fireball`, `ice_blast`, `shield`; enemy/boss and other planned names: `civilian_reward`, `boss_berserker_rage`, `boss_reinforcements`. Buff VFX names in `buffs.json`: `buff_damage_apply`, `buff_haste_apply`, `buff_wind_apply`, `buff_vigor_apply`, `buff_ironskin_apply`, `buff_mana_apply` and `buff_expire`. Data and art must agree. Shield Block, Shield Bubble and Heal Burst are replaced; `shield_block`, `shield_bubble` and `heal_burst` are no longer used by hero data.
- One-shot animations never loop; loops are declared in `SpriteFrames` and in the animation manifest.
- Do not include spaces, version suffixes such as `_final_v2`, or mixed casing in packed paths.

### 9.2.1 Archer production sprite set (first hero, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the gameplay animation list; the `showcase` selection loop and wiring into the arena / character-select rendering (still procedural `HeroPuppet`) are not done yet.

- **Master source:** `art_src/archer/` (`pixelkit.py` raster toolkit, `archer_draw.py` part rig and pose builder, `archer_anims.py` animation poses, `export.py` exporter, `preview_template.html`). The frames are generated as 1 px pixel art: polygons, capsules and ellipses are supersampled 4×, thresholded onto the 1 px grid, filled with the ramps in Section 4 plus 1 px light/shadow rims, fold strokes and a 1 px hue-shifted outline (`#161826`). No diffusion or upscaled images are used. The generator scripts are the editable master in place of `.aseprite` files; it is a flagged deviation from the `.aseprite` master note in 9.1.
- **Cell / pivot:** 96 × 96 px, hero height 64 px, feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies.
- **Runtime files** (`client/assets/sprites/heroes/archer/`): `archer_<anim>_right.png` and `archer_<anim>_left.png` (horizontal strips, 96 px cells), `archer_frames.tres` (Godot `SpriteFrames`, 52 animations named `<anim>_right` / `<anim>_left`: 17 base + 9 `aim_<base>`), `archer_meta.json` (frame counts, fps, loop flags, `dirs`/`angles` for aim strips). Strips with more than 52 frames are split into `_2`, `_3`, ... chunk textures used by the same animation (each chunk is at most 4992 px wide). Master frames per direction: `art_src/archer/frames/{right,left}/`.
- **Preview:** `art_src/archer/preview/index.html` (static player with filmstrip and gallery); an exported copy is served at `/preview/archer/index.html` of the local server / preview URL. For aim animations the gallery shows `N×13 dirs` and the player adds 13 direction buttons (-90° DOWN .. +90° UP) that pick the cursor angle; `jump` / `fall` in the gallery are the forward-aimed neutral frames.
- **Hero sprite sheet (review):** `docs/art/archer_sprite_sheet.png` — hero name **Archer** (Hero 1, the Hooded Ranger); all 17 base animations, right-facing, 2× nearest, labelled with frame counts, fps and loop flags. Rebuild with `python art_src/archer/make_sheet.py`.
- **Aim sheet (review):** `docs/art/archer_aim_sheet.png` — all 13 right-facing aim directions (-90° straight down to +90° straight up, 15° steps) for 17 pose rows across idle, run, jump, fall, land, block, dash, attack_primary and ability_volley; jump has 3 rows (crouch, launch - air, apex tuck - air) and fall has 3 rows (frames 1-3 - air). Rebuild with `python art_src/archer/make_aim_sheet.py` after `export.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | breathing, cloak and bow-arm drift |
| `run` | 8 | 13 | yes | full stride cycle, forward lean, streaming cloak |
| `jump` | 3 | 12 | no | crouch, launch, apex tuck; bow held and aimed forward (same frames as `aim_jump` dir 6) |
| `fall` | 3 | 10 | yes | airborne loop, cloak lifted; bow held and aimed forward (same frames as `aim_fall` dir 6) |
| `land` | 2 | 14 | no | squash, recover |
| `aim_up` | 4 | 6 | yes | drawn bow tilted ~58° up, arrow nocked |
| `attack_primary` | 6 | 16 | no | draw, release (frame 2, 0.125 s), recoil, lower; fits 0.38 s interval |
| `attack_primary_up` | 6 | 16 | no | upward release, recoil, lower |
| `ability_volley` | 8 | 14 | no | bow raised skyward, two draw/release pulses |
| `hurt` | 3 | 12 | no | backward flinch |
| `knockdown` | 3 | 12 | no | fall onto the back |
| `downed` | 4 | 4 | yes | lying on the floor, breathing loop |
| `revive` | 6 | 10 | no | lying (eyes open) → push up → kneel → crouch → idle |
| `heal` | 6 | 8 | no | takes flask from belt, drinks, lowers |
| `victory` | 4 | 8 | yes | bow raised overhead, small hop |
| `block` | 2 | 4 | yes | guard: braced low, bow held upright in front of the chest, small breathing pulse |
| `dash` | 4 | 20 | no | low leaping lunge toward the cursor, cloak streaming back |

**Archer 360° cursor aim (2026-12-21).** `aimed_pose()` in `art_src/archer/archer_anims.py` re-aims any archer pose along an angle `theta` (right-facing degrees: 0 = forward, +90 = straight up, -90 = straight down): the near arm reaches the grip along the aim line from the shoulder, the far arm holds the string (`draw_hand='string'`), pulls back on release frames (`back`) or rests; the head tilt and a small lean follow the angle. `aim_table()` builds one `aim_<base>` strip per aim-capable animation: 13 right-facing frames from -90° to +90° in 15° steps per loop frame, frame index = `loop_frame * 13 + dir` (dir 0 = -90°, dir 6 = 0°, dir 12 = +90°). The mirrored left strip covers 90°..270°, so the two strips cover all 360° in 24 world directions. The client (`HeroSprite.set_aim`) pauses the strip, picks the frame for the cursor direction and advances the loop frame itself; the sprite's logical `anim` stays the base name, so existing gameplay states and tests do not change. The neutral `jump` and `fall` strips are built from `aim_poses('jump', 0.0)` and `aim_poses('fall', 0.0)`: every jump and air frame holds and aims the bow forward (dir 6), so no jump or air frame is un-aimed in the sheet, the preview or for remote players. Reaction poses (`hurt`, `knockdown`, `downed`, `revive`, `heal`, `victory`) and the legacy `aim_up` / `attack_primary_up` strips keep their own frames.

| Aim animation | Loop frames | Total frames (× 13 dirs) | fps | Loop | Notes |
| --- | ---: | ---: | ---: | --- | --- |
| `aim_idle` | 4 | 52 | 6 | yes | breathing loop, both hands on the bow aimed at the cursor |
| `aim_run` | 8 | 104 | 13 | yes | full stride cycle, bow held aimed |
| `aim_jump` | 3 | 39 | 12 | no | crouch, launch, apex tuck, bow aimed |
| `aim_fall` | 3 | 39 | 10 | yes | airborne loop, bow aimed |
| `aim_land` | 2 | 26 | 14 | no | squash, recover, bow aimed |
| `aim_block` | 2 | 26 | 4 | yes | braced guard, bow aimed at the cursor |
| `aim_dash` | 4 | 52 | 20 | no | leaping lunge, bow aimed |
| `aim_attack_primary` | 6 | 78 | 16 | no | draw, release (frame 2), recoil, lower, arrow along the aim line |
| `aim_ability_volley` | 8 | 104 | 14 | no | two draw/release pulses, each aimed at the cursor |

- **Rebuild:** `python art_src/archer/export.py` (needs Pillow and numpy), run Godot import, then `Godot --headless --path client -s ../art_src/archer/verify_tres.gd` to check all 52 `SpriteFrames` animations (frames, fps, loop, 96 × 96 frames).
- **Known limits:** the downed pose is compact (about 20 px tall) and reads mostly through the hood, face and fur-cuffed boots; no landing-dust, arrow-release smoke or heal glow VFX frames are included here (VFX are separate sets in Section 7).

### 9.2.2 Templar production sprite set (hero 2, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the gameplay animation list; the `showcase` selection loop and wiring into the arena / character-select rendering (still procedural `HeroPuppet`) are not done yet.

- **Look:** keeps the original armoured-knight puppet identity — great helm with gold crest and crimson plume, dark visor slit with a glowing eye, broad layered pauldrons with gold rims, steel cuirass with crimson chest panel and gold cross, crimson tabard with gold hem, fauld plates, steel greaves and sabatons, tower shield (gold rim, crimson field, steel boss, gold cross) on the far arm, straight arming sword in the near arm. Palette: cool steel, antique gold `#d7b56d`, crimson, leather, cream.
- **Master source:** `art_src/templar/` (`templar_draw.py`, `templar_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the Archer (Section 9.2.1): supersampled shapes thresholded to the grid, ramps, 1 px light/shadow rims and a 1 px outline `#151726`. Sword slashes use crescent smear frames drawn as part of the frame.
- **Cell / pivot:** 96 × 96 px, hero height 64 px, feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies.
- **Runtime files** (`client/assets/sprites/heroes/templar/`): `templar_<anim>_right.png` / `templar_<anim>_left.png` strips, `templar_frames.tres` (34 animations, `<anim>_right` / `<anim>_left`), `templar_meta.json`. Master frames: `art_src/templar/frames/{right,left}/`.
- **Preview:** `art_src/templar/preview/index.html`; exported copy served at `/preview/templar/index.html`.
- **Hero sprite sheet (review):** `docs/art/templar_sprite_sheet.png` — hero name **Templar** (Hero 2, the Armoured Guardian); all 17 animations, right-facing, 2× nearest, labelled. Rebuild with `python art_src/templar/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | breathing, shield and sword settle |
| `run` | 8 | 12 | yes | heavy stride, forward lean, sword swept back, shield forward |
| `jump` | 3 | 12 | no | crouch, launch, apex tuck |
| `fall` | 3 | 10 | yes | airborne loop, tabard lifted |
| `land` | 2 | 14 | no | squash, recover |
| `aim_up` | 4 | 6 | yes | guard high: shield raised, sword ready to strike upward |
| `attack_primary` | 7 | 14 | no | Sword Slash: ready, wind-up, rising cut, horizontal cut (frame 4, 0.21 s), low cut, follow-through, recover; fits 0.55 s interval |
| `attack_primary_up` | 6 | 14 | no | upward slash from low wind-up to overhead |
| `ability_shield` | 6 | 16 | no | Shield cast: raises shield high and sword aloft, holds, lowers |
| `hurt` | 3 | 12 | no | backward flinch, shield knocked wide |
| `knockdown` | 3 | 12 | no | falls onto the back |
| `downed` | 4 | 4 | yes | lying on the back on the fallen shield, breathing loop |
| `revive` | 6 | 10 | no | lying (eye lit) → push up → kneel → crouch → rise → idle |
| `heal` | 6 | 8 | no | lowers the shield, takes flask from belt, drinks, returns |
| `victory` | 4 | 8 | yes | shield and sword raised, small hop |
| `block` | 2 | 4 | yes | guard: kite shield raised high in front, braced stance, sword held low at the back |
| `dash` | 4 | 20 | no | shield-first charge toward the cursor, sword trailing behind |

- **Rebuild:** `python art_src/templar/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/templar/verify_tres.gd` (34 `SpriteFrames` animations verified).
- **Known limits:** the downed pose is compact (about 20 px tall); the dropped sword is not shown on the floor in the downed loop (it is in hand again from the first revive frame); no shield VFX glow frames are included here (VFX are separate sets in Section 7).

### 9.2.3 Berserker production sprite set (hero 3, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the gameplay animation list; the `showcase` selection loop and wiring into the arena / character-select rendering (still procedural `HeroPuppet`) are not done yet.

- **Look:** keeps the original berserker puppet identity — horned iron helm with bronze brow band and nose guard, huge hot-orange beard and brows, bare muscular torso with harness straps, iron ring, hot-orange war-paint stripes, grey-brown wolf-pelt shoulder tufts, grey fur boot cuffs, tan studded hide kilt over slate trousers, bronze bracers with a war-paint arm band, bearded iron war axes in both hands. Palette: tanned skin, hot orange `#e2663a` (beard, war paint), iron grey, bright axe steel, bone horns, bronze, tan hide, dark leather.
- **Master source:** `art_src/berserker/` (`berserker_draw.py`, `berserker_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the Archer (Section 9.2.1). Axes can be drawn with the cutting edge on either side of the haft (`flip`) so raised axes face forward. Crescent smear frames are part of the attack frames.
- **Cell / pivot:** 96 × 96 px, hero height 64–66 px including horns, feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies.
- **Runtime files** (`client/assets/sprites/heroes/berserker/`): `berserker_<anim>_right.png` / `berserker_<anim>_left.png` strips, `berserker_frames.tres` (34 animations, `<anim>_right` / `<anim>_left`), `berserker_meta.json`. Master frames: `art_src/berserker/frames/{right,left}/`.
- **Preview:** `art_src/berserker/preview/index.html`; exported copy served at `/preview/berserker/index.html`.
- **Hero sprite sheet (review):** `docs/art/berserker_sprite_sheet.png` — hero name **Berserker** (Hero 3, the Frenzied Axe Brawler); all 17 animations, right-facing, 2× nearest, labelled. Rebuild with `python art_src/berserker/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | breathing, axe arms settle |
| `run` | 8 | 13 | yes | wild stride, forward lean, far axe held high, kilt streaming |
| `jump` | 3 | 12 | no | crouch, launch, apex tuck |
| `fall` | 3 | 10 | yes | airborne loop, kilt lifted |
| `land` | 2 | 14 | no | squash, recover |
| `aim_up` | 4 | 6 | yes | both axes raised high, looking up |
| `attack_primary` | 7 | 14 | no | Dual Axe Swing: wind-up, near axe cleave (hit frame 4, 0.21 s), far axe follows (hit frame 6, 0.36 s), recover; fits 0.42 s interval |
| `attack_primary_up` | 6 | 14 | no | rising double chop from a low crouch to axes overhead |
| `ability_enrage` | 6 | 16 | no | Enrage: coil low, throw both axes skyward and roar (no aura frames; `enrage_aura` VFX is a separate set) |
| `hurt` | 3 | 12 | no | backward flinch |
| `knockdown` | 3 | 12 | no | tumbles onto the back |
| `downed` | 4 | 4 | yes | lying on the back on the fur pelt, breathing loop (axes dropped out of frame) |
| `revive` | 6 | 10 | no | lying (eyes open) → push up → kneel → crouch → rise → idle |
| `heal` | 6 | 8 | no | takes flask from belt with the off hand, drinks, returns |
| `victory` | 4 | 8 | yes | both axes raised, war shout, small hop |
| `block` | 2 | 4 | yes | guard: low crouch, both axes raised and crossed in front of the chest |
| `dash` | 4 | 20 | no | bull-rush lunge toward the cursor, both axes swept back |

- **Rebuild:** `python art_src/berserker/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/berserker/verify_tres.gd` (34 `SpriteFrames` animations verified).
- **Known limits:** the downed pose is compact (about 20 px tall) and the axes are not drawn on the floor in the downed loop (the near axe is back in hand from the first revive frame); no enrage aura or slash spark VFX frames are included here.

### 9.2.4 Healer production sprite set (hero 4, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the gameplay animation list; the `showcase` selection loop and wiring into the arena / character-select rendering (still procedural `HeroPuppet`) are not done yet.

- **Look:** keeps the original healer puppet identity — open ivory hood with teal lining and a gold circlet with a teal gem, warm face with auburn fringe, flowing ivory robe with a mint-teal stole (gold edges and diamond runes), teal hem band and gold trim, ivory mantle with a teal band, gold hem and a brooch, wide bell sleeves with teal cuffs, leather sandals over slate leggings, and a tall wooden staff with gold ferrule and bands, a gold cradle, a glowing mint orb (`#7fe0c4`) and a tilted halo ring that brightens and sparkles with the glow.
- **Master source:** `art_src/healer/` (`healer_draw.py`, `healer_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the Archer (Section 9.2.1). The robe hem has a ground clamp so crouches and falls lift the hem instead of sinking below the floor line.
- **Cell / pivot:** 96 × 96 px, hero height 64–66 px, feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies.
- **Runtime files** (`client/assets/sprites/heroes/healer/`): `healer_<anim>_right.png` / `healer_<anim>_left.png` strips, `healer_frames.tres` (34 animations, `<anim>_right` / `<anim>_left`), `healer_meta.json`. Master frames: `art_src/healer/frames/{right,left}/`.
- **Preview:** `art_src/healer/preview/index.html`; exported copy served at `/preview/healer/index.html`.
- **Hero sprite sheet (review):** `docs/art/healer_sprite_sheet.png` — hero name **Healer** (Hero 4, the Hooded Light Caster); all 17 animations, right-facing, 2× nearest, labelled. Rebuild with `python art_src/healer/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | breathing, robe sway, orb halo pulses |
| `run` | 8 | 13 | yes | gliding stride, robe hem lifted and streaming, mantle trailing, staff carried forward |
| `jump` | 3 | 12 | no | crouch, launch, apex tuck |
| `fall` | 3 | 10 | yes | airborne loop, hem and sleeves lifted, sandals dangling |
| `land` | 2 | 14 | no | squash, recover |
| `aim_up` | 4 | 6 | yes | both hands on the raised staff, orb halo pulsing |
| `attack_primary` | 7 | 14 | no | Radiant Bolt: gather light (orb brightens), thrust staff forward with an orb burst (hit frame 3, 0.14 s), settle; fits the 0.60 s interval |
| `attack_primary_up` | 6 | 14 | no | low gather, rising swing, staff raised overhead with a burst (hit frame 4, 0.21 s), recover |
| `ability_heal` | 6 | 16 | no | Heal: raise the staff overhead, open palm lifts, orb halo expands and sparkles at frames 3–4 (0.13–0.19 s); `heal_aoe` ground ring is a separate VFX set |
| `hurt` | 3 | 12 | no | backward flinch, robe swings forward |
| `knockdown` | 3 | 12 | no | falls onto the back, robe flies up |
| `downed` | 4 | 4 | yes | lying on the back, robe spread, sandals out, fallen staff with a dim orb (breathing loop) |
| `revive` | 6 | 10 | no | lying (eyes open) → push up → kneel → crouch → rise → idle |
| `heal` | 6 | 8 | no | takes the red flask from the sash with the free hand, drinks, returns |
| `victory` | 4 | 8 | yes | staff raised overhead with halo, open hand, small hop |
| `block` | 2 | 4 | yes | guard: staff raised high with a bright orb halo, flask hand lifted, a teal ward arc (dithered, see-through) in front; glint slides along the arc |
| `dash` | 4 | 20 | no | floating glide-step toward the cursor, mantle and robes streaming, teal light streaks trailing |

- **Rebuild:** `python art_src/healer/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/healer/verify_tres.gd` (34 `SpriteFrames` animations verified).
- **Known limits:** no `heal_aoe` ring, leaf sparkles or bolt projectile frames are included (separate VFX sets); the hood face is small at card size; the downed pose is compact (about 19 px tall).

### 9.2.5 Mage production sprite set (hero 5, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the gameplay animation list; the `showcase` selection loop and wiring into the arena / character-select rendering (still procedural `HeroPuppet`) are not done yet.

- **Look:** keeps the original mage puppet identity — pointed royal-blue wizard hat with a violet band, gold stars, a gold star buckle and a gold bobble, wide dark brim over a warm face with a violet hair fringe, glowing light eyes and a high violet collar; long royal-blue robe with a violet centre panel (gold borders and stars), scattered gold stars, violet hem band and gold trim; gold sash with a hanging cyan crystal pendant; wide bell sleeves with arcane-blue cuffs; violet boots with gold cuffs; and a dark wood staff with gold ferrule, bands and an open gold cup that holds a flickering warm flame (white-yellow core, orange body, embers) — or a cyan ice crystal with frost sparkles during Ice Blast. A small open tome (royal-blue cover, gold corners, cream pages, glowing arcane rune) is held in the free hand during Ice Blast and Victory. The body is built shorter (hip at 26.5 px) so the hat top stays at 64–66 px total.
- **Master source:** `art_src/mage/` (`mage_draw.py`, `mage_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the Archer (Section 9.2.1). The robe hem and the staff ferrule have ground clamps so crouches, falls and low grips never sink below the floor line.
- **Cell / pivot:** 96 × 96 px, hero height 64–66 px, feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies.
- **Runtime files** (`client/assets/sprites/heroes/mage/`): `mage_<anim>_right.png` / `mage_<anim>_left.png` strips, `mage_frames.tres` (34 animations, `<anim>_right` / `<anim>_left`), `mage_meta.json`. Master frames: `art_src/mage/frames/{right,left}/`.
- **Preview:** `art_src/mage/preview/index.html`; exported copy served at `/preview/mage/index.html`.
- **Hero sprite sheet (review):** `docs/art/mage_sprite_sheet.png` — hero name **Mage** (Hero 5, the Arcane Spellcaster); all 17 animations, right-facing, 2× nearest, labelled. Rebuild with `python art_src/mage/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | breathing, robe sway, flame flicker and embers |
| `run` | 8 | 13 | yes | gliding stride, hem lifted and streaming, hat leaning, staff carried forward with the flame trailing |
| `jump` | 3 | 12 | no | crouch, launch, apex tuck |
| `fall` | 3 | 10 | yes | airborne loop, hem and sleeves lifted, boots dangling |
| `land` | 2 | 14 | no | squash, recover |
| `aim_up` | 4 | 6 | yes | both hands on the raised staff, flame pulsing |
| `attack_primary` | 7 | 14 | no | Fireball: gather the flame (it swells), thrust the staff forward with a flame burst (hit frame 3, 0.14 s), settle; fits the 0.62 s interval |
| `attack_primary_up` | 6 | 14 | no | low gather pointing forward, rising swing, staff overhead with a flame burst (hit frame 4, 0.21 s), recover |
| `ability_ice_blast` | 6 | 16 | no | Ice Blast: the free hand raises the open tome, the staff swings forward and its flame turns into a cyan crystal with a frost burst (frames 3–4, 0.13–0.19 s), then returns to flame; the area ring and ice blocks are a separate VFX set |
| `hurt` | 3 | 12 | no | backward flinch, hat and brim tilt, robe swings forward |
| `knockdown` | 3 | 12 | no | falls onto the back, robe flies up, flame dies to an ember |
| `downed` | 4 | 4 | yes | lying on the back, robe spread, hat tipped beside the head, fallen staff with an ember (breathing loop) |
| `revive` | 6 | 10 | no | lying (eyes open) → push up → kneel → crouch → rise → idle |
| `heal` | 6 | 8 | no | takes the red flask from the sash with the free hand, drinks, returns |
| `victory` | 4 | 8 | yes | staff raised high with a large flame, open tome held up, small hop |
| `block` | 2 | 4 | yes | guard: staff raised overhead with a large flame and open tome, an icy-blue arcane ward arc (dithered, see-through) in front; rune glint slides along the arc |
| `dash` | 4 | 20 | no | arcane blink-step toward the cursor, robe streaming, blue arcane streaks trailing |

- **Rebuild:** `python art_src/mage/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/mage/verify_tres.gd` (34 `SpriteFrames` animations verified).
- **Known limits:** no fireball projectile or ice ring VFX frames are included (separate VFX sets); the flame-to-crystal change is a hard swap with a size ramp, not a morph; the face is small under the brim at card size.

### 9.2.6 Bandit Swordsman production sprite set (enemy 1, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the regular-enemy animation list in 5.2 and the data attack animation (`attack_slash`); AI, collision bodies and enemy rendering are Phase 4 work and are not started.

- **Look:** hunched cutthroat in ragged gear, not a recoloured hero — deep crimson bandana with knot tails at the back of the head, weathered tan face with angry brow, crooked nose, stubble, goatee and cheek scar, dirty ochre shirt under a ragged leather jerkin with a laced V opening, leather baldric with a rusted iron buckle, deep red waist sash with two torn tails streaming behind, short crimson sash end at the front hip, belt with a battered iron buckle and a coin pouch, bare tanned arms with short shirt sleeves, ochre wrist wraps and fingerless leather glove, ochre shin wraps over patched trousers, worn folded-cuff boots, leather shoulder caps with iron studs, a scrap-iron back plate on the far shoulder and a riveted rusty iron band on the upper arm, and a short notched rusty sword (ring pommel, wrapped grip, crooked rusted crossguard, rust blooms, chipped edge). Palette from Section 4.2: crimson `#8f2f3c` / `#cf4a4a`, leather `#2d2420` / `#5e4532` / `#94704c`, rusty iron, ochre wraps; outline `#1a1218` (plum-shifted, distinct from the heroes' navy outline).
- **Master source:** `art_src/bandit_swordsman/` (`bandit_swordsman_draw.py`, `bandit_swordsman_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the hero sets (Section 9.2.1): supersampled shapes thresholded to the grid, ramps, 1 px light/shadow rims, fold strokes and a 1 px outline. The sword smear frames use a dusty cream/rust crescent (`#f0dcb4` rim over `#cfa56c`) instead of the heroes' steel-white.
- **Cell / pivot:** 96 × 96 px, visible height 62–66 px (hunched idle about 62 px, upright alert about 64 px, sword raised up to 70 px), feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies. Matches the Bandit Swordsman row of Section 3 (96 × 96 cell, 64 px, pivot (48, 88)).
- **Runtime files** (`client/assets/sprites/enemies/bandit_swordsman/`): `bandit_swordsman_<anim>_right.png` / `bandit_swordsman_<anim>_left.png` strips, `bandit_swordsman_frames.tres` (12 animations, `<anim>_right` / `<anim>_left`), `bandit_swordsman_meta.json`. Master frames: `art_src/bandit_swordsman/frames/{right,left}/`. Not wired into gameplay yet (Phase 4).
- **Preview:** `art_src/bandit_swordsman/preview/index.html`; exported copy served at `/preview/bandit_swordsman/index.html`.
- **Enemy sprite sheet (review):** `docs/art/bandit_swordsman_sprite_sheet.png` — enemy name **Bandit Swordsman** (Bandit faction, regular melee chaser); all 6 animations, right-facing, 2× nearest, labelled with frame counts, fps, loop flags and short pose notes. Rebuild with `python art_src/bandit_swordsman/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | hunched stance, slow breath, blade low, off-hand raised, bandana tails and sash fluttering |
| `walk` | 8 | 11 | yes | prowling stride, forward lean, sword dragged back and low, sash streaming, off-hand reaching ahead |
| `alert` | 4 | 12 | no | ducks low → springs upright with blade raised and a shout (mouth open) → levels into a ready guard → drops into the combat stance |
| `attack_slash` | 9 | 11 | no | Rusty Slash: frames 1–3 wind-up / telegraph (coils back, blade high behind, weight on the back leg), frames 4–6 the cut with dusty crescent smear and lunge, frames 7–9 follow-through and recover. 0.82 s total maps to data telegraph 0.32 s, active 0.16 s, recovery 0.38 s |
| `hurt` | 3 | 12 | no | backward flinch, head snaps back, mouth open, sash and tails thrown forward |
| `die` | 8 | 10 | no | hit stagger, knees buckle, topple backwards, land on the back with a bounce, arm drops to the chest, sword slips out of the hand onto the ground, final rest |

- **Pose audit (2026-12-21):** all 36 frames measured and viewed. Every frame's lowest pixel now sits on the feet anchor row (bottom edge 88; nothing below the floor line), no frame touches the cell border. `die` frames 5–8 lie on his back with the head to the LEFT (the side he falls towards, no flip at landing), bandana tails and sash spread on the floor, the sword dropped on the floor in front of his boots. `draw_slash` also takes a (start, end) radius pair so the `attack_slash` smear follows the swept blade path (frames 4–7) instead of floating above the head. A boot-pitch helper (`plant`) lifts pitched ankles so planted boots stay on the ground line in all upright animations.
- **Rebuild:** `python art_src/bandit_swordsman/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/bandit_swordsman/verify_tres.gd` (12 `SpriteFrames` animations verified).
- **Known limits:** the slash smear and dust are drawn inside the attack frames; the ground warning marker and hit VFX (`enemy_slash`) are separate VFX sets. No `block`, `stagger` or `taunt` animations (not in the data or the regular-enemy list). Enemy AI, animation wiring and balance stay in Phase 4.

### 9.2.7 Bandit Archer production sprite set (enemy 2, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the regular-enemy animation list in 5.2 (including the `retreat` loop the ranged kiter AI needs) and the data attack animation (`attack_bow`); AI, projectile, collision bodies and enemy rendering are Phase 4 work and are not started.

- **Look:** a lean, wiry skirmisher, clearly different from the Bandit Swordsman and from the hooded hero Archer — mud-olive ragged hood with a floppy frayed peak drooping behind and a cowl over the shoulders, a deep crimson scarf wrapped over the nose, mouth and neck with a knot and two ragged tails streaming back and down, a shadowed face with one scowling eye under the brow (wide open in alert and hurt), a torn dirty ochre tunic with ragged hem and a torn side hole under a short ragged leather vest open at the chest, a diagonal quiver strap with an iron ring, a leather quiver slung on the back with four fletched arrows (ochre, cream, ochre, crimson) fanning out behind the far shoulder, a narrow deep red waist sash with a short ragged tail, a belt with an iron buckle and a skinning knife in a sheath on the back hip, wiry bare arms with a short ragged sleeve, ochre wrist wraps, a stitched leather bracer with crimson cord laces on the bow arm and one fingerless glove, ragged hood-cloth shoulder drapes with an iron stud, ochre shin wraps over patched trousers, slim worn boots, and a short recurve hunting bow of dark wood with a crimson-wrapped leather grip, horn nocks and a pale string. Palette from Section 4.2 plus a mud-olive cloth ramp, dark bow wood and pale string; outline `#1a1218`.
- **Master source:** `art_src/bandit_archer/` (`bandit_archer_draw.py`, `bandit_archer_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py`). Same 1 px grid method as the hero sets (Section 9.2.1): supersampled shapes thresholded to the grid, ramps, 1 px light/shadow rims, fold strokes and a 1 px outline. The bow is parametric (grip, angle, string pull, nocked arrow, release twang) so the draw, release and recover frames share one rig.
- **Cell / pivot:** 96 × 96 px, visible height 62–66 px (hood top about 64 px, bow raised up to about 56 px at full draw), feet anchor (48, 88), authored facing right; left-facing frames are exact mirrored copies. Matches the Bandit Archer row of Section 3 (96 × 96 cell, 64 px, pivot (48, 88)).
- **Runtime files** (`client/assets/sprites/enemies/bandit_archer/`): `bandit_archer_<anim>_right.png` / `bandit_archer_<anim>_left.png` strips, `bandit_archer_frames.tres` (14 animations, `<anim>_right` / `<anim>_left`), `bandit_archer_meta.json`. Master frames: `art_src/bandit_archer/frames/{right,left}/`. Not wired into gameplay yet (Phase 4).
- **Preview:** `art_src/bandit_archer/preview/index.html`; exported copy served at `/preview/bandit_archer/index.html`.
- **Enemy sprite sheet (review):** `docs/art/bandit_archer_sprite_sheet.png` — enemy name **Bandit Archer** (Bandit faction, regular ranged skirmisher); all 7 animations, right-facing, 2× nearest, labelled with frame counts, fps, loop flags and short pose notes. Rebuild with `python art_src/bandit_archer/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | light crouch, bow carried low in front, off-hand loose at the belt, scarf tails and hood peak flutter |
| `walk` | 8 | 11 | yes | wary stride, small forward lean, bow carried low, eyes on the target, scarf streaming |
| `retreat` | 8 | 13 | yes | backpedal away from a close hero: leans back, bow held up to cover, off-hand braced forward, reversed hurried step cycle, scarf tails bouncing (satisfies the `retreat` requirement in 5.2 for the ranged kiter AI) |
| `alert` | 4 | 12 | no | half turned away → snaps upright with wide eyes and the bow whipped up → half draws an arrow → settles into the aim |
| `attack_bow` | 9 | 10 | no | Bandit Arrow: frames 1–4 raise the bow, nock and draw to the jaw (0.4 s telegraph; data 0.45 s), frame 5 release with string twang and the drawing hand flung back (0.1 s; data 0.08 s active), frames 6–9 recoil and lower the bow (0.4 s; data 0.30 s recovery). 0.90 s total maps to data cooldown 2.0 s |
| `hurt` | 3 | 12 | no | backward flinch, eyes wide, bow knocked aside, scarf tails thrown forward |
| `die` | 8 | 10 | no | hit stagger, knees buckle, topple backwards, land on the back with a bounce, arm drops to the chest, the bow slips out of the hand and lies on the ground beside a loose arrow, final rest |

- **Pose audit (2026-12-21):** all 44 frames measured and viewed. Every frame's lowest pixel sits on the feet anchor row (bottom edge 88; nothing below the floor line), no frame touches the cell border. `die` frames 5–8 lie on his back with the head to the LEFT (the side he falls towards, no flip at landing), the hood peak squashed flat on the floor beyond the head, the scarf tails spread on the floor, the bow and the loose arrow lying on the floor in front of his legs. A boot-pitch helper (`plant`) lifts pitched ankles so planted boots stay on the ground line in all upright animations.
- **Rebuild:** `python art_src/bandit_archer/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/bandit_archer/verify_tres.gd` (14 `SpriteFrames` animations verified).
- **Known limits:** the loosed arrow projectile, the aim line and hit VFX (`enemy_arrow`) are separate VFX sets and not drawn here. The alert half-draw holds a nocked arrow briefly; the game should play `attack_bow` from the alert end pose or from idle without a visible pop. No `block`, `stagger` or `taunt` animations (not in the data or the regular-enemy list). Enemy AI, animation wiring and balance stay in Phase 4.

### 9.2.8 Bandit Brute production sprite set (enemy 3, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the regular-enemy animation list in 5.2 and both data attack animations (`attack_cleave`, `attack_slam`); AI, collision bodies and enemy rendering are Phase 4 work and are not started.

- **Look:** a hulking bare-bellied bruiser that matches the Brute design line in Section 4.2 — massive shoulders and wiry-thick arms, a huge bare belly with a navel, stretch marks, chest hair and an old scar, a dark leather harness of two straps crossing on the chest with an iron ring and rivets, a broken round wooden shield (planks, iron rim, boss and rivets, a big bite torn out of the upper-back edge with pale splinters) strapped on the far shoulder, a ragged dark leather kilt under a heavy leather belt with studs, a big riveted iron buckle plate with rust blooms and a hanging iron ring, a torn crimson cloth banner hanging from the belt in front, a torn crimson armband on the near bicep, a rusted iron wrist manacle with a broken chain link on the near wrist, an ochre wrist wrap on the far arm, a dark leather knee wrap with an iron stud, ochre shin wraps, heavy leather boots with iron toe caps and heel plates on thick soles, and a big brutal head: thick neck, shaved scalp with stubble and a pale scar, heavy brow ridge over a small angry eye, big broken nose with a crooked crease and scar, chipped teeth over a jutting lower lip, stubble beard, big lumpy ear, a crimson headband with a knot and two ragged tails. Weapon: a huge iron-bound wooden maul — thick wooden haft, dark leather grip with crimson cord wrap, iron pommel cap, iron bands along the haft, a fat wooden club head bound with two riveted iron bands, four iron side studs and an iron end cap with a spike. No heavy plate armour. Ruddy weathered tan skin (ramp distinct from the regular bandits), bandit crimson, leather browns, ochre wraps, rusted iron, dark wood; outline `#1a1218`.
- **Master source:** `art_src/bandit_brute/` (`bandit_brute_draw.py`, `bandit_brute_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py` with a 128 × 112 canvas). Same 1 px grid method as the hero sets (Section 9.2.1): supersampled shapes thresholded to the grid, ramps, 1 px light/shadow rims, fold strokes and a 1 px outline. The maul is parametric (grip, angle); the attack frames use a two-handed grip with the far arm drawn over the haft, a reusable dusty crescent smear (`draw_slash`), a dust-cloud builder (`draw_dust`) and ground crack strokes (`draw_cracks`). The preview template reads `cellW` / `cellH` from the meta JSON.
- **Cell / pivot:** **128 × 112 px** (Section 3 Bandit Brute row), visible body height 84 px (head top 83–84 px; the maul, the coiled cleave and the raised slam reach higher inside the cell, up to about 97 px), feet anchor **(64, 104)**, authored facing right; left-facing frames are exact mirrored copies. Contact body from data: 50 × 70 px.
- **Runtime files** (`client/assets/sprites/enemies/bandit_brute/`): `bandit_brute_<anim>_right.png` / `bandit_brute_<anim>_left.png` strips, `bandit_brute_frames.tres` (14 animations, `<anim>_right` / `<anim>_left`), `bandit_brute_meta.json` (includes `cell`, `cellW`, `cellH`). Master frames: `art_src/bandit_brute/frames/{right,left}/`. Not wired into gameplay yet (Phase 4).
- **Preview:** `art_src/bandit_brute/preview/index.html`; exported copy served at `/preview/bandit_brute/index.html`.
- **Enemy sprite sheet (review):** `docs/art/bandit_brute_sprite_sheet.png` — enemy name **Bandit Brute** (Bandit faction, regular heavy melee); all 7 animations, right-facing, 2× nearest, labelled with frame counts, fps, loop flags and short pose notes. Rebuild with `python art_src/bandit_brute/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | heavy breathing, shoulders and belly heave, maul head resting on the ground in front, headband tails flutter |
| `walk` | 8 | 8 | yes | slow heavy trudge: body rocks and bobs, maul dragged low at the side, off-hand swinging, headband tails streaming |
| `alert` | 4 | 10 | no | hunches → straightens and whips the maul up → hoists it and roars, head back → growls in a ready stance |
| `attack_cleave` | 12 | 10 | no | Crushing Cleave: frames 1–6 hoist the maul over the far shoulder and coil back on the rear leg, head turned to the target (0.50 s telegraph; data 0.55 s) → frames 7–8 the overhead cut across the front with a wide dusty smear (0.20 s; data 0.22 s active) → frames 9–12 follow-through with the maul striking the ground (dust, cracks), haul up and recover (0.40 s; data 0.50 s recovery). 1.20 s total maps to data cooldown 2.2 s |
| `attack_slam` | 13 | 8 | no | Ground Slam: frames 1–6 hoist the maul straight overhead with both hands, lean back and bellow (0.75 s telegraph; data 0.80 s) → frames 7–8 the maul slams down onto the ground in front: impact frame with ground cracks and a wide dust ring blown out around the feet (0.25 s; data 0.20 s active) → frames 9–13 hunched over the impact, dust drifts, haul the maul back and recover (0.625 s; data 0.65 s recovery). 1.625 s total maps to data cooldown 6.0 s |
| `hurt` | 3 | 12 | no | heavy flinch: rocks back a little (flinch resistance 0.5 in data), grunts, the maul wobbles |
| `die` | 10 | 10 | no | hit stagger, staggers back, both knees crash onto the ground (cracks), pitches forward, falls flat face-down with a dust burst, settles, near arm slides back, final rest beside the dropped maul |

- **Pose audit (2026-12-21):** all 54 frames measured and viewed. No frame touches the cell border any more (the `die` frames used to reach row 111, the last row of the 112 px cell). `die`: the falling maul (frame 5) no longer swings through the floor; frames 6–10 lie face-down with the near arm stretched flat on the floor (elbow no longer sinks through it) and the dropped maul resting on the floor in front of his hands, studs touching the ground line. Lowest opaque rows are 106–108 (boots, body and dust), the same as the idle, walk and attack frames. A boot-pitch helper (`plant`) lifts pitched ankles so planted boots stay on the ground line in all upright animations.
- **Rebuild:** `python art_src/bandit_brute/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/bandit_brute/verify_tres.gd` (14 `SpriteFrames` animations, 128 × 112 frames verified).
- **Known limits:** the Ground Slam area warning marker and the `ground_slam` / `enemy_cleave` VFX are separate VFX sets; only the impact dust cloud and ground cracks are drawn inside the attack frames (they reach about 50 px each side of the body, far less than the 150 px gameplay radius). No `retreat`, `block`, `stagger` or `taunt` animations (not in the data or the regular-enemy list). Enemy AI, animation wiring and balance stay in Phase 4.

### 9.2.9 Bandit Commander production sprite set (enemy 4, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the regular-enemy animation list in 5.2, both data attack animations (`attack_slash` for "Officer's Cut", `attack_throw` for "Throwing Knife") and the data behaviour animation (`behavior_rally` for "Rallying Cry"); AI, collision bodies and enemy rendering are Phase 4 work and are not started.

- **Look:** a tall, sharp veteran officer that matches the Commander design line in Section 4.2 ("crimson officer coat or cape, plumed hat or crested helm, twin knives, brass gorget; visually louder than regular bandits but far smaller than Rusk") — a fitted crimson officer coat with a dark lapel opening showing a dark shirt, brass-edged lapels, two rows of brass buttons, flared cuffs with brass trim and pointed coat tails with brass hem trim; a darker crimson half-cape streaming behind with fold strokes and a brass-trimmed ragged hem; a dark cavalier hat with a curled wide brim, a tall crown, a brass hat band, a round brass badge and a brass plume socket, carrying a long crimson plume with a cream tip that sweeps back and tumbles down; a brass gorget crescent at the throat; brass-rimmed crimson epaulettes with hanging brass bullion fringe on both shoulders; a dark leather bandolier across the chest holding three throwing-knife hilts (brass pommels) and a short brass-pommelled dagger at the back hip; a dark belt with a rectangular brass buckle; dark trousers with a crimson side stripe on the near leg; tall dark leather boots with folded cuffs, a dark strap with a small brass buckle at mid-shin, brass ankle studs and slim pointed toes on dark heel blocks and soles; dark leather gloves. Head: lean weathered tan face, thin hat shadow across the brow, angry dark brow over a narrow eye, long pointed nose, swept dark moustache with curled tips, pointed goatee, jaw stubble, sideburn, a duelling scar on the cheek and a brass earring. Weapons: an officer's cutlass (curved steel blade with a bright cutting edge, brass crossguard and knuckle bow, brass-wired dark grip and brass pommel) and small throwing knives (dark grip, brass pommel and guard, leaf steel blade). Palette: bandit crimson coat, darker crimson cape, brass, dark hat leather, cream plume tip, steel, weathered tan, dark trousers and boots; outline `#1a1218`.
- **Master source:** `art_src/bandit_commander/` (`bandit_commander_draw.py`, `bandit_commander_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`; shares a copy of `pixelkit.py` with a 96 × 96 canvas). Same 1 px grid method as the hero sets (Section 9.2.1): supersampled shapes thresholded to the grid, ramps, 1 px light/shadow rims, fold strokes and a 1 px outline. The cutlass, throwing knife and hat are parametric (grip / hand, angle; hat origin, tilt, plume sway) and reused in the hand, in the air and on the ground; the Officer's Cut uses a steel-white crescent smear (`draw_slash`), the Rallying Cry uses gold sound arcs (`draw_shout`), and `foot_low` keeps a pitched boot on the ground line. Raised guard frames draw the cutlass and fist in front of the head (`sabre_front`) and the off-hand throw draws the far arm in front of the chest. The lying frames put him flat on his back, head to the left, with the hat, cutlass and plume on the floor. The preview template reads `cellW` / `cellH` from the meta JSON.
- **Cell / pivot:** **96 × 96 px** (Section 3 Bandit Commander row), visible body height **72 px** (idle frames are 73 px tall with the hat crown and outline; the hoisted cutlass in `behavior_rally` reaches about 79 px, the smear in `attack_slash` reaches to x 84, the lying frames span x 7–87), feet anchor **(48, 88)**, authored facing right; left-facing frames are exact mirrored copies. Contact body from data: 34 × 56 px.
- **Runtime files** (`client/assets/sprites/enemies/bandit_commander/`): `bandit_commander_<anim>_right.png` / `bandit_commander_<anim>_left.png` strips, `bandit_commander_frames.tres` (16 animations, `<anim>_right` / `<anim>_left`), `bandit_commander_meta.json` (includes `cell`, `cellW`, `cellH`). Master frames: `art_src/bandit_commander/frames/{right,left}/`. Not wired into gameplay yet (Phase 4).
- **Preview:** `art_src/bandit_commander/preview/index.html`; exported copy served at `/preview/bandit_commander/index.html`.
- **Enemy sprite sheet (review):** `docs/art/bandit_commander_sprite_sheet.png` — enemy name **Bandit Commander** (Bandit faction, elite melee and buffer); all 8 animations, right-facing, 2× nearest, labelled with frame counts, fps, loop flags and short pose notes. Rebuild with `python art_src/bandit_commander/make_sheet.py`.

| Animation | Frames | fps | Loop | Notes |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 6 | yes | poised stance, cutlass low in front in a guard, off-hand behind the hip, breathing bob, cape and plume sway |
| `walk` | 8 | 11 | yes | confident strut: cutlass carried upright and bobbing at the near hand, free hand swinging in front, coat tails and cape streaming, plume bouncing |
| `alert` | 4 | 12 | no | hunched back → snaps upright with the cutlass swept up high and the off-hand at the knife bandolier → cutlass levelled at the target with a bark → settles into the duelling guard |
| `attack_slash` | 9 | 11 | no | Officer's Cut: frames 1–3 wind-up — weight shifts back and the cutlass is drawn up in front of the shoulder, blade cocked high over the shoulder (0.27 s telegraph; data 0.30 s) → frames 4–5 the cut — step into a lunge, cutlass brought down in a diagonal cut with a steel-white smear (0.18 s; data 0.16 s active) → frames 6–9 low follow-through with a fading smear, push back up and recover to the guard (0.36 s; data 0.35 s recovery). 0.82 s total maps to data cooldown 1.2 s |
| `attack_throw` | 9 | 12 | no | Throwing Knife: frames 1–4 off-hand pulls a knife from the chest bandolier, raises it and cocks it high beside the head while the cutlass aims at the target, weight on the rear foot (0.33 s telegraph; data 0.35 s) → frame 5 release — the body whips forward, the off-hand extends and the knife leaves it with motion-blur streaks (0.083 s; data 0.08 s active) → frames 6–9 follow-through across the body, recoil and recover to the guard (0.33 s; data 0.30 s recovery). 0.75 s total maps to data cooldown 4.5 s |
| `behavior_rally` | 8 | 8 | no | Rallying Cry: frame 1 braces and draws breath → frame 2 cutlass starts to rise, off-hand swings back → frames 3–5 cutlass hoisted high overhead, head back, mouth open bellowing, gold sound arcs in front of the face (0.6 s telegraph peak; data 0.6 s) → frame 6 sweeps the cutlass down-forward → frames 7–8 command point with the blade thrust at the enemy (1.0 s total; the 6 s ally buff is held by the game, play one-shot and optionally hold the last frame) |
| `hurt` | 3 | 12 | no | sharp flinch: head and hat snap back, cutlass knocked up and aside, off-hand flung out, plume whips forward, recovers |
| `die` | 8 | 10 | no | struck → staggers back, blade thrown up → knees give way, the hat lifts off → down on one knee, the hat tumbles above him → falls flat on his back, cutlass and hat tumbling → lands with one arm up → settles → final rest flat on his back, the hat, plume and cutlass lying on the floor |

- **Rebuild:** `python art_src/bandit_commander/export.py`, Godot import, then `Godot --headless --path client -s ../art_src/bandit_commander/verify_tres.gd` (16 `SpriteFrames` animations, 96 × 96 frames verified).
- **Known limits:** the `enemy_slash` and `enemy_knife` VFX and the `bandit_rally` buff effect are separate VFX sets; only the steel-white smear, the released knife with blur streaks and the gold sound arcs are drawn inside the frames, and the released knife is drawn only in the release frame (the game spawns the projectile). No `retreat`, `block`, `stagger` or `taunt` animations (not in the data or the regular-enemy list). Enemy AI, animation wiring and balance stay in Phase 4.

### 9.2.10 Civilian production sprite set (captured villagers, Mission 1, 2026-12-21)

Status: **first pass delivered for review**. Sprite set covers the civilian animation list in 5.2, the four Mission 1 roles in `shared/data/missions.json` (Captured Woodcutter, Cook, Scout, Merchant) and every animation reference in `shared/data/civilians.json` (type `captured_villager`, spriteSet `npcs/civilians/villager`). Rescue, rope damage, reward logic and civilian rendering are Phase 4 work and are not started.

- **Look:** earthy village clothes with **no weapons**, light hemp rope bindings, one distinct silhouette per role: **Woodcutter** — green flannel shirt with a dark plaid check and a leather brace strap, rolled dark trousers, heavy work boots, shaggy brown hair, full brown beard and moustache. **Cook** — big cream kerchief with a back knot and a short tail, rose dress with a white waist apron (bib, skirt panel, pocket and ties) and a wooden spoon tucked at the hip, dark stockings, soft leather shoes, rosy cheeks, hair bun. **Scout** — brown flat cap with a cream feather, tan hooded tunic with a belt and pouch, blue travelling cloak hanging behind, blue scarf at the neck, narrow trousers and dark boots, short cropped hair. **Merchant** — dark cavalier hat with a burgundy band and gold buckle, ochre long coat with wide cuffs and a collar, dark waistcoat over a cream shirt, cream cravat, a gold-buckled coin purse on the belt, sideburns, thin moustache and pointed goatee. Hemp rope: two chest wraps, a shin wrap, a back knot and two loose ends; dropped rope pieces are drawn a shade darker. Outline `#1a1218`.
- **Master source:** `art_src/civilians/` (`pixelkit.py`, `civilian_draw.py`, `civilian_anims.py`, `export.py`, `make_sheet.py`, `preview_template.html`, `verify_tres.gd`). One parameterised rig (`ROLES` in `civilian_draw.py`) and one pose builder (`build_figure(role, pose)`) draw all four roles and all seven animations: standing legs use IK to fixed foot anchors, kneeling / rising frames pass explicit knee and ankle points (`far_leg` / `near_leg`), `arms='behind'` binds the hands behind the back, `rope=False` drops the chest rope, `ropes` draws the freed rope pieces, `bits` draws flying hemp fibers, `floor_clip` keeps cloth on the floor line in kneeling frames and `_plant` keeps a pitched planted boot on the ground line. Same 1 px grid method as the other sets (Section 9.2.1).
- **States (request → animation):** **Captured** = `tied_idle` (kneeling, bound, head hanging; loop). **Rope damaged** = `rope_hit` (flinch, hemp fibers pop; the rope is whole again when `tied_idle` restarts, `ropeState.hp` and the `rope_damage` VFX carry the damage look). **Freed** = `rope_break` (strain, snap, loops fly off, arms free, pushes up) then `rescue_stand` (crouch → stands, rubs the wrists; 8 frames at 9 fps = 0.89 s, matching `freedState.durationSeconds` 0.9). **Waiting for interaction** = `freed_idle` (hands clasped, looks around, calls out and waves; the interaction indicator itself is a separate VFX). **Rewarded** = `thank_you` (clasp, bow, cheer, little hop, settle) then the resting loop `rescued_idle`. `rope_break` frame 5 and `rescue_stand` frame 1 are the same crouch pose so the two can be chained without a pop.
- **Cell / pivot:** **96 × 96 px** (Section 3 Captured Villager row), anchor **(48, 88)**, authored facing right; left-facing frames are exact mirrored copies. Standing height (outline included): Woodcutter 60 px, Cook 55 px (short build), Scout 58 px, Merchant 58 px (Section 3 nominal 58 px). Bound kneeling height 38–43 px, width 26–28 px, inside the data rope hurtbox 30 × 52. All frames keep the bottom on row 88, except the thank-you hop frame (bottom 86, feet off the ground). All frames span x 26–72.
- **Runtime files** (`client/assets/sprites/civilians/civilian_<role>/`, role = `woodcutter` | `cook` | `scout` | `merchant`): `civilian_<role>_<anim>_right.png` / `civilian_<role>_<anim>_left.png` strips, `civilian_<role>_frames.tres` (14 animations: 7 × `<anim>_right` / `<anim>_left`; 56 animations in total across the four roles), `civilian_<role>_meta.json` (includes `cell`, `cellW`, `cellH`, `anchor`, `ropeHurtbox`, `gameRefs`, per-animation `state`). Master frames: `art_src/civilians/frames/<role>/{right,left}/`. Not wired into gameplay yet (Phase 4).
- **Preview:** `art_src/civilians/preview/<role>/index.html`; exported copy served at `/preview/civilians/<role>/index.html`.
- **Sprite sheets (review):** `docs/art/civilian_<role>_sprite_sheet.png` — one sheet per role, all 7 animations, every frame, right-facing, 2× nearest, labelled with state, frame counts, fps, loop flags and short pose notes. `docs/art/civilians_overview.png` — all four roles side by side in the five states (one column per state). Rebuild with `python art_src/civilians/make_sheet.py`.

| Animation | State | Frames | fps | Loop | Notes |
| --- | --- | ---: | ---: | --- | --- |
| `tied_idle` | Captured | 6 | 6 | yes | kneeling, hands tied behind the back, chest and shin wraps, head hanging; slow breath, a short tug at the rope with gritted teeth, slumps back |
| `rope_hit` | Rope damaged | 3 | 12 | no | rope takes a hit: jerks back, eyes shut, teeth gritted, hemp fibers pop from the chest rope, settles back with the rope frayed |
| `rope_break` | Freed | 5 | 10 | no | frame 1 strain (fibers snapping) → frame 2 the rope snaps: loops fly outward, arms fly open, eyes wide → frame 3 loops drop, arms come forward, starts to rise → frame 4 on the knees, hands down in front, rope on the floor behind → frame 5 half risen, hands on the knee |
| `rescue_stand` | Freed | 8 | 9 | no | crouch → pushes up off the knees → straightens → stands tall, eyes shut in relief, hands together → rubs the sore wrists → shakes the hands free → settles, looks up at the hero. 0.89 s total; data `freedState.durationSeconds` 0.9 |
| `freed_idle` | Waiting for interaction | 4 | 5 | yes | hands clasped at the belly, looks around, calls out and waves the near hand, hand held up ready for interaction |
| `thank_you` | Rewarded | 8 | 8 | no | hands clasped at the chest, bows the head, throws the arms open with a cheer, little hop (feet 2 px off the ground), lands, clasps again with a happy nod, last grateful wave, settles |
| `rescued_idle` | Rewarded | 4 | 5 | yes | relaxed content stance, hands loose at the sides, slow breath and a content nod (extra resting loop after `thank_you`, not yet referenced in data) |

- **Rebuild:** `python art_src/civilians/export.py`, `python art_src/civilians/make_sheet.py`, Godot import, then `Godot --headless --path client -s ../art_src/civilians/verify_tres.gd` (4 `SpriteFrames` resources, 14 animations each = 56, frame counts, fps, loop flags and 96 × 96 frames verified: `RESULT: OK`).
- **Pose audit (2026-12-21):** arms — the bare elbow under a cuffed sleeve is removed, the bare forearm and wrist are slimmer and the sleeve reaches the mid forearm with a cuff ring; hands are slightly smaller; the neutral standing pose hangs the hands at the sides (before, both hands merged into one lump at the belly). Raised-arm frames — the waving hand (`freed_idle` frames 3–4, `thank_you` frame 7) and the open cheer arms (`thank_you` frames 3–4) are moved forward of the face, so the hand no longer covers it. `rope_break` frame 3 — the dropped rope loops rest on the floor (before, they floated at knee height). `rescued_idle` — four distinct frames (frame 4 duplicated frame 1 before). Face — smaller cheek and nose highlights, brow clear of the eye. Re-checked: no isolated pixels, no border touches, all frame bottoms on row 88 except the hop frame (86), no repeated loop frames.
- **Known limits:** 152 unique frames (4 roles × 38) against the 20–30 frame planning estimate for a single civilian set in Section 10. No walk or run animations: the data keeps freed civilians in place. The rope, the `rope_damage` / `civilian_reward` VFX, the interaction indicator and the gold sparkle are not part of this set; only the rope pieces inside `rope_break`, the hemp fibers in `rope_hit` / `rope_break` and the raised hand of `freed_idle` are drawn in the frames. `rope_hit` does not show a partly broken rope; the rope looks whole in `tied_idle` and only looks frayed inside `rope_hit` and `rope_break`. Civilian spawning, rescue radius, rope health, reward text and animation wiring stay in Phase 4.

### 9.2.11 Rusk, the Bandit Captain production sprite set (boss, Mission 1, 2026-12-22)

Status: **first pass delivered for review**. Sprite set covers the Rusk animation list in 5.2 and every animation reference in `shared/data/enemies.json` (enemy `rusk`: `attack_cleave`, `attack_slam`, `attack_charge`, `attack_throw`, `attack_rage`, `attack_whirl`, `attack_summon`, `hurt`, `stagger`, `die`, `intro_emerge`, `intro_taunt`, `idle`, `walk`).

- **Look:** a mountain of a man — battered iron breastplate over a crimson tabard, a torn crimson war cape, a grey wolf-pelt mantle across the shoulders, one huge spiked iron pauldron, iron greaves and knee guards, a scarred bald head under a riveted iron half-helm with a nasal bar and two short horns, a braided black beard with gold rings, crimson war paint, and a two-handed bandit cleaver (broad notched blade, gold runes, red rag on the haft). A lit flask hangs at the belt (Blazing Flask). Silhouette: broad shoulders, horned helm, big cleaver, red cape.
- **Scale:** cell **224 × 192 px**, anchor feet **(112, 184)**, visual height **128 px** (2× the 64 px bandits). Drawn in the solo mission at `ActorScale.SCALE * 1.12` (about 2.1× ordinary bandits). Body 92 × 120 px. Authored facing right; left-facing frames are exact mirrored copies.
- **Master source:** `art_src/rusk/` (`pixelkit.py`, `rusk_draw.py`, `rusk_anims.py`, `export.py`, `make_sheet.py`); frames in `art_src/rusk/frames/{right,left}/`.
- **Runtime files:** `client/assets/sprites/enemies/rusk/rusk_<anim>_right.png` / `rusk_<anim>_left.png` strips and `rusk_frames.tres` (28 animations: 14 × right/left; 75 right-facing frames).
- **Review sheet:** `docs/art/rusk_sprite_sheet.png` (all animations, every frame, 2× nearest).

| Animation | Frames | fps | Loop | Use |
| --- | ---: | ---: | --- | --- |
| `idle` | 4 | 5 | yes | idle |
| `walk` | 6 | 9 | yes | walking |
| `attack_cleave` | 6 | 12 | no | Cleaver Smash |
| `attack_slam` | 7 | 11 | no | Ground Slam |
| `attack_charge` | 4 | 10 | yes | Shoulder Charge |
| `attack_throw` | 5 | 12 | no | Blazing Flask |
| `attack_rage` | 6 | 10 | no | Berserker Rage |
| `attack_whirl` | 6 | 12 | no | Whirlwind Cleave |
| `attack_summon` | 5 | 10 | no | Reinforcements |
| `hurt` | 2 | 12 | no | damage reaction |
| `stagger` | 4 | 7 | no | poise break (also reused after a wall-impact charge) |
| `die` | 8 | 8 | no | death |
| `intro_emerge` | 6 | 7 | no | cinematic: Rusk emerges |
| `intro_taunt` | 6 | 8 | no | cinematic: taunt |

- **Known limits:** VFX (`boss_cleave`, `boss_ground_slam`, `boss_charge`, `boss_flask`, `boss_berserker_rage`, `boss_whirlwind`, `boss_reinforcements`, `boss_enrage`) are data references, not authored art files.

### 9.2.12 Mission 1 environment set (Bandit Territory, 2026-12-22)

Status: **first pass delivered for review**. Covers every section of the full Mission 1 layout `m1_bandit_territory` (`shared/data/encounters.json`).

- **Parallax layers** (`client/assets/sprites/world/m1/`): `m1_sky.png` (640 px tile, dusk sky with stars and moon glow), `m1_far.png` (1024 px tile, far mountain ridges and forest line), `m1_mid.png` (1024 px tile, near forest, palisade and watchtower silhouettes), `m1_fg.png` (640 px tile, dark foreground brush). Layer order and parallax factors from `m1_scene.json → parallax`.
- **Section backdrops** (12 PNGs, `m1_sec_00_mission_intro.png` … `m1_sec_11_rusk_hall.png`, each authored at its section width, 380–2100 px × 360): forest trail, old forest path, first captive wrecked cart, outer camp (tents, campfire, watch post, palisade, banners), barricade ambush, smuggler's cache (ruined hut, wagon), hidden cave (camp nook, stalagmites, glints), broken wooden bridge over the ravine, ruined keep approach, fortress gate, and the Rusk hall (dark stone, red Ashen Crown banners, weapon racks, benches, throne dais, braziers, red carpet).
- **Scene data:** `m1_scene.json` (layers, tile sizes, parallax factors, 12 section rectangles, 20 light sources: lanterns, campfires, braziers, torches; gate, throne, arena and carpet x positions). Loaded by `client/src/mission/mission_world.gd`.
- **Generator:** `art_src/mission1/mission_scene.py` (Pillow + numpy). Review sheet: `docs/art/mission1_overview.png` (all sections and layers, labelled).
- **Known limits:** the cave and the fortress interior are backdrops with a darkening frame, not separate closed tilesets; fires are scene data used for light flicker, not animated sprites.

### 9.2.13 Phase 8 additions — hero showcase loops and VFX sprite set (2026-12-22)

Status: **delivered for review, wired into gameplay, awaiting approval**.

- **Hero `showcase` loops** (5 heroes): `art_src/<hero>/<hero>_anims.py` (`showcase_poses`), exported by `art_src/<hero>/export.py` to `client/assets/sprites/heroes/<hero>/<hero>_showcase_{right,left}.png`, registered in `<hero>_frames.tres` and `_meta.json` (archer 14 frames @ 8 fps; templar 19, berserker 18, healer 19, mage 18 @ 10 fps). Played by the character-select stage, the hero cards on hover, the keyboard cursor and the main menu lineup. `hero_sprite.gd` tags the showcase step `ability` so the stage accent ring fires. Review sheets: `docs/art/phase8_showcase_<hero>.png` (2×).
- **VFX sprite set** (`client/assets/sprites/vfx/`): 37 effects, 314 frame cells, strips `vfx_<name>.png` + manifest `vfx.json` (file, cell, frames, fps, loop, dirs, anchor, desc). Families: projectiles (arrow_player, arrow_enemy, knife_enemy, fireball, radiant_bolt, ice_shard), melee slashes (slash_sword, slash_axe, slash_bandit, slash_boss, slash_whirl), impacts (impact_sword, impact_block, impact_arrow, impact_arcane, impact_ice), explosions (explosion_small, explosion), ice (ice_burst), healing (heal_ring), shields (shield_cast, shield_pop, shield_bubble), rescue (rescue_burst), boss attacks (boss_slam, boss_charge_dust), auras (enrage_embers, boss_enrage), loot and pickups (loot_glint, pickup_potion, pickup_buff, pickup_mana, pickup_future), flames (flame_campfire, flame_brazier, flame_torch, flame_small). Direction order for `dirs > 1`: E, SE, S, SW, W, NW, N, NE.
- **Generator:** `art_src/vfx/vfx_sheet.py` (Pillow + numpy, 1× pixels, palette ramps from Section 4.3, fully opaque or transparent pixels only). Review sheet: `docs/art/phase8_vfx_overview.png`.
- **Runtime:** `client/src/core/vfx_kit.gd` (`has`, `info`, `length`, `texture`, `dir_index`, `draw`; returns `false` when the asset is missing so the procedural fallback stays). Wired in `arena_fx.gd` (Mission 1, Combat Arena), `mission_world.gd` (pickups, 20 fires, boss enrage aura) and `mp_fx.gd` (online projectiles and slashes).
- **Known limits:** `impact_ice`, `boss_slam` and `boss_charge_dust` have no live event caller yet; `ice_shard` is used only by the multiplayer projectile map; `explosion` (112 px) appears for an `area_pulse` with kind `damage`. Full list of remaining procedural art and placeholders: `docs/ASSET_INVENTORY.md` section 8.

### 9.3 Import settings (Godot 4.8)

- Texture filter: nearest (project default). Mipmaps: off. Compress mode: lossless for pixel art. Premultiply alpha: off unless a specific blend effect needs it and is tested.
- Texture import reimport is deterministic; no runtime image generation.
- SpriteFrames cell sizes match the table in Section 3. Pivot is feet centre.
- Keep unused source canvases and backups in `art_src/`, not in `client/`, so they are never packed into the PCK.
- Fonts: pixel fonts with antialiasing disabled, imported as FontFile; verify license files are present beside the font (Silkscreen has `OFL.txt`).

---

## 10. Production Plan and Quality Gates (Phase 8)

Phase 8 replaces temporary gameplay art with production sprites. Earlier phases may use clearly labelled placeholders. **No placeholder is called production-ready.**

Recommended order:

1. **Style lock:** complete the Archer as the first full production hero (all animations plus showcase) on the final card and gameplay backgrounds. Review silhouette, outline, palette and pixel density against this guide and the reference image. Reuse the approved process for the other four heroes.
2. **Core gameplay set:** all five heroes, four bandit archetypes, the villager and the core VFX. Check every gameplay radius and telegraph against the real sprite sizes.
3. **Boss and environment:** Rusk, the Bandit Captain (largest single asset job), Mission 1 tiles, the royal castle throne room, parallax sets, props and hazards. Build the art around the level collision exported from Phase 6.
4. **UI and polish:** menu backgrounds, card frames, HUD icons, boss frame, results panel, particles and final VFX timing passes.
5. **Integration pass:** run every animation in the real mission and selection scenes; fix pivots, clipping, frame timing and readability issues.

Estimated frame workload (planning numbers, to be refined after the first hero):

| Set | Approx. unique frames |
| --- | ---: |
| Five heroes (including showcase) | 250–325 |
| Four regular/elite bandits | 110–160 |
| Rusk, the Bandit Captain (including throne intro and death) | 90–130 |
| Civilian set | 20–30 |
| Environment tiles, props, parallax | 120–200 assets/tiles |
| VFX sets | 25–35 effects, 4–10 frames each |
| UI icons, frames, backgrounds | 40–70 |

### Quality checklist before any asset is called complete

- [ ] One logical pixel density; no blur, no upscaling, no anti-aliased pixel art.
- [ ] Consistent pivot and cell size; loops don't pop; weapons don't clip unexpectedly.
- [ ] Silhouette reads in pure black at 100% size.
- [ ] Palette matches the hero/faction identity and this guide's ramps.
- [ ] Animation wind-up, active and recovery match the data timing.
- [ ] Every dangerous enemy/boss attack has an unmistakable telegraph pose and world marker.
- [ ] Effect colour and shape are readable over the busiest environment in the section.
- [ ] Foreground art does not hide feet, pickups, prompts or telegraphs.
- [ ] Asset names match data `animation` / `vfx` fields and the manifest.
- [ ] Previewed in the actual exported browser build, not only in the editor.

---

## 11. Art Status

- Style guide, palette, sprite sizes, animation requirements, VFX language and pipeline: **defined in this document**.
- **Project-wide binding art rule and drift check: recorded 2026-12-21. Applies to every phase.**
- Approved references: the Class Selection concept and the Hero and Bandit line-up image. They guide look and feel only and are not packed as game art.
- Bundled assets: Silkscreen and Alice fonts (SIL OFL 1.1; license files beside the fonts).
- **Phase 8 check (2026-12-22):** every production set below was checked against this document (cells, pivots, frame counts against data, alpha, wiring) and is wired into gameplay; no animation required by the data is missing. Details, tests and browser evidence: [PHASE_8_REPORT.md](PHASE_8_REPORT.md) and [ASSET_INVENTORY.md](ASSET_INVENTORY.md).
- Hero sprite sets, five heroes (first pass 2026-12-21; **Phase 8 verified 2026-12-22**): `client/assets/sprites/heroes/<hero>/`, wired into the solo Mission 1, Combat Arena, character select and main menu; **awaiting approval**. Phase 8 added the `showcase` loop (14–19 frames) for each hero. See 9.2.1–9.2.5 and 9.2.13.
- Bandit enemy sprite sets (first pass 2026-12-21; **Phase 8 verified**): `bandit_swordsman`, `bandit_archer`, `bandit_brute`, `bandit_commander` in `client/assets/sprites/enemies/<id>/`, wired into the solo Mission 1 and online play; awaiting approval. See 9.2.6–9.2.9.
- Civilian sprite sets, four roles (first pass 2026-12-21; **Phase 8 verified**): `client/assets/sprites/civilians/civilian_<role>/`, wired; awaiting approval. See 9.2.10.
- Rusk, the Bandit Captain (first pass 2026-12-22; **Phase 8 verified**): `client/assets/sprites/enemies/rusk/`, wired into the solo Mission 1 boss; the enraged phase now adds the `boss_enrage` aura sprite; awaiting approval. See 9.2.11 and 9.2.13.
- Mission 1 environment set (first pass 2026-12-22; **Phase 8 verified**): `client/assets/sprites/world/m1/`, wired; the 20 camp / brazier / torch / lantern fires now draw flame sprite loops; awaiting approval. See 9.2.12 and 9.2.13.
- Main menu scene art (first pass 2026-12-22; **Phase 8 verified**): `client/assets/sprites/ui/menu_sky.png`, `menu_backdrop.png`, `menu_clouds.png`, `menu_logo.png` and `menu_scene.json`; awaiting approval. Review sheet `docs/art/menu_scene_review.png`. Generator `art_src/ui/menu_scene.py`.
- **VFX sprite set (new 2026-12-22, Phase 8):** 37 effects + `vfx.json` in `client/assets/sprites/vfx/`, runtime `client/src/core/vfx_kit.gd`, wired into the solo Mission 1, Combat Arena, online FX layer, pickups and fires; **awaiting approval**. Review sheet `docs/art/phase8_vfx_overview.png`. See 9.2.13.
- Still procedural, not production art: the Combat Arena sparring room, loot containers, information overlays and telegraphs, UI frames, and the Phase 0/1 proof screens. No art exists for environmental hazards (no hazard mechanic in Mission 1), a royal castle throne room scene, or Rusk `intro_throne` / `enrage_transition` / `attack_wall_stun` clips. No audio assets exist. Full list: ASSET_INVENTORY.md section 8.
- The proof screen's navy/gold pixel UI is a tooling screen, not final game key art.
