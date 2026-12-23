extends RefCounted

## In-game actor sizing (Metal Slug-like proportions: small heroes and enemies
## against a big world). Menus, the lobby showcase stage and character cards
## keep their own scales; only the gameplay scenes use these values.
##
## Sprites are authored for a 1x cell (hero 96 x 96 cell, ~65 px tall at 1x).
## Gameplay used to draw them at 2x; at 1x a hero is about 18% of the 360 px
## viewport height, close to Metal Slug.

const SCALE := 1.0
## Visible heights (world px) used to place name plates, HP bars and FX.
const HERO_VISUAL_HEIGHT := 65.0 * SCALE
const CIVILIAN_VISUAL_HEIGHT := 60.0 * SCALE
## Procedural training dummies are drawn larger than their hurtbox so they
## read as man-sized targets next to the smaller actors (hurtbox unchanged).
const DUMMY_VISUAL_SCALE := 1.5
