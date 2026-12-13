# Egypt XII

![Hori in the character viewer](preview/Hori.png)

**Hori, Courier of the Granaries** is the first playable character for an adventure inspired by the story of Joseph in Egypt. His first assignment is to collect a sealed order at the granary and deliver it to the quay.

This prototype contains a character viewer, a small third-person courtyard and one replayable courier route. The campaign, crowds and open world are still to come. Hori, his outfit and the route are fictional.

## Play

In the Windows build, keep `Egypt XII.exe` and `Egypt XII.pck` together and launch the executable. The viewer opens first. Select **Walk the river court** to take control of Hori. Follow the gold diamond and use **E** at each desk.

| Where | Input | Action |
| --- | --- | --- |
| Viewer | 1 / 2 / 3 | Inspect Hori's face, full outfit or travel gear |
| Viewer | Drag or left / right arrows | Orbit Hori |
| Viewer | Space | Cycle through idle, walk and run |
| Court | WASD, mouse, Shift | Move, look and run |
| Court | E | Collect or deliver the order |
| Court | R | Replay after delivery |
| Both | Enter or Tab | Switch between the viewer and the court |
| Both | Mouse wheel | Change camera distance |
| Both | L / H / M | Change lighting, hide controls or mute sound |
| Both | F11 / Esc | Toggle fullscreen or go back. Esc exits from the viewer |

Returning to the viewer places Hori back at the court entrance. The status of the order is retained until you replay or quit.

[Full outfit](preview/Costume.png) · [Travel gear](preview/Satchel.png) · [The river court](preview/RiverCourt.png)

## Edit the character

Open [art/Hori.blend](art/Hori.blend) in Blender 5.3.1. Nine textures are packed into the file. The default layout opens in material preview. Enable viewport overlays to see the armature. The Action Editor contains `Idle`, `Walk`, `Run` and `Handle`. The 54-bone rig includes the eyelids and scarf.

After saving edits, run the following command from the repository root. The exporter sets the material tints and checks the required clip names before replacing the game model.

```powershell
blender --background --factory-startup art/Hori.blend --python-exit-code 1 --python tools/export_hori.py
```

### Rebuilding the walk and run

Hori walks at 1.40 m/s. Hold **Shift** while moving to run at 5.20 m/s. A walk cycle covers 1.40 m in one second and a run cycle covers 3.12 m in 0.60 seconds. Both land the left foot at the start and the right foot halfway through. In the courtyard, measured ground travel advances the animation. A change of pace preserves the leading foot.

The optional command below regenerates only the Walk and Run actions in a separate Blender file. It replaces any manual edits to those actions in the output file. Review the new actions before using the exporter above.

```powershell
New-Item -ItemType Directory -Path build -Force
blender --background --factory-startup art/Hori.blend --python-exit-code 1 --python tools/animate_hori.py -- "$PWD/build/Hori.blend"
```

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
```

To build the Windows release, install the matching Godot export templates and run these commands.

```powershell
New-Item -ItemType Directory -Path build -Force
godot --headless --path game --export-release "Windows Desktop" "../build/Egypt XII.exe"
Copy-Item -Path game/*.txt,CREDITS.md -Destination build
```

## Scope and art direction

The viewer uses an in-game camera with portrait lighting and depth of field. The court uses a collision-aware follow camera. The animations are authored on the skeleton. The scarf and kilt use bone deformation, so fabric can intersect the body at the limits of a stride. The hand action has a fixed reach and may miss the exact center of the scroll from an angle.

See [art sources, credits and licenses](CREDITS.md) for the human base, textures, lighting, fonts and software.
