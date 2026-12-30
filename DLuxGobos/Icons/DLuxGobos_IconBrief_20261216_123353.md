# DLux Gobos: icon brief for the design agent

Updated: 2026-12-16 (Claude)

## What these are
These are small square icons for grandMA3 preset pool tiles and layout buttons, made by the DLux Gobos plugin.

- Gobo and prism slot presets already get the fixture's own gobo picture.
- **Row labels:** the plugin's layout also puts one label tile at the start of each row (Gobo 1, Gobo 2, Animation, Prism, Gobo Rotate, Prism Rotate, Focus). Those tiles use the 7 `DG_Row_*` icons below.
- These icons cover the presets that have no picture of their own: **Open** (also used for **Prism Out**), **Prism In**, **wheel spin**, **gobo rotate**, **prism rotate** and **focus**.
- The console prints the preset name on the tile, so each icon has to read at a glance without any text.

## Format
- PNG, 256 x 256 px, RGBA, sRGB, transparent background.
- Use the file names exactly as listed below. They are case-sensitive with no spaces, because the plugin finds the files by name.
- Deliver all 67 files in one folder named `DLuxGobos`. The console path is `gma3_library/media/images/DLuxGobos/`.

## Active / inactive states (all icons except the 7 row labels)
The layout buttons show an **inactive** icon on the sequence and an **active** icon on its cue. This is the same scheme as the DLux Positions state icons (MATrick-style circles). So every icon in the file list except `DG_Row_*` comes in two files: add `_Off` or `_On` before `.png`. For example, `DG_Open.png` becomes `DG_Open_Off.png` and `DG_Open_On.png`.

- **Circle:** centred, 248 px diameter (a 4 px clear margin), solid fill, no gradient, no shadow. Everything outside the circle stays fully transparent.
- **Artwork:** scale and shift it so that all of it, badges included, sits inside the circle. Use the same scale and offset in every icon, so nothing jumps when a button switches state.
- **_Off (inactive):** a black `#000000` circle with the palette below. An optional 3 px `#55606b` rim keeps the circle visible on the dark background.
- **_On (active):** a white `#ffffff` circle with the contrast inverted:
  - light/beam becomes dark charcoal `#1a1d21`;
  - hardware becomes darker grey `#55606b`;
  - the amber arrows and ticks become a deeper amber, about `#c8780a`.
- **Check:** at 64 px, each _On icon must read as the same thing as its _Off twin.
- **Row labels** (`DG_Row_*`) are not buttons. They get **no** circle and **no** _Off / _On versions: one transparent file each, as described in family 7.

## Visual system (keep it identical across every icon)
- **Style:** flat and clean, with no text, no drop shadows, and no gradients beyond a soft beam or edge fade. It must stay readable at 64 px on the console's dark pool background.
- **Palette** (the same as DLux Positions, so the two sets sit together):

  | Role | Colour |
  |---|---|
  | Light and beam | warm white `#fff5dc` |
  | Hardware (wheel, lens, blades, prism) | grey `#929da7` |
  | Dim / secondary parts | `#55606b` |
  | Motion arrows and speed marks | amber `#ffb438` |

- **Base shape:** a beam spot, meaning a circle of light seen face-on (looking into the beam), centred, about 70 % of the icon width. Every family builds on this circle so the whole set reads as one system.
- **Direction:** a curved arrow running around the subject. **CW** runs clockwise as you look at the icon, and **CCW** is its exact mirror image. Use the same arrow size and position in every rate icon.
- **Speed:** shown by the number of amber "motion ticks" trailing the arrowhead.

  | Speed | Ticks |
  |---|---|
  | Slow | 1 |
  | Med | 2 |
  | Fast | 3 |

  Use the same tick size, spacing and position in every icon.
- **Stop:** the subject without an arrow, plus a small amber pause mark (two short vertical bars) in the bottom-right corner.
- **Gobo 1 / Gobo 2 badge** (focus icons only): one or two small dots in the bottom-left corner.

## The families
1. **Open / Prism Out**: a clean, hard-edged full circle of warm-white light. Nothing in it: no gobo pattern, no prism.
2. **Prism In**: the light circle split into 3 overlapping copies, offset in a triangle like a 3-facet prism image, with a small grey prism (triangle) outline at the centre. It's used when a prism slot has no picture of its own.
3. **Wheel spin** (the whole gobo wheel scrolls): a grey wheel disc with 5 or 6 small round gobo apertures around its edge. One aperture sits at the top and is lit warm-white; the others are dim. The curved arrow follows the wheel's rim.
4. **Gobo rotate** (one gobo turning in place): the light circle with a simple asymmetric gobo pattern cut out of it, for example three curved blades or a broken ring, so the rotation is obvious. The curved arrow hugs the outside of the circle.
5. **Prism rotate**: the Prism In image (3 offset circles and the prism triangle) with the curved arrow around it.
6. **Focus**: the subject is drawn either **sharp** (crisp, hard edge) or **soft** (the edge feathered to about 15 % of the radius). Keep the sharp and soft versions of each pair identical apart from the edge.

   | Focus target | Subject | Badge |
   |---|---|---|
   | Open | the plain open circle | none |
   | G1 | the circle with a simple gobo pattern (the same pattern as family 4) | one dot |
   | G2 | the same as G1 | two dots |
   | Shutter | the light circle cut by 4 framing-shutter blades into a slightly rotated square, with the blades drawn in grey | none |

7. **Row labels** (`DG_Row_*`): these mark a category rather than a single state.
   - Draw them in the **dim/secondary grey** `#55606b` with warm-white accents. Leave out the amber arrows and ticks, so they read as headings next to the bright buttons.
   - Show the category's symbol, larger and simpler than in the state icons:

   | File | Shows |
   |---|---|
   | `DG_Row_Gobo1.png` | the wheel disc from family 3 (no arrow) with one dot |
   | `DG_Row_Gobo2.png` | the same wheel disc with two dots |
   | `DG_Row_Anim.png` | a wheel disc drawn as a solid, finely etched disc (animation wheel), no apertures |
   | `DG_Row_Prism.png` | the prism triangle with 3 offset circles behind it |
   | `DG_Row_GoboRot.png` | the gobo-pattern circle from family 4 with a short, thin curved double arrow (both directions) |
   | `DG_Row_PrismRot.png` | the prism image with a short, thin curved double arrow |
   | `DG_Row_Focus.png` | a lens shape (two convex arcs) with a beam narrowing to a point |

## File list (67 files: 30 icons x _Off / _On, plus 7 row labels)

The names below are the base names. Every name except the `DG_Row_*` files is delivered as `<name>_Off.png` and `<name>_On.png`.

| File | Used for | Shows |
|---|---|---|
| `DG_Open.png` | G1 / G2 / Anim Open, P1 / P2 Out | Family 1 |
| `DG_PrismIn.png` | P1 / P2 In (no fixture image) | Family 2 |
| `DG_Spin_CW_Slow.png` | G1 / G2 Spin CW Slow | Family 3, CW, 1 tick |
| `DG_Spin_CW_Med.png` | G1 / G2 Spin CW Med | Family 3, CW, 2 ticks |
| `DG_Spin_CW_Fast.png` | G1 / G2 Spin CW Fast | Family 3, CW, 3 ticks |
| `DG_Spin_CCW_Slow.png` | G1 / G2 Spin CCW Slow | Family 3, CCW, 1 tick |
| `DG_Spin_CCW_Med.png` | G1 / G2 Spin CCW Med | Family 3, CCW, 2 ticks |
| `DG_Spin_CCW_Fast.png` | G1 / G2 Spin CCW Fast | Family 3, CCW, 3 ticks |
| `DG_GoboRot_CW_Slow.png` | G1 / G2 Rot CW Slow | Family 4, CW, 1 tick |
| `DG_GoboRot_CW_Med.png` | G1 / G2 Rot CW Med | Family 4, CW, 2 ticks |
| `DG_GoboRot_CW_Fast.png` | G1 / G2 Rot CW Fast | Family 4, CW, 3 ticks |
| `DG_GoboRot_CCW_Slow.png` | G1 / G2 Rot CCW Slow | Family 4, CCW, 1 tick |
| `DG_GoboRot_CCW_Med.png` | G1 / G2 Rot CCW Med | Family 4, CCW, 2 ticks |
| `DG_GoboRot_CCW_Fast.png` | G1 / G2 Rot CCW Fast | Family 4, CCW, 3 ticks |
| `DG_GoboRot_Stop.png` | G1 / G2 Rot Stop | Family 4, no arrow, pause mark |
| `DG_PrismRot_CW_Slow.png` | P1 / P2 Rot CW Slow | Family 5, CW, 1 tick |
| `DG_PrismRot_CW_Med.png` | P1 / P2 Rot CW Med | Family 5, CW, 2 ticks |
| `DG_PrismRot_CW_Fast.png` | P1 / P2 Rot CW Fast | Family 5, CW, 3 ticks |
| `DG_PrismRot_CCW_Slow.png` | P1 / P2 Rot CCW Slow | Family 5, CCW, 1 tick |
| `DG_PrismRot_CCW_Med.png` | P1 / P2 Rot CCW Med | Family 5, CCW, 2 ticks |
| `DG_PrismRot_CCW_Fast.png` | P1 / P2 Rot CCW Fast | Family 5, CCW, 3 ticks |
| `DG_PrismRot_Stop.png` | P1 / P2 Rot Stop | Family 5, no arrow, pause mark |
| `DG_Focus_Open_Sharp.png` | Focus Open Sharp | Family 6, open circle, sharp |
| `DG_Focus_Open_Soft.png` | Focus Open Soft | Family 6, open circle, soft |
| `DG_Focus_G1_Sharp.png` | Focus G1 Sharp | Family 6, gobo pattern, sharp, 1 dot |
| `DG_Focus_G1_Soft.png` | Focus G1 Soft | Family 6, gobo pattern, soft, 1 dot |
| `DG_Focus_G2_Sharp.png` | Focus G2 Sharp | Family 6, gobo pattern, sharp, 2 dots |
| `DG_Focus_G2_Soft.png` | Focus G2 Soft | Family 6, gobo pattern, soft, 2 dots |
| `DG_Focus_Shutter_Sharp.png` | Focus Shutter Sharp | Family 6, shutter square, sharp |
| `DG_Focus_Shutter_Soft.png` | Focus Shutter Soft | Family 6, shutter square, soft |
| `DG_Row_Gobo1.png` | Layout row label: Gobo 1 | Family 7 |
| `DG_Row_Gobo2.png` | Layout row label: Gobo 2 | Family 7 |
| `DG_Row_Anim.png` | Layout row label: Animation wheel | Family 7 |
| `DG_Row_Prism.png` | Layout row label: Prism | Family 7 |
| `DG_Row_GoboRot.png` | Layout row label: Gobo Rotate | Family 7 |
| `DG_Row_PrismRot.png` | Layout row label: Prism Rotate | Family 7 |
| `DG_Row_Focus.png` | Layout row label: Focus | Family 7 |

## Checks before delivery
- View all 67 icons side by side at 64 px on a near-black background (`#1a1d21`). Make sure:
  - CW and CCW are told apart instantly;
  - Slow, Med and Fast are told apart by the ticks alone;
  - sharp and soft are clearly different.
- In every CCW file, the icon must be the exact mirror of its CW twin.
- Check that the 7 row labels clearly read as headings and not as buttons when placed next to the state icons.
- Make sure nothing touches the edge of the canvas: leave at least 8 px clear on every side.
- If you work in code (for example Python with Pillow or cairo), deliver the script alongside the PNGs so the set can be regenerated.
