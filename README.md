# Apex District 3D — gameplay test prototype

Engine: **Godot 4.x (GDScript)**. One small test arena that proves the core loop:
drive → hit a speed trap → drift for cash → drive to the garage → buy/upgrade.

## Install the APK on a phone

Download `builds/apex-district-3d.apk` from this repo and open it on an Android
phone (arm64). Allow installs from your browser or file manager if Android asks.
This is a **debug** build signed with the standard debug key, so it is for
testing only. Package name: `com.apexdistrict.prototype`.

A GitHub Actions workflow (`.github/workflows/android-build.yml`) rebuilds the
APK on every push and uploads it as an artifact. Run it by hand from the
**Actions** tab when you want a fresh APK: it is then downloaded and copied to
`builds/`.

## Install the IPA on an iPhone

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
| Reset car | — | R |

## The arena

- Rounded road loop on a flat lot, 110 m × 110 m, with walls to keep the car in.
- **Speed Trap** (right straight, blue gate posts): pass the first gate, then the
  top speed between the gates pays cash — $500 at 70 km/h, $1,000 at 95 km/h,
  $1,500 at 120 km/h.
- **Drift Zone** (top-right corner, orange patch): slide with throttle or
  handbrake to build points. Leaving the zone converts points to cash (2 × points).
- **Garage / Shop** (green pad in the middle): opens the buy and upgrade menu.

Cash starts at $2,000. Two cars: Starter Sedan ($1,500, AWD, planted) and Drift
Coupe ($4,000, RWD, slides under power).
Upgrades: Engine Boost (top speed + accel) and Drift Tires (turn-in and grip),
3 levels each. 3 paint colours. Cash, owned cars, upgrade levels and paint save
to `user://apex_save.json` (Windows: `%APPDATA%\Godot\app_userdata\Apex District 3D`).

## Where things live

| File | Job |
|---|---|
| `scenes/Main.tscn` | Empty root with `scripts/Game.gd`. Nothing else is a scene. |
| `scripts/Game.gd` | Builds world, car, camera and HUD. Wires challenges to the HUD. |
| `scripts/Car.gd` | Arcade car: forces, grip/slide, steering, wheelspin, smoke, camera-relevant speed. |
| `scripts/Controls.gd` | Autoload. Merges touch pads + keyboard into one input state. |
| `scripts/GameState.gd` | Autoload. Cars, cash, upgrades, paint, save/load. Tuning numbers live here. |
| `scripts/World.gd` | Arena geometry and trigger placement. |
| `scripts/SpeedTrap.gd` | Two gates, top speed, cash tiers. |
| `scripts/DriftZone.gd` | Slip-based points, cash on exit. |
| `scripts/GaragePad.gd` | Trigger pad that opens the garage. |
| `scripts/HUD.gd` | Speed/cash/status, Garage button, buy & upgrade panel. |
| `scripts/TouchControls.gd` | Multi-touch steering/gas/brake/drift pads, drawn in code. |
| `scripts/CameraRig.gd` | Chase camera that pulls back with speed. |

All art is primitive meshes and flat materials, so the build has no textures and
stays light for mid-range phones. To expand: add cars to `GameState.cars`, add
zones to `World.gd` and copy the two challenge scripts.
