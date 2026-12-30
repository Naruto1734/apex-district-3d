# Apex District 3D — gameplay test prototype

Engine: **Godot 4.x (GDScript)**. One small test arena that proves the core loop:
drive → hit a speed trap → drift for cash → drive to the garage → buy/upgrade.

Current build: **Alpha 2.6** (shown on the HUD, in the lobby and in the pause menu).

## Install the APK on a phone

Download `builds/apex-district-3d.apk` from this repo and open it on an Android
phone (arm64). Allow installs from your browser or file manager if Android asks.
This is a **release** build signed with the standard Android debug key, so it is
for testing only. Package name: `com.apexdistrict.prototype`.

A GitHub Actions workflow (`.github/workflows/android-build.yml`) rebuilds the
APK on every push and uploads it as an artifact. Run it by hand from the
**Actions** tab when you want a fresh APK: it is then downloaded and copied to
`builds/`.

## Install the IPA on an iPhone

The IPA needs **iOS 15.0 or newer** (iPhone 6s and later). It is built as a release
build with the Compatibility renderer, because Godot's Metal renderer needs iOS 16.

Download `builds/apex-district-3d.ipa` from this repo. This file is **unsigned**,
so an iPhone will not install it when you tap it. Sign it with your own Apple ID
first, for example with Sideloadly, AltStore or Xcode (free Apple ID is enough):
open the tool, add your Apple ID, drop the IPA in, pick your device, start.
A free Apple ID build stops working after 7 days; repeat the signing to play again.

Workflow `.github/workflows/ios-build.yml` builds the IPA on a macOS runner and
uploads it as an artifact. It needs no Apple account because it turns signing off.
To install it on your own phone you still sign it yourself, as above. A build that
installs without signing needs a paid Apple Developer account ($99 / year).

## Run it in the editor

1. Install Godot 4.3 or newer (standard build, no C# needed).
2. Open this folder as a project (`project.godot`), press **F5**.
3. For phone testing from the editor: **Project → Export → Android**.
   The iOS preset needs a Mac with Xcode, plus your Apple Team ID in
   **Project → Export → iOS → App Store Team ID**.

## Controls

| Action | Touch | Keyboard |
|---|---|---|
| Steer left / right | LEFT / RIGHT pads | A / D or arrows |
| Throttle | GAS pad | W or Up |
| Brake / reverse | BRAKE pad | S or Down |
| Handbrake (drift) | DRIFT pad | Space |
| Garage menu | GARAGE button or the green pad | G |
| Reset car | RESET CAR button (driving or pause menu) | R |
| Pause menu | PAUSE button | P or Esc |

The touch pads scale with the screen and keep a clear gap between BRAKE and GAS.
A held pad gets a brighter ring, so a missed touch is easy to see.

The game opens on the **start lobby**. Use **START** to play the selected mode,
**MODES** to pick Free Roam, Speed Run or Drift Attack, **OPTIONS** for audio and
graphics, or **QUIT GAME** to close. The Pause menu has a **LOBBY / MAIN MENU**
button to come back to the lobby during a drive.

## The world (2 km × 2 km)

The map is 2000 m × 2000 m (from −1000 to +1000 on X and Z), with a low wall
round the edge. It has four clear areas:

- **City core** (centre): the rounded road loop, the Speed Trap and Drift Zone,
  the Garage pad and **72 city buildings** with colliders.
- **Speed Trap** (loop right straight, blue gate posts): pass the first gate,
  then the top speed between the gates pays cash — $500 at 65 km/h, $1,000 at
  90 km/h, $1,500 at 110 km/h.
- **Drift Zone** (loop top-right corner, orange patch): slide with throttle or
  handbrake to build points. Leaving the zone converts points to cash (2 × points).
- **Garage / Shop** (green pad in the middle of the loop): opens the buy menu.
- **Stunt Arena** (east of the loop, orange markers): open pad with three flush
  ramps and crates. No walls, so you can enter and leave from any side.
- **Highway** (north, at z = −320): a straight 4-lane road almost 1.9 km long,
  with double yellow centre lines, lane dashes and kerbs. The **north avenue**
  (x = +19) joins it to the loop.
- **Drift Park** (south, at z = +650): a large open paved field with two painted
  drift rings and edge markers. The **south avenue** (x = −19) joins it to the loop.
- **NPC traffic**: AI cars drive on lanes round the city loop (both ways), along
  the highway, on both avenues and round the drift park ring. They slow and stop
  for the player or other cars, have collision, and spawn on a lane near the
  player and despawn when far away. Their number follows the graphics preset.
- **Coins**: 27 gold coins — on the loop, in the arena, in the city, on the
  highway and in the drift park. Each one pays $25 and comes back after
  6 seconds, so there is always something to collect.

## Pause menu, options and codes

The PAUSE button (or P / Esc) stops the game with `get_tree().paused = true`, while
the menus stay live. Resume, Reset Car and Options are in that menu.

**Options** has three parts:

- **Music**: on/off and a volume slider. The game music is made in code (a short
  pad loop), so the project still has no audio file.
- **Graphics**: four presets that apply at once and save to `user://settings.json`:

| Preset | Render scale | MSAA (desktop) | Shadows | View (far) | Fog | Drift smoke | NPC cars |
|---|---|---|---|---|---|---|---|
| LOW | 0.65 | off | off | 240 m | tight | 4 puffs | 2 |
| MID (default) | 0.80 | off | soft, 50 m | 340 m | medium | 10 puffs | 4 |
| HIGH | 1.0 | 2x | 100 m | 600 m | light | 20 puffs | 7 |
| ULTRA | 1.0 | 4x | 170 m | 1150 m | very light | 28 puffs | 10 |

Phones always run MSAA off. On a phone the game also picks a safe starting
preset (LOW on weak or low-memory phones such as iPhone 7, MID on other
phones), caps the frame rate at 60 FPS and lowers the 3D resolution when the
frame rate drops below 50 FPS.

- **Codes**: a text field for player codes. Each code can be used once.

Settings and claimed codes save to `user://settings.json`.

Player codes: `APEX2026` (+$2,500), `DRIFTKING` (+$5,000), `GOLDENRUN` (+$1,000)
and `TUNER10` (+$10,000).

There is also a separate **developer code** field. The exact code unlocks a
Developer panel with test tools: add $10,000 test cash, unlock all 8 cars, max
upgrades, debug info (frame rate and car position) and reset save data.

## Quests

One quest shows under the cash counter and the list repeats forever. Each one
pays a bonus when it is done:

| Quest | Reward |
|---|---|
| Collect 5 coins | $250 |
| Score 120 drift points | $400 |
| Collect 12 coins | $600 |
| Hit 110 km/h in the speed trap | $800 |
| Score 300 drift points | $900 |
| Collect 20 coins | $1,200 |

## Driving feel

GAS moves the car and BRAKE stops it: a full stop takes under a second from
70 km/h, and the car parks itself when you let go. Hold BRAKE for a moment on a
stopped car to go into reverse.

Cash starts at $2,000. Seven real-name cars in the style of a Forza Horizon roster, each with its own
handling, shape, livery wrap and engine sound:

| Car | Price | Drive | Feel |
|---|---|---|---|
| 2023 Nissan Z Performance | free | AWD | planted starter |
| 1997 Mazda RX-7 Type RS | $4,000 | RWD | light drift coupe |
| 2024 Ford Mustang Dark Horse | $6,000 | RWD | long muscle car |
| 2022 Subaru WRX STI | $8,500 | AWD | rally grip |
| 2020 Toyota GR Supra 3.0 | $12,000 | RWD | fast street tuner |
| 2023 Porsche 911 Turbo S | $20,000 | AWD | top speed |
| 1986 Toyota Sprinter Trueno | $30,000 | RWD | drift legend |

Upgrades: Engine Boost (top speed + accel) and Drift Tires (turn-in and grip),
3 levels each. 3 paint colours. Cash, owned cars, upgrade levels and paint save
to `user://apex_save.json` (Windows: `%APPDATA%\Godot\app_userdata\Apex District 3D`).

## Where things live

| File | Job |
|---|---|
| `scenes/Main.tscn` | Empty root with `scripts/Game.gd`. Nothing else is a scene. |
| `scripts/Game.gd` | Builds world, car, camera, HUD, coins and quests. Wires them all together. |
| `scripts/Car.gd` | Arcade car: forces, grip/slide, steering, wheelspin, smoke, camera-relevant speed. |
| `scripts/Controls.gd` | Autoload. Merges touch pads + keyboard into one input state. |
| `scripts/GameState.gd` | Autoload. Cars, cash, upgrades, paint, save/load. Tuning numbers live here. |
| `scripts/World.gd` | 2 km map: ground, roads, highway, avenues, drift park, 72 buildings, stunt arena, coins and lanes. |
| `scripts/Traffic.gd` | NPC traffic: fixed pool of cars on lane loops, spawn near / despawn far, stop for obstacles. |
| `scripts/Coin.gd` | One coin pickup: cash, spin, respawn. |
| `scripts/CoinField.gd` | Places every coin and pays for them. |
| `scripts/Quests.gd` | Coin and drift quest list, rewards and progress. |
| `scripts/SpeedTrap.gd` | Two gates, top speed, cash tiers. |
| `scripts/DriftZone.gd` | Slip-based points, cash on exit. |
| `scripts/GaragePad.gd` | Trigger pad that opens the garage. |
| `scripts/HUD.gd` | Speed/cash/status, Pause/Reset/Garage buttons, buy & upgrade panel. |
| `scripts/TouchControls.gd` | Multi-touch steering/gas/brake/drift pads, drawn in code. |
| `scripts/CameraRig.gd` | Chase camera that pulls back with speed. |
| `scripts/PauseMenu.gd` | Pause, options, player codes and the Developer panel. |
| `scripts/Settings.gd` | Autoload. Music, graphics preset, claimed codes, developer unlock. |
| `scripts/Music.gd` | Autoload. Code-made music loop. |
| `scripts/Codes.gd` | Autoload. Player code list and the developer code check. |
| `scripts/TextureLibrary.gd` | All textures, made in code at startup (64 or 128 px): asphalt, concrete, kerbs, arena, facades, roofs, glass, car panels, rims, tyres, smoke. |

All art is primitive meshes and small code-made textures, so the build stays
light for mid-range phones. The road, kerbs, lot, arena floor, car body panels
and wheels use these textures with UVs that repeat a small image. To expand: add
cars to `GameState.cars`, add zones to `World.gd` and copy the two challenge
scripts.

## Alpha 1.4 open-world update

Alpha 1.4 keeps every system of Alpha 1.3 (flush ramps, developer code,
coins, quests, save/load) and adds:

- **2 km × 2 km map** with a city core, a 1.88 km highway, two avenues and a
  large drift park.
- **NPC traffic** with lane driving, collision, and distance-based spawning and
  despawning. Low adds 2 cars, Mid 4, High 7, Ultra 10.
- **Real car names** for all 8 cars, with own body, cabin, stripe, spoiler and
  rim colour.
- **More small textures**: glass cabin, glass tower facade, gravel roofs, and
  each car keeps its panel shading, lights and wheel detail.
- **Four graphics presets**: LOW, MID, HIGH and ULTRA with render scale, MSAA,
  shadows, view distance, fog, smoke and NPC count.
- **Developer code** still unlocks the Developer panel; player codes and
  use count are unchanged.

## Alpha 1.3 fixes

Alpha 1.3 keeps every system of Alpha 1.2 and fixes two things.

**Ramps**: every stunt ramp is now a true wedge. The low edge sits 10 cm under
the floor, so the slope meets the ground with no step or gap. The collider is a
convex hull of the same wedge, so the wheels touch the painted surface. The
slope angle is unchanged (9, 10 and 11 degrees), so the starter car climbs
with throttle from the ground.

**Developer code**: it is easier to type on a phone:

- Spaces and dashes in the code are ignored.
- Lower case letters are accepted.
- The developer code also works in the normal **CODE** field, so a wrong field
  no longer gives an error.
- A wrong code now shows a short hint instead of only "wrong code".

## Alpha 1.2 visual pass

Alpha 1.1 was the crash-fixed baseline. Alpha 1.2 keeps every system and adds
looks only:

- **City**: a 64 x 64 window texture shared by all 72 buildings, per-building
  roughness and metal roof caps, and neon roof trim on every third block.
- **Road and lot**: glossier asphalt, concrete kerbs, brighter paint, and a warm
  trim line on the walls. Light distance fog and a weak fill light add depth.
- **Stunt arena**: coloured ramps with bright lips, metal bands on the crates,
  guide lines and two-colour edge markers.
- **Cars**: glossier paint with a soft edge glow, and rear lamps that go bright
  red on BRAKE and white in reverse. Tyre smoke grows and fades as it drifts.
- **Coins**: gold disc with a raised rim, ground glow ring, light column and a
  gentle bob. **Gates**: each speed trap gate is now a full frame with a top bar,
  a centre lamp and painted start and finish lines.

No heavy shader and no big texture was added: one 64 x 64 image is the only
texture in the project, so Android and iOS 15.0+ memory limits stay safe.

## Alpha 1.5 update

Alpha 1.5 keeps every system of Alpha 1.4 (2 km map, NPC traffic, 7 cars,
coins, quests, saves, codes, developer code and the four graphics presets) and
adds the following.

**Per-car textures and paint isolation**

- Each of the 7 cars has its own 512 x 512 texture atlas (`scripts/TextureLibrary.gd`):
  front fascia with headlights, grille and bumper intakes; rear with tail
  lamps, light bar or triple bars and bumper; side with vents, seams and trim;
  and its own wheel design.
- The atlas is drawn on small decal quads (`scripts/Car.gd`). Garage paint only
  tints the body box; lamps, grilles, windows, trim and rims are not tinted.

**Car audio** (`scripts/CarAudio.gd`)

- Looping engine loop built in code. Pitch and volume follow speed, throttle
  and wheelspin; faster cars get a higher tone.
- Hard braking cue at speed and a downshift thump when the gas is released.
- Looping tyre screech that fades in for handbrake and high-slip drifts and
  fades out cleanly on grip.
- Follows **Options > Music & audio** toggle and the volume slider. Pauses with
  the pause menu.

**City and streets**

- Four shared 64 x 64 facade styles: glass towers, concrete apartments, brick
  apartments and shop fronts, plus roof parapets, AC units and helipads.
- Concrete sidewalks outside every kerb, zebra crossings on the loop and
  avenue mouths, and 34 street lights along the loop, avenues and highway.

**Day-night cycle** (`scripts/DayNight.gd`, `scripts/daynight_sky.gdshader`)

- A 24-hour cycle (default 240 s per day) blends sky, sun, ambient light and
  fog through Morning, Day, Sunset, Dusk and Night. The sky draws a glowing sun,
  a moon and faint stars.
- At night the city windows glow warm, street light halos switch on and the
  player car gets bright lamps plus one short-range headlight beam. No extra
  real-time lights are added for street lamps.
- **Developer panel** has DAY, SUNSET and NIGHT buttons and a day-cycle speed
  button (OFF, 0.5x, 1x, 2.5x, 5x). The speed is saved in settings.

**Ramps**

- Every stunt ramp body now uses solid, opaque, double-sided materials
  (back-face culling off). The ramp has a chevron deck, concrete wedge sides,
  edge rails and support posts, all on the same transform as the collider.
- The flush ground collision is unchanged.

**Graphics presets**

- LOW, MID, HIGH and ULTRA still control render scale, MSAA, shadows, view
  distance, fog, smoke and NPC count. The car headlight beam range also
  follows the preset (20 to 40 m).

## Alpha 1.6 update

Alpha 1.6 keeps every system of Alpha 1.5 (ramps, car audio, city details,
day-night, presets, developer code) and makes the game touch-first for phones.

**Upside-down check and Reset** (`scripts/Car.gd`)

- The car checks `global_transform.basis.y.y > 0.35` every physics frame. On
  its roof it gets no throttle, steering or drift forces, and its slide is
  damped.
- When the car stays flipped and nearly stopped for 2 s, the HUD shows
  "CAR FLIPPED - TAP RESET". At 3.4 s the car flips back upright by itself
  about 1.3 m above the road.
- RESET (HUD button, Pause menu button, or the `R` key for desktop testing)
  unpauses the tree, keeps the horizontal spot unless the car is out of bounds
  or inside a building (then it uses the last safe road spot or the spawn),
  lifts the car 1.3 m, keeps only the yaw angle, zeroes both linear and angular
  velocity, wakes the body and clears drift and reverse timers.

**Camera modes** (`scripts/CameraRig.gd`)

- Four modes cycle with the HUD CAMERA button (or `C`): **Chase** (speed-based
  FOV pull-back), **Seat** (driver eye at the windshield, subtle steer and
  brake lean, cabin mesh hidden), **Right Side** and **Left Side**.
- Marker3D anchors on the car named `CamChase`, `CamSeat`, `CamRight` and
  `CamLeft`, with smooth position and look interpolation.
- Exterior cameras use a ray query against buildings and walls so they never
  sit inside geometry.
- The mode is saved in `user://` settings and a short "CAMERA: ..." toast shows
  on change.

**Car radio** (`scripts/CarRadio.gd`)

- A radio player on its own `Music` AudioServer bus, with volume in dB from
  `linear_to_db()`. Stations: OFF, FM 1 Drift Phonk, FM 2 Night Bass and
  FM 3 Street Cowbell.
- Each station is a short looping phonk clip made in code (about 80 KB each),
  so the APK and IPA stay small and startup is fast. If a bundled file
  `res://audio/fmN.ogg` or `.mp3` exists it is used instead.
- HUD RADIO button (or `M`) cycles stations. A toast shows the station and
  track name. The radio pauses with the tree (Pause menu) and follows the
  Options radio toggle and radio volume slider. Station, on/off state and
  volume are saved in `user://`.

**Mobile-only touch layout** (`scripts/TouchControls.gd`, `scripts/HUD.gd`)

- Left thumb: large LEFT and RIGHT pads with smooth steering that auto-centers.
- Right thumb: GAS, BRAKE/REVERSE and DRIFT pads. Each pad tracks its own
  finger, so GAS + DRIFT, BRAKE + steer and similar combinations work at the
  same time.
- BRAKE slows the car first and then engages reverse. DRIFT drops rear grip
  for slides.
- Top bar: GARAGE, RADIO (shows the station), CAMERA, RESET and PAUSE, laid
  out inside the display safe area for notches and rounded corners.
- All pads release on touch end, resize, pause, app focus loss and window
  focus loss. Desktop key hints are gone from the HUD and menus.

## Alpha 2.6 update

Alpha 2.6 is a visual and UI pass, and fixes five bugs found in Alpha 2.5.

**Bug fixes**

- **Nitro button** (`scripts/HUD.gd`): NITRO has its own button and charge
  meter below RESET and PAUSE. Hold it to boost; let go to stop. While boost
  is on, the label reads BOOST and the meter turns amber.
- **Map** (`scripts/MapPanel.gd`): the map no longer shows a blank dark panel.
  It draws the real roads of the world, plus the city grid, landmarks, the
  car arrow and the destination pin with a dashed route. Tap to set a
  destination. Drag, pinch or use the mouse wheel to pan and zoom. A large
  dark ground slab stops a grey strip from showing at the edge when zoomed out.
- **Roads** (`shaders/road_wetness_pbr.gdshader`, `shaders/road_marking.gdshader`,
  `scripts/world/WorldMaterials.gd`): roads and city ground share one dark
  aggregate surface (#23262b dry, #14171c damp). Roughness drops on wet areas
  and tyre tracks. Rain adds puddles. Lane lines, crosswalks, stop bars and
  arrows are separate crisp decals in off-white and muted yellow. Fog is capped
  so the far road stays visible.
- **Curbs and snapping** (`scripts/world/RoadMesh.gd`, `scripts/world/ZoneLayout.gd`,
  `scripts/world/ChunkBatcher.gd`, `scripts/Car.gd`): kerbs are #6c7075 with a
  bevel and a small ramp for the car, over a darker sidewalk. Buildings, props,
  lights and containers sit on the lowest ground under their footprint instead
  of floating. The car no longer snags on kerbs or lane markings, and wheel
  probes read the true ground height.
- **Garage and Shop** (`scripts/HUD.gd`): the modal has a dark backdrop,
  bordered rows, owned (green) and in-use (blue) states, upgrade cards, and
  paint chips with an active marker.

**Visual upgrades**

- **Sky and light** (`scripts/DayNight.gd`, `scripts/daynight_sky.gdshader`,
  `assets/sky/`): HDRI day and night skies, a soft moon fill light after
  sunset, and brighter ambient light at night.
- **Terrain** (`shaders/terrain_splat.gdshader`): rock detail, parallax offset
  and tri-planar mapping on steep slopes.
- **Water** (`scripts/PlanarReflection.gd`, `shaders/world_water.gdshader`,
  `scripts/world/WaterBuilder.gd`): real planar reflection, plus ripples from
  rain.
- **Foliage and lamps** (`shaders/foliage_wind.gdshader`, `shaders/light_cone.gdshader`):
  trees sway in the wind with light through the leaves, and street lamps show
  soft light cones at night.
- **Screen effects** (`scripts/GraphicsExtras.gd`, `shaders/post_fx.gdshader`):
  heat haze, speed blur, god rays and a colour grade on desktop; dust,
  fireflies, low ground mist and factory smoke in the world.
- **Camera** (`scripts/CameraRig.gd`): the view widens a little under nitro,
  with a small camera shake at speed.

## Alpha 2.5 update

Alpha 2.5 adds nitro, Race mode, rain, car damage, PBR car materials and 3D
per-car audio, and fixes the bugs found in Alpha 2.3.

**New features**

- **Nitro** (`scripts/Car.gd`, `scripts/HUD.gd`, `scripts/Controls.gd`): a
  NITRO button on the top bar (SHIFT on a keyboard) boosts top speed by 35%
  and acceleration by 80% while the meter lasts. The meter drains at 0.45/s
  and recharges at 0.12/s. The HUD shows a nitro bar and a damage bar.
- **Race mode** (`scripts/Game.gd`, `scripts/World.gd`): 3 laps around the
  city loop. Pass the 4 cyan checkpoint gates in order. The HUD shows the
  lap, checkpoint and best lap.
- **Rain** (`scripts/Game.gd`, `scripts/PauseMenu.gd`, `scripts/DayNight.gd`):
  rain particles, denser fog, a dimmer sun and lower ambient light, and a wet
  road with 28% less grip. Toggle it in Pause > Options or the Developer panel.
- **Car damage** (`scripts/Car.gd`): hard contact impulses add damage. Damage
  lowers top speed and acceleration. Reset repairs the car.
- **PBR car materials** (`scripts/TextureLibrary.gd`, `scripts/Car.gd`):
  clearcoat paint with normal and roughness maps, carbon fibre trim maps,
  accurate rim and tyre roughness, coloured brake calipers and lamp masks.
- **Per-car 3D audio** (`scripts/CarAudioController.gd`, `audio/cars/0..7/`):
  every car has its own engine idle, mid and high loops, reverse whine, brake
  screech, shift and backfire OGG files. Audio uses 3D players with pooled
  one-shots, and falls back to the shared loops or code-made sounds.

**Bug fixes**

- Race checkpoint triggers and gates now have the correct orientation on all
  four sides of the loop.
- The camera uses a sphere sweep against buildings in every mode (including
  Seat), so it no longer clips inside buildings, corners or crates.
- Per-car engine banks now crossfade correctly (a 4-player / 3-layer index
  error is fixed), one-shot sounds (start, shift, backfire) no longer loop,
  and the engine start sound plays once.
- Smooth contact with stunt ramps no longer adds damage; only real impacts do.
- Rain keeps its fog, sun and ambient changes after a graphics preset change.
- Keyboard shortcuts no longer work behind the open lobby or pause menu.
- LOW and MID view distances are raised to 240 m and 340 m to reduce building
  pop-in. The Compatibility renderer no longer warns about glass transmission.

## Alpha 2.3 update

Alpha 2.3 adds the 2023 Lamborghini Aventador SVJ as the 8th car.

- **Low-poly Lamborghini wedge body** (`scripts/Car.gd`, `_build_lambo`): an
  ArrayMesh hull lofted from cross sections, with a low sloped nose, angled
  windshield, flat low roof, sloped rear engine cover, side intake scoops,
  front splitter, rear diffuser with fins and a rear wing.
- **Materials**: glossy yellow body (metallic 0.4, roughness 0.25) and dark
  glass (alpha 0.6, roughness 0.1). The garage paint colours do not change
  the yellow body.
- **No 2D texture on the body**: the stretched sheet panels are removed.
  The car uses its 3D wheels at the shared wheel positions.
- **Physics and camera unchanged**: the Lamborghini uses the same car
  controller, collision box and camera nodes as the other cars.
- **350 km/h top speed** (97.22 m/s) for this car only. The other 7 cars keep
  their own speeds. Upgrades still add their normal bonus on top.
- **Garage**: the car costs $50,000. The Pause menu developer button now reads
  **UNLOCK ALL 8 CARS**.
- The weight of the car is 1,100 kg, the same as the other cars.

## Alpha 2.2 update

Alpha 2.2 adds a start lobby with game modes and options.

**Lobby** (`scripts/Lobby.gd`)

- Opens at launch over the paused game, with the HUD hidden. The city stays
  visible behind a dark overlay.
- Main page shows the current car, cash, selected mode and its note. Buttons:
  **START <mode>**, **MODES**, **OPTIONS** and **QUIT GAME**.
- A timed mode shows its result on the lobby main page when the clock reaches
  zero, then the player can start again or pick another mode.
- The Pause menu now has **LOBBY / MAIN MENU**. ESC goes back one page inside
  the lobby.

**Game modes**

- **FREE ROAM**: the normal open game with coins, quests, speed traps, drift
  zone, traffic, day-night cycle and garage.
- **SPEED RUN**: 60 seconds. Hit 110 km/h or more in the Speed Trap. Each pass
  at 110 km/h or more adds 15 seconds. The result shows passes and best speed.
- **DRIFT ATTACK**: 60 seconds. Slide with GAS or DRIFT (handbrake) to build
  points (12 points per m/s of sideways speed per second). The result shows
  the total score.
- The selected mode is saved in `user://settings.json` and used by START. Every
  start resets the car to the start point, sets a fresh timer and score, and
  clears the touch pads.

**Lobby OPTIONS**

- Music on/off and volume, car radio on/off and volume, and the four graphics
  presets LOW, MID, HIGH and ULTRA, all applied at once. Player codes and the
  Developer panel stay in the Pause menu.

## Alpha 2.1 update

Alpha 2.1 optimises the game for iPhone 7 and Vivo Y28e 5G and similar phones.

- **Phone auto tuning.** First run on a phone, and once for old phone saves,
  picks LOW on weak or low-memory phones (iPhone 7, 2-3 GB RAM, PowerVR GPU)
  and MID on other phones. Desktop keeps MID. The player can still change it.
- **Auto resolution on phones.** Phones cap the frame rate at 60 FPS, run MSAA
  off, use a 1024 px shadow map, and step the 3D resolution down (to 65% of the
  preset scale) when the frame rate falls below 50 FPS, then step it back up.
- **Batched world.** City buildings are merged into 7 meshes (four facade
  styles, roofs, roof details, neon trim) and keep their colliders. Street
  lights are 4 MultiMeshes, crosswalks 1, park and arena markers 4, hills 1,
  coins 4. In the city overview this cut draw calls from 822 to 224, materials
  from 628 to 132, and nodes from 1500 to 663 on the test machine.
- **Cheaper shadows and traffic.** Small car parts, traffic parts, tree crowns,
  road details and coin visuals no longer cast shadows. The 10 NPC cars share
  a small set of materials instead of one set per car.
- **Less per-frame work.** The HUD only rewrites speed and status text when the
  values change. The car stops wheel-contact checks at the first wheel that
  touches the ground.
- Tested with 58 headless checks and a windowed OpenGL run (60 FPS at the start
  and night chase views on a desktop test machine). Not tested on a real
  iPhone 7 or Vivo Y28e 5G.

## Alpha 2.0 update

Alpha 2.0 fixes the crash/black-screen problem and adds a Forza-style brake
sound and a richer map.

- **Crash and black-screen fix.** The 1024 px car atlas was being drawn on the
  phone at startup and on every car change, on the main thread. On slower
  phones that froze the game for seconds and could end in a black screen or a
  crash. All 7 car atlases and rims are now pre-baked to PNG files in
  `assets/cars/` during development, imported as compressed textures with
  mipmaps, and loaded at runtime. All 7 atlases load in about 0.04 s on the
  test machine, using about 4x less texture memory than uncompressed images.
  The old drawing code in `CarArt.gd` stays as a fallback only.
- **Mobile graphics guard.** MSAA is capped at 2x on Android and iOS, because
  some mobile GL drivers fail on 4x MSAA and show a black screen. Desktop
  keeps the full preset.
- **New brake sound.** A seamless 0.5 s loop with rotor rumble, rough friction
  scrape and a soft metallic squeal. It fades in while BRAKE is held, follows
  the pedal and slides down in pitch as the car slows, then fades out near a
  stop. It stays silent while reversing. Braking downshifts add a low exhaust
  pulse.
- **Map upgrade.** A light concrete plaza under the city core, green lawns and
  highway verges with a new grass texture, about 180 low-poly trees in two
  MultiMesh draw calls, and a ring of far hills for the horizon.
- Tested with a 24 s driving stress run (windowed OpenGL) with no script or
  render errors, and 51 headless checks for baked textures and brake sound.

## Alpha 1.9 update

Alpha 1.9 upgrades the car textures to a cleaner, real-car look. All artwork is
original and drawn in code in `scripts/CarArt.gd` (no copied game files).

- Car atlas raised from 512 x 512 to 1024 x 1024 with smooth gradients and
  anti-aliased shapes. The three used quadrants (front, rear, side) are 512 px
each.
- Bumpers, doors and rear panels are now body colour with paint showing through,
  instead of large flat black panels. Carbon fibre splitters, side skirts and
  rear diffusers, plus gloss lips and mesh grilles and intakes, give the body
  real material contrast.
- Realistic lights: glass lenses with gradient, highlight streak and soft glow.
  Headlights per car (slim LED, triple-bar Mustang, round Supra, oval 911,
  pop-up Trueno, rally WRX), and tail lights (round RX-7, three-bar Mustang,
  full-width 911 light bar, split Trueno lamps and more).
- Extra details: polished exhaust tips, licence plates with the car number,
  chrome bumper strip on the Trueno, door shut lines with highlights, metal
  door handles and mirror caps, and bonnet stripe designs per car.
- New alloy rims: multi-spoke design per car (5, 6 or 8 spokes, twisted blades
  on the 911) with polished lip, brake disc with drilled holes, brake caliper,
  hub cap and five lug nuts.
- Better paint shading (gloss band and fine metallic flake), darker glass with
  two sky reflections, and tyre tread with angled blocks and grooves. Traffic
  cars use the new paint and glass too.
- Richer wraps: gradient bands, pinstripes, slashes with accent lines and
  outlined racing roundels. `X`, `V`, `W`, `B`, `F`, `J`, `Q` and `Z` added to
  the pixel font so "APEX" and "APEX DISTRICT" read correctly.
- The atlas is built once per car when that car is first shown (about 0.25 s
  on a desktop test machine) and then cached. Since Alpha 2.0 the atlases are
  pre-baked to PNG files at build time and loaded directly (see above).

## Alpha 1.8 update

Alpha 1.8 rebalances the driving sounds (tested by measuring the audio files
and the code-made samples, not by ear on a phone).

- Idle now sits on the 850 rpm layer. Before, idle was mapped between the 850
  and 2000 rpm layers, so it sounded too high and thin. The throttle free-revs
  from idle.
- Each car's engine pitch is now a playback pitch trim, so the idle tone is
  different per car (V8 Mustang lowest, RX-7 and Trueno highest) without
  jumping to the wrong layer. Pitches: Z 0.92, RX-7 1.15, Mustang 0.90,
  WRX 0.96, Supra 0.88, 911 0.94, Trueno 1.12.
- Engine level raised and the rpm layers trimmed (idle layer +1 dB, top layer
  -1.5/-1.8 dB). Idle is clear on a phone speaker and full throttle is about
  8 dB above idle. No clipping at full volume.
- Tyre screech made rounder (softer upper tones, less hiss, lower pitch) and
  quieter. Brake scrub, lift-off burble and shift blip raised so they can be
  heard under the engine.
- Engine start sound sits about 4 dB above idle instead of about 15 dB.
- Gear shifts feel smoother: a short torque dip (quick fall, longer ease up)
  plays on each upshift under throttle with a soft blip, revs drop faster,
  and first gear starts from idle instead of jumping to 2000 rpm.

## Alpha 1.7 update

Alpha 1.7 replaces the old code-made driving sounds, renames the cars to a
Forza Horizon-style roster and adds a vinyl-style livery to each car.

**New driving sounds** (`scripts/CarAudio.gd`)

- The old single-tone engine loop is gone. The engine now uses four real
  looping rpm layers (850, 2000, 3500 and 5500 rpm) from the CC0 "GW
  Originals: Engine Loops" pack in `audio/engine/` (license text included).
- A 5-speed gearbox model follows speed and throttle. The two rpm layers
  nearest to the revs crossfade, so revs climb inside each gear and drop on
  every shift. V8 cars (Mustang) use the V8 set; the others use the
  four-cylinder set with a per-car pitch (the RX-7 rotary is higher).
- An engine start sound plays at spawn and on every Reset.
- The tyre screech, brake noise, gear blip and lift-off burble are rebuilt:
  rounder squeal with band noise, a low brake scrub, and a soft shift thump
  instead of the old sharp squeals.
- Options volume and the Music & audio toggle still control everything. The
  Pause menu still pauses it. If the audio files are missing, a small code
  loop is used, so startup never crashes.

**Cars, names and liveries** (`scripts/GameState.gd`, `scripts/TextureLibrary.gd`)

- Cars are now: 2023 Nissan Z Performance, 1997 Mazda RX-7 Type RS, 2024 Ford
  Mustang Dark Horse, 2022 Subaru WRX STI, 2020 Toyota GR Supra 3.0, 2023
  Porsche 911 Turbo S and 1986 Toyota Sprinter Trueno.
- Every car gets its own wrap in the 512 x 512 atlas: coloured slashes, bands
  or a panda rocker panel on the sides, a racing number roundel, sponsor text
  in pixel type, a nose badge, bumper accent strips and a trunk badge.
- Stats, prices, handling, paint colours, upgrades and saves are unchanged.
