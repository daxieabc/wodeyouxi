# Notices

**Hugo Duprez.** `src/core/sim.js` and the effects that say so at the top of their file adapt Sprite Fusion's
open-source pixel art VFX (https://www.spritefusion.com/pixel-art-vfx), Copyright (c) 2026 Hugo Duprez, MIT License.

**Hollow Crown.** `src/core/act.js` adapts how Hollow Crown plays its skills (poses on 12 fps steps, hit-stops, the springy
straw target), from
https://github.com/rehan-remade/hollow-crown, Copyright (c) 2026 rehan-remade, MIT License.

**Patch Pixel.** The font in `gallery/fonts` is Patch's own and is not covered by this repository's MIT license. See
`gallery/fonts/NOTICE.md`.

## AnimalExpedition export

Pinned PixelFX commit: `a84159688af3ca37a4be05a0d422b94451b2e24e`. The effect renderer and selected effects retain their MIT attribution above. No gallery font or stock actor art is exported.

Original animal-specific payload silhouettes, status signs, support contours and top-down regions are authored in `tools/pixelfx/animal_combat_pixels.mjs`. Adaptations in `export_animal_combat.mjs` omit additive lights, scars and blood-like drips, remove water stage/reflections, shorten contact timing and reproject healing ground to top-down. Palette and animation ownership are independent of gameplay.
