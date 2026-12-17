# Apex District 3D — gameplay test prototype

Engine: **Godot 4.x (GDScript)**. One small test arena that proves the core loop:
drive → hit a speed trap → drift for cash → drive to the garage → buy/upgrade.

Current build: **Alpha 1.4** (shown on the HUD and in the garage panel).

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

| Preset | Render scale | MSAA | Shadows | View (far) | Fog | Drift smoke | NPC cars |
|---|---|---|---|---|---|---|---|
| LOW | 0.65 | off | off | 180 m | tight | 4 puffs | 2 |
| MID (default) | 0.80 | off | soft, 60 m | 320 m | medium | 14 puffs | 4 |
| HIGH | 1.0 | 2x | 120 m | 650 m | light | 20 puffs | 7 |
| ULTRA | 1.0 | 4x | 180 m | 1150 m | very light | 28 puffs | 10 |

- **Codes**: a text field for player codes. Each code can be used once.

Settings and claimed codes save to `user://settings.json`.

Player codes: `APEX2026` (+$2,500), `DRIFTKING` (+$5,000), `GOLDENRUN` (+$1,000)
and `TUNER10` (+$10,000).

There is also a separate **developer code** field. The exact code unlocks a
Developer panel with test tools: add $10,000 test cash, unlock all 7 cars, max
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

Cash starts at $2,000. Seven real-name cars, each with its own handling and
shape (body size, cabin, stripe, spoiler and rim colour):

| Car | Price | Drive | Feel |
|---|---|---|---|
| Nissan Skyline GT-R R34 | free | AWD | planted starter |
| Mazda RX-7 FD | $4,000 | RWD | light drift coupe |
| Ford Mustang GT | $6,000 | RWD | long muscle car |
| Subaru Impreza WRX STI | $8,500 | AWD | rally grip |
| Toyota Supra MK4 | $12,000 | RWD | fast street tuner |
| Porsche 911 Turbo | $20,000 | AWD | top speed |
| Toyota Sprinter Trueno AE86 | $30,000 | RWD | drift legend |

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
- **Real car names** for all 7 cars, with own body, cabin, stripe, spoiler and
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
