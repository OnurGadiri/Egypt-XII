# Egypt XII

![Hori in the character viewer](preview/Hori.png)

**Hori, the Wayfarer** is a playable character study for a historical stealth adventure. The existing courtyard and delivery route let you test the movement and sound in a familiar space. The final story and setting are open.

This prototype contains a character viewer, a small third-person courtyard and one replayable courier route. The campaign, crowds and open world are still to come. Hori, his outfit and the route are fictional.

## Play

In the Windows build, keep `Egypt XII.exe` and `Egypt XII.pck` together and launch the executable. The viewer opens first. Select **Walk the river court** to take control of Hori. Follow the gold diamond and use **E** at each desk.

| Where | Input | Action |
| --- | --- | --- |
| Viewer | 1 / 2 / 3 | Inspect Hori's face, full outfit or travel gear |
| Viewer | Drag or left / right arrows | Orbit Hori |
| Viewer | Space | Cycle through idle, walk and run |
| Court | WASD, mouse | Walk and look |
| Court | Hold Alt / Shift | Run / sprint |
| Court | Q | Take or leave cover near a wall, column or desk |
| Cover | A / D | Sidestep, then hold at an open corner to peek. Release to pull back. |
| Cover | Mouse, F | Look toward another surface and press F to move to the marked spot |
| Crossing | Q | Cancel the move and return to free movement |
| Court | Space | Jump from standing, walking, running or crouching |
| Court | E | Collect or deliver the order |
| Court | R | Replay after delivery |
| Both | C | Toggle crouch |
| Both | Ctrl | Stay low while held |
| Both | Enter or Tab | Switch between the viewer and the court |
| Both | Mouse wheel | Change camera distance |
| Both | L / H / M | Change lighting, hide controls or mute sound |
| Both | F11 / Esc | Toggle fullscreen or go back. Esc exits from the viewer |

Press **Q** within about 1.2 m of a supported surface. Hori turns his back to it and stops at the edge when sidestepping. Behind low cover he drops to one knee at rest. At tall cover, use **C** or hold **Ctrl** to duck. **Space** jumps out of cover. Press **Q** to leave before using **E** at a desk.

For a cover run, look toward a nearby column, wall or desk. The **F** marker shows the selected landing spot and its distance. Hori follows a checked route around the current obstacle, then turns into cover. He kneels automatically at a low destination. The search uses the courtyard's box-shaped cover faces within 9 m on the same level. If there is no clear route, Hori stays put.

Tap **Space** once for each jump. Take a running start to clear more distance. Releasing movement in the air preserves momentum, with limited steering until landing. Jumping from a crouch gives a lower, quieter hop. You can time a second press just before landing for another jump after Hori absorbs the impact.

Press **C** or hold **Ctrl** to crouch. Hori steps into a half-kneel at rest, with one hand on his forward thigh. Moving lifts the rear knee into a low walk. When you stop, he chooses the supporting leg from the current stride. The collision capsule shortens as he lowers, and he waits for headroom before standing up.

Returning to the viewer places Hori back at the court entrance. The status of the order is retained until you replay or quit.

[Full outfit](preview/Costume.png) · [Half-kneel](preview/Hori-Kneel.png) · [Standing cover](preview/Column-Cover.png) · [Travel gear](preview/Satchel.png) · [The river court](preview/RiverCourt.png)

## Edit the character

Open [art/Hori.blend](art/Hori.blend) in Blender 5.3.1. Nine textures are packed into the file. The default layout opens in material preview. Enable viewport overlays to see the armature. The Action Editor contains `Idle`, `Walk`, `Run` and `Handle`. The 54-bone rig includes the eyelids and scarf.

After saving edits, run the following command from the repository root. The exporter sets the material tints and checks the required clip names before replacing the game model.

```powershell
blender --background --factory-startup art/Hori.blend --python-exit-code 1 --python tools/export_hori.py
```

### Rebuilding the walk and run

Hori walks at 1.40 m/s. Hold **Alt** to run at 3.35 m/s or **Shift** to sprint at 5.20 m/s. A walk cycle covers 1.40 m in one second and a full sprint cycle covers about 3.47 m in two thirds of a second (180 steps per minute). Both land the left foot at the start and the right foot halfway through. In the courtyard, measured ground travel advances the animation. A change of pace preserves the leading foot. The run shortens the step during acceleration, then lets the heel rise under the thigh and the foot sweep back into contact at full speed.

The project includes the finished animation. To rebuild it, save the [subject 09 skeleton](https://mocap.cs.cmu.edu/subjects/09/09.asf) and [running take 09_11](https://mocap.cs.cmu.edu/subjects/09/09_11.amc) together in `build`. The script retargets a pair of steps from this capture and writes a separate Blender file. Keep the raw capture files out of the distribution.

```powershell
blender --background --factory-startup art/Hori.blend --python-exit-code 1 --python tools/animate_hori.py -- "$PWD/build/Hori.blend" --run-only --take "$PWD/build/09_11.amc"
```

Omit `--run-only` to regenerate Walk too. Omit both `--run-only` and `--take` with its path to rebuild Walk alone. Review the resulting file before exporting it.

## Run from source

Use Godot 4.4.1 with the Forward+ renderer. The exported model is included, so Blender is only needed for art changes. Start in the repository root with the Godot executable on your PATH.

```powershell
godot --headless --path game --import
godot --path game
```

For editing, open [game/project.godot](game/project.godot) after import and press **F5**. The first import can log `Parameter "t" is null` in Godot's dummy texture renderer. The headless import completed with exit code 0 during Windows testing. A graphical command-line import crashed on exit on the same machine. Use the headless command for a fresh checkout. The prebuilt game runs without an import step.

The gameplay test checks the rig, camera modes, lighting, locomotion, pickup distance, interruption, delivery and replay. Run it after importing the project.

```powershell
godot --headless --path game --fixed-fps 60 --quit-after 2250 --script "$PWD/tests/river_court.gd"
```

A successful test prints `River Court failures: 0`. The second test measures foot drift during flat contact, checks that both speed changes preserve the step and verifies that collision brings the gait to rest.

```powershell
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/locomotion.gd"
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/steering.gd"
godot --headless --path game --fixed-fps 60 --quit-after 2500 --script "$PWD/tests/transitions.gd"
```

Check high and low cover, sidesteps, peeking from either edge, camera selection, route clearance, cancellation and switching modes.

```powershell
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/cover.gd"
godot --headless --path game --fixed-fps 60 --quit-after 2250 --script "$PWD/tests/cover_route.gd"
```

Check jump height and distance, foot contact, airborne input, low ceilings and returning to the viewer.

```powershell
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/jump.gd"
```

Check interrupted crouches, foot contact while turning, alternating steps and the quieter sound bank with the two additional tests.

```powershell
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/stance.gd"
godot --headless --path game --fixed-fps 60 --quit-after 1500 --script "$PWD/tests/stride_audio.gd"
```

To build the Windows release, install the matching Godot export templates and run these commands.

```powershell
New-Item -ItemType Directory -Path build -Force
godot --headless --path game --export-release "Windows Desktop" "../build/Egypt XII.exe"
Copy-Item -Path game/*.txt,CREDITS.md -Destination build
```

## Motion and sound

Mouse movement steers the camera immediately. Hori looks into the turn while his feet trace a curve. Gentle turns preserve speed, tight corners shorten the stride, and reversals start with a braking step. At rest, turning the camera more than about 67 degrees away from Hori's facing triggers a two-step pivot. The steering test exercises turns with simulated mouse input.

The four Blender clips provide the base motion. [Footwork](game/hero/footwork.gd) animates directional cuts, pivots and stops procedurally. It selects the next foot from the current pose and predicts the stopping point with the same braking curve as the controller. The free foot swings to its landing point while the supporting foot rolls from heel to toe. A new movement command can interrupt the step.

[Stance](game/hero/stance.gd) adds the torso turn, arm follow-through and weight transfer. Both leg targets constrain pelvis height before the knees are solved. Foot contacts stay in world space across clip changes. The [crouch walk](game/hero/low_walk.gd) has its own hip, shoulder, arm and foot curves. At 0.86 m/s each step covers 42 cm in about 0.49 seconds. The transition test measures the final ankle and sole positions through cuts, reversals, stops, crouched movement and an in-place turn. Grounding assumes the courtyard's flat floor.

The sound controller alternates soles, avoids adjacent sample repeats and varies pitch and level. A separate cloth layer plays before contact and when changing stance. The volume changes are audible to the player and have no AI effects.

The work draws on [Ubisoft La Forge's notes on foot locking](https://www.ubisoft.com/en-us/studio/laforge/news/6xXL85Q3bF2vEj76xmnmIu/introducing-learned-motion-matching), [Audiokinetic's movement audio example](https://www.audiokinetic.com/download/documents/WwiseProjectAdventure_en.pdf#page=73) and [Epic's skin and eye materials](https://dev.epicgames.com/documentation/en-us/unreal-engine/digital-humans?application_version=4.27). This implementation uses Godot animation, spatial audio and materials.

## Scope and art direction

The viewer uses an in-game camera with portrait lighting and depth of field. The court uses a collision-aware follow camera. The animations are authored on the skeleton. The hood and mantle use bone deformation, so fabric can intersect the body at the limits of a stride. The hand action has a fixed reach and may miss the exact center of the scroll from an angle.

See [art sources, credits and licenses](CREDITS.md) for the human base, textures, lighting, fonts and software.
