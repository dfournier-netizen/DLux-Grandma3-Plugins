# DLux Positions -- icon brief for the design agent

Updated: 2026-12-14 (Claude)

## What these are
Small square icons shown on grandMA3 preset pool tiles (Position pool). Each icon shows one moving-light "look": a row of fixtures on a truss and the direction their beams point. The preset name is printed on the tile by the console, so the icon must read at a glance without text.

## Format
- PNG, 256 x 256 px, transparent background, sRGB.
- File names exactly as listed below (case-sensitive, no spaces). The plugin matches files by name.
- Deliver all files in one folder.

## Visual system (keep it identical across every icon)
- **View:** from the audience (house) looking at the stage. "Left" and "Right" are HOUSE left / right (left side of the image = house left).
- **Fixtures:** 7 small identical fixture heads evenly spaced along a horizontal truss bar near the top of the icon (centre unit is the middle one).
- **Beams:** a simple tapered beam (narrow at the fixture, wider at the end) from each head. Pan = the beam's left/right angle. Tilt = how far the beam reaches toward the viewer, shown by beam LENGTH: High = long, Mid = medium, Low = short (consistent lengths across all icons).
- **Level badge (High / Mid / Low):** a small three-segment vertical bar in the bottom-right corner with the matching segment lit (top = High, middle = Mid, bottom = Low). For tilt-shape looks (Ramp, V, A, Zipper, Sunburst, Chevron) the badge shows where the CENTRE of the tilt range sits.
- **Width badge (Narrow / Wide):** in the bottom-left corner, two short angled lines -- close together for Narrow, spread apart for Wide. Only on files that have _Narrow or _Wide in the name.
- **Calibration icons (DP_Cal_*):** a single fixture with one beam, plus a crosshair/target mark to show "reference point". Pan Cal icons show the beam angle; Tilt Cal icons show the beam length (5 steps Low ... High).
- **Colour:** one beam colour for all looks (light warm white on a mid-grey truss) so they read on the console's dark pool background; calibration icons use an accent colour (amber) to stand apart.
- Flat, clean, no text, no gradients beyond the beam fade, no drop shadows.

## Spread amounts to suggest (not literal)
- Left/Right about 30 deg off straight; Far Left/Far Right about 45 deg.
- Narrow fans span about +/-30 deg across the row; Wide fans about +/-45 deg; Invert Fan crosses hard (about 45 deg the "wrong" way).

## File list (107 files: 10 calibration + 97 looks)
In pool order. Name -> what it shows.

| File | Shows |
|---|---|
| `DP_Cal_PanFarL.png` | Pan calibration: Far House Left |
| `DP_Cal_PanL.png` | Pan calibration: House Left |
| `DP_Cal_PanCtr.png` | Pan calibration: Centre |
| `DP_Cal_PanR.png` | Pan calibration: House Right |
| `DP_Cal_PanFarR.png` | Pan calibration: Far House Right |
| `DP_Cal_TiltLow.png` | Tilt calibration: Low |
| `DP_Cal_TiltLowMid.png` | Tilt calibration: Low-Mid |
| `DP_Cal_TiltMid.png` | Tilt calibration: Mid |
| `DP_Cal_TiltMidHigh.png` | Tilt calibration: Mid-High |
| `DP_Cal_TiltHigh.png` | Tilt calibration: High |
| `DP_Left_High.png` | Left, High -- All beams parallel, pointing house left |
| `DP_Left_Mid.png` | Left, Mid -- All beams parallel, pointing house left |
| `DP_Left_Low.png` | Left, Low -- All beams parallel, pointing house left |
| `DP_Right_High.png` | Right, High -- All beams parallel, pointing house right |
| `DP_Right_Mid.png` | Right, Mid -- All beams parallel, pointing house right |
| `DP_Right_Low.png` | Right, Low -- All beams parallel, pointing house right |
| `DP_Ctr_High.png` | Ctr, High -- All beams parallel, pointing straight out (centre) |
| `DP_Ctr_Mid.png` | Ctr, Mid -- All beams parallel, pointing straight out (centre) |
| `DP_Ctr_Low.png` | Ctr, Low -- All beams parallel, pointing straight out (centre) |
| `DP_FarL_High.png` | Far Left, High -- All beams parallel, pointing far house left (steeper than Left) |
| `DP_FarL_Mid.png` | Far Left, Mid -- All beams parallel, pointing far house left (steeper than Left) |
| `DP_FarL_Low.png` | Far Left, Low -- All beams parallel, pointing far house left (steeper than Left) |
| `DP_FarR_High.png` | Far Right, High -- All beams parallel, pointing far house right (steeper than Right) |
| `DP_FarR_Mid.png` | Far Right, Mid -- All beams parallel, pointing far house right (steeper than Right) |
| `DP_FarR_Low.png` | Far Right, Low -- All beams parallel, pointing far house right (steeper than Right) |
| `DP_Split_High.png` | Split, High -- House-left half points house left, house-right half points house right, centre unit straight |
| `DP_Split_Mid.png` | Split, Mid -- House-left half points house left, house-right half points house right, centre unit straight |
| `DP_Split_Low.png` | Split, Low -- House-left half points house left, house-right half points house right, centre unit straight |
| `DP_OddEvenSplit_High.png` | Odd/Even Split, High -- Alternating beams: one left, next right, repeating |
| `DP_OddEvenSplit_Mid.png` | Odd/Even Split, Mid -- Alternating beams: one left, next right, repeating |
| `DP_OddEvenSplit_Low.png` | Odd/Even Split, Low -- Alternating beams: one left, next right, repeating |
| `DP_FanOut_High_Narrow.png` | Fan Out, High, Narrow -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanOut_High_Wide.png` | Fan Out, High, Wide -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanOut_Mid_Narrow.png` | Fan Out, Mid, Narrow -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanOut_Mid_Wide.png` | Fan Out, Mid, Wide -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanOut_Low_Narrow.png` | Fan Out, Low, Narrow -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanOut_Low_Wide.png` | Fan Out, Low, Wide -- Beams fan outward from the centre: outer units point away from centre, centre straight |
| `DP_FanIn_High.png` | Fan In, High -- Beams converge toward the centre (outer units point inward, beams cross near the centre) |
| `DP_FanIn_Mid.png` | Fan In, Mid -- Beams converge toward the centre (outer units point inward, beams cross near the centre) |
| `DP_FanIn_Low.png` | Fan In, Low -- Beams converge toward the centre (outer units point inward, beams cross near the centre) |
| `DP_InvertFan_High.png` | Invert Fan, High -- Extreme inward fan: outer units point hard across to the opposite side, beams cross steeply |
| `DP_InvertFan_Mid.png` | Invert Fan, Mid -- Extreme inward fan: outer units point hard across to the opposite side, beams cross steeply |
| `DP_InvertFan_Low.png` | Invert Fan, Low -- Extreme inward fan: outer units point hard across to the opposite side, beams cross steeply |
| `DP_MirrorFan_High_Narrow.png` | Mirror Fan, High, Narrow -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_MirrorFan_High_Wide.png` | Mirror Fan, High, Wide -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_MirrorFan_Mid_Narrow.png` | Mirror Fan, Mid, Narrow -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_MirrorFan_Mid_Wide.png` | Mirror Fan, Mid, Wide -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_MirrorFan_Low_Narrow.png` | Mirror Fan, Low, Narrow -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_MirrorFan_Low_Wide.png` | Mirror Fan, Low, Wide -- Butterfly: each half is its own fan, mirrored about the centre line |
| `DP_Scissor_High_Narrow.png` | Scissor, High, Narrow -- Opposed halves: one half fans out while the other half fans in |
| `DP_Scissor_High_Wide.png` | Scissor, High, Wide -- Opposed halves: one half fans out while the other half fans in |
| `DP_Scissor_Mid_Narrow.png` | Scissor, Mid, Narrow -- Opposed halves: one half fans out while the other half fans in |
| `DP_Scissor_Mid_Wide.png` | Scissor, Mid, Wide -- Opposed halves: one half fans out while the other half fans in |
| `DP_Scissor_Low_Narrow.png` | Scissor, Low, Narrow -- Opposed halves: one half fans out while the other half fans in |
| `DP_Scissor_Low_Wide.png` | Scissor, Low, Wide -- Opposed halves: one half fans out while the other half fans in |
| `DP_Cross_High.png` | Cross, High -- House-left half points house right, house-right half points house left; centre unit straight |
| `DP_Cross_Mid.png` | Cross, Mid -- House-left half points house right, house-right half points house left; centre unit straight |
| `DP_Cross_Low.png` | Cross, Low -- House-left half points house right, house-right half points house left; centre unit straight |
| `DP_Xs_High.png` | X's, High -- Neighbouring pairs cross each other (beam 1 and 2 form an X, 3 and 4 form an X ...) |
| `DP_Xs_Mid.png` | X's, Mid -- Neighbouring pairs cross each other (beam 1 and 2 form an X, 3 and 4 form an X ...) |
| `DP_Xs_Low.png` | X's, Low -- Neighbouring pairs cross each other (beam 1 and 2 form an X, 3 and 4 form an X ...) |
| `DP_InvXs_High.png` | Inverted X's, High -- Neighbouring pairs point away from each other (V shapes) |
| `DP_InvXs_Mid.png` | Inverted X's, Mid -- Neighbouring pairs point away from each other (V shapes) |
| `DP_InvXs_Low.png` | Inverted X's, Low -- Neighbouring pairs point away from each other (V shapes) |
| `DP_RampLR_High_Narrow.png` | Ramp L-R, High, Narrow -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampLR_High_Wide.png` | Ramp L-R, High, Wide -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampLR_Mid_Narrow.png` | Ramp L-R, Mid, Narrow -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampLR_Mid_Wide.png` | Ramp L-R, Mid, Wide -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampLR_Low_Narrow.png` | Ramp L-R, Low, Narrow -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampLR_Low_Wide.png` | Ramp L-R, Low, Wide -- Tilt staircase: house-left end lowest, rising to the house-right end |
| `DP_RampRL_High_Narrow.png` | Ramp R-L, High, Narrow -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_RampRL_High_Wide.png` | Ramp R-L, High, Wide -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_RampRL_Mid_Narrow.png` | Ramp R-L, Mid, Narrow -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_RampRL_Mid_Wide.png` | Ramp R-L, Mid, Wide -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_RampRL_Low_Narrow.png` | Ramp R-L, Low, Narrow -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_RampRL_Low_Wide.png` | Ramp R-L, Low, Wide -- Tilt staircase: house-right end lowest, rising to the house-left end |
| `DP_V_High_Narrow.png` | V, High, Narrow -- Tilt V: ends high, centre low |
| `DP_V_High_Wide.png` | V, High, Wide -- Tilt V: ends high, centre low |
| `DP_V_Mid_Narrow.png` | V, Mid, Narrow -- Tilt V: ends high, centre low |
| `DP_V_Mid_Wide.png` | V, Mid, Wide -- Tilt V: ends high, centre low |
| `DP_V_Low_Narrow.png` | V, Low, Narrow -- Tilt V: ends high, centre low |
| `DP_V_Low_Wide.png` | V, Low, Wide -- Tilt V: ends high, centre low |
| `DP_A_High_Narrow.png` | A, High, Narrow -- Tilt A: ends low, centre high |
| `DP_A_High_Wide.png` | A, High, Wide -- Tilt A: ends low, centre high |
| `DP_A_Mid_Narrow.png` | A, Mid, Narrow -- Tilt A: ends low, centre high |
| `DP_A_Mid_Wide.png` | A, Mid, Wide -- Tilt A: ends low, centre high |
| `DP_A_Low_Narrow.png` | A, Low, Narrow -- Tilt A: ends low, centre high |
| `DP_A_Low_Wide.png` | A, Low, Wide -- Tilt A: ends low, centre high |
| `DP_Zipper_High_Narrow.png` | Zipper, High, Narrow -- Alternating tilt: odd units high, even units low |
| `DP_Zipper_High_Wide.png` | Zipper, High, Wide -- Alternating tilt: odd units high, even units low |
| `DP_Zipper_Mid_Narrow.png` | Zipper, Mid, Narrow -- Alternating tilt: odd units high, even units low |
| `DP_Zipper_Mid_Wide.png` | Zipper, Mid, Wide -- Alternating tilt: odd units high, even units low |
| `DP_Zipper_Low_Narrow.png` | Zipper, Low, Narrow -- Alternating tilt: odd units high, even units low |
| `DP_Zipper_Low_Wide.png` | Zipper, Low, Wide -- Alternating tilt: odd units high, even units low |
| `DP_Sunburst_High_Narrow.png` | Sunburst, High, Narrow -- Fan out combined with a tilt V: radiating burst |
| `DP_Sunburst_High_Wide.png` | Sunburst, High, Wide -- Fan out combined with a tilt V: radiating burst |
| `DP_Sunburst_Mid_Narrow.png` | Sunburst, Mid, Narrow -- Fan out combined with a tilt V: radiating burst |
| `DP_Sunburst_Mid_Wide.png` | Sunburst, Mid, Wide -- Fan out combined with a tilt V: radiating burst |
| `DP_Sunburst_Low_Narrow.png` | Sunburst, Low, Narrow -- Fan out combined with a tilt V: radiating burst |
| `DP_Sunburst_Low_Wide.png` | Sunburst, Low, Wide -- Fan out combined with a tilt V: radiating burst |
| `DP_Chevron_High_Narrow.png` | Chevron, High, Narrow -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Chevron_High_Wide.png` | Chevron, High, Wide -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Chevron_Mid_Narrow.png` | Chevron, Mid, Narrow -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Chevron_Mid_Wide.png` | Chevron, Mid, Wide -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Chevron_Low_Narrow.png` | Chevron, Low, Narrow -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Chevron_Low_Wide.png` | Chevron, Low, Wide -- Fan out combined with a tilt ramp: arrowhead / chevron |
| `DP_Home.png` | Home -- all fixtures at their home/default position (neutral, no spread) |
