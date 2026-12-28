# Aquarium Frame & RGB Lighting Research

Sources consulted (web research):
- lumen-led.com — "Planted Aquarium LED Light Spectrum: PAR, Kelvin & PPFD Guide"
- theaquariumcalculators.com — "Aquarium Lighting Guide: PAR, Spectrum & Photoperiod"
- darasphere.com — "Aquarium Light Spectrum: A Practical Planted-Tank Guide"
- 2hraquarist.com (spectrum tuning article, 403-blocked but indexed summary)

## Key findings

### Spectrum / channels
- Plants photosynthesize via **PAR (400–700 nm)** photons, not lumens. Target **10–30 PAR** low-tech,
  **30–80** medium, **80–150+** high-tech (with CO2), measured at substrate.
- Freshwater planted tanks: base white around **6500–7500K** mimics sunlight and renders greens well.
  Avoid actinic/super-blue-only spectrums in freshwater (that is a reef/SPS practice).
- Water column absorbs red first — premium fixtures carry a **disproportionately strong red channel**
  (deep red ~660 nm) so usable light reaches the substrate/carpet.
- Premium "aquarium grade" fixtures are **WRGB / RGB+W (or RGB+WW)** arrays: blue + red diodes drive
  pigment coloration (red plants, fish color), white channels drive PAR/plant growth, warm-white
  channel used for moonlight/night mode.
- Common real-world effect channels on consumer fixtures (Chihiros, Current USA, NICHE, ONF):
  daylight white ramp, blue "moonlight" night channel, sunset/sunrise ramp, RGB party modes,
  photoperiod timers (6–10 h max to prevent algae).

### Topology (fixture placement)
- Modern trend: slim single **LED bar / canopy extended horizontally over the tank top**, mounted on
  the frame or hanging arms, sealed **IP67+** for the humid zone.
- Extended top cover (canopy) doubles as light shield + humidity barrier; frame-integrated
  light bars keep the strip flush with the brace line.

## Prototype decisions (2 variants, identical tank footprint)
Tank envelope for both prototypes: 120 × 45 × 45 cm glass volume (classic 4-ft-ish format),
black powder-coated steel frame look, rimless glass.

1. **Proto A — "Reefline Bar"**: single continuous high-CRI RGBW-CCT strip in a slim extruded
   aluminum channel spanning the full tank length on top, mounted above the top brace, with
   diffuser lens. Light face cool-white 8000K primary with deep-red + blue accent emitters.
2. **Proto B — "Twin Halo"**: two parallel RGBIC addressable strips (front/back) on a raised
   bridge canopy with corner posts, indirect uplight wash + downward PAR rows.

Both prototypes share the exact same frame/tank dimensions so they can be compared 1:1.

## Chosen physical model (implemented in `scripts/aquarium_lights.gd`)

The rig abandons RGB party modes entirely and models real fixture behaviour:

### Channel model (day mode)
| Godot channel role | Real-fixture analogue | Model |
|---|---|---|
| `cool` (A/proto top bar) | main white array (Chihiros WRGB II "1", Current USA QUANTUM, AI Prime) | blackbody ≈7000 K (`KELVIN_MAIN`), dominant energy E=1.00 |
| `warmL/warmR` | warm-white / accent diodes for color rendering & red-plant pigment | blackbody ≈3000 K, E=0.30 each |
| proto-B wall channels | indirect uplight wash rows | neutral ≈5000 K low level, E=0.18 |
| `<P>_OMNI` underwater accents | submerged accent pucks | restrained deep blue `Color(0.22,0.38,1.0)`, E=0.10 |

All white colors come from a Planckian-locus (blackbody) fit — Tanner Helland
approximation — so channel hues are physically grounded, never HSV-cycled.

### Moonlight mode
Real fixtures offer a deep-blue night channel at roughly **1–5 % of day output**
(~15000–20000 K LED look). Implemented as `MOON_ENERGY = 0.045` of the day
master: white/warm channels fade out, the single deep-blue channel takes over,
with smooth per-frame crossfades (`_process` lerp ramps).

### Energy calibration → Godot
- PAR targets at substrate (10–30 low-tech, 30–80 medium) map to a
  deliberately **mid-low** Godot `light_energy`: `MASTER_ENERGY = 0.55` per
  channel OmniLight with range ~0.55 m — the look target is "natural, not overly
  bright", photoperiod realism over showroom brightness.
- Ratios white-dominant, warm accent small, moon a few percent — matching the
  WRGB channel tables above (deep red exists in real fixtures as ~660 nm; in
  our RGB-space renderer the warm-white 3000 K channel covers that role).

### Coupling (main light source)
Every frame the rig pushes its blended spectrum + level into: water surface
(`lamp_color`/`lamp_energy`/`lamp_pos` → Snell-refracted lamp path + reflection
tint in `shaders/water.gdshader`), sand caustics (`caustic_color`/
`caustic_strength`), volumetric fog emission, and the GLB emissive chip
materials (`MAT_led_cool/warm/opal`).