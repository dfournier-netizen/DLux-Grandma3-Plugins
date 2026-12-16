# DLux Positions -- active / inactive icon states (design agent prompt)

Updated: 2026-12-15 (Claude)

## Task
Rework the 107 existing DLux Positions icons into two state variants each (214 PNGs) for grandMA3 sequence executors and layout buttons. Each variant puts the existing artwork on a solid circle background:

- **_Off (inactive):** black circle. The sequence shows this when it's not running.
- **_On (active):** white circle. Cue 1 shows this when the sequence is running (Prefer Cue Appearance).

Use the same approach as the earlier MATrick layout icons, which had a dark circle at rest and a light circle when active.

## Inputs (attached)
- `DLuxPositions_IconBrief_20261214_102319.md`: the original brief (visual system, the meaning of each look, the file list).
- `PNG\`: the 107 current icons (256 x 256, transparent). Keep every look's drawing exactly as it is: the beam angles, lengths, fixture count, and the level and width badges.
- `build_icons.py`: the script that drew them. If you're working in code, extend it rather than redrawing by hand.

## Format
- PNG, 256 x 256 px, RGBA, sRGB. Anything outside the circle stays fully transparent.
- Circle: centred, diameter 248 px (a 4 px clear margin), solid fill, no gradient, no shadow.
- Scale and shift the existing artwork so that all of it fits inside the circle, including the truss, all 7 fixtures, the beam ends and both corner badges. The current badges sit in the square's corners, so move them inward onto the circle (bottom-left for width, bottom-right for level) and keep them in the same places in every icon.
- Every icon in the set uses the same scale and offset, so no look jumps when it switches state.

## Colours
**_Off (black circle `#000000`)**
- Keep the current palette: warm-white beams `#fff5dc`, grey truss and fixtures `#929da7`, dim `#55606b`, amber `#ffb438` for the Cal icons.
- Optional: a 3 px `#55606b` rim, so the black circle stays visible on the console's dark background.

**_On (white circle `#ffffff`)**
- Invert the contrast so the look reads on white. Beams become dark charcoal (about `#1a1d21`, with the same fade along the beam toward transparent), and the truss and fixtures become a darker grey (about `#55606b`).
- Cal icons: use a deeper amber (about `#c8780a`) for the beam and crosshair so they stand out on white.
- Badges: the lit segment is dark and the unlit segments are light grey, the reverse of _Off.
- Check that each _On icon reads as the same look as its _Off icon at 64 px.

## File names
For every file in the original list, make two files by adding `_Off` or `_On` before `.png`:
- `DP_Left_Mid.png` -> `DP_Left_Mid_Off.png`, `DP_Left_Mid_On.png`
- `DP_FanOut_High_Wide.png` -> `DP_FanOut_High_Wide_Off.png`, `DP_FanOut_High_Wide_On.png`
- `DP_Cal_PanL.png` -> `DP_Cal_PanL_Off.png`, `DP_Cal_PanL_On.png`

Names are case-sensitive and contain no spaces. The plugin finds the files by name. Do not change or replace the 107 originals, because the Position presets still use them.

## Deliver
- One folder `PNG_States\` holding all 214 PNGs.
- `_preview_states.png`: a contact sheet with each look's _Off and _On side by side, shown on the console's dark background (about `#1e1e1e`), plus a few icons at 64 px.
