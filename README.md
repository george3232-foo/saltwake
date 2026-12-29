# Saltwake · The Vesper Cut

**Crosswind · 0.6.0 · Linux x86_64 · Godot 4.7.2**

A survey crew is stranded across Vesper Basin. Follow the ridge, pick the two active relays out of a moving convoy, and transmit the crew's coordinates before the channel closes. One mission, two convoy orders, two ways to disable each relay. The game runs offline.

## Install and play

### Option 1 — Download the Linux build (recommended)

1. Download **`Saltwake-0.6.0-Linux-x86_64.tar.gz`** (~190 MB) from the [latest release](https://github.com/george3232-foo/saltwake/releases/latest) — direct link: [Saltwake-0.6.0-Linux-x86_64.tar.gz](https://github.com/george3232-foo/saltwake/releases/download/v0.6.0/Saltwake-0.6.0-Linux-x86_64.tar.gz).
2. Extract it and run the launcher from inside the extracted folder:

   ```sh
   tar xzf Saltwake-0.6.0-Linux-x86_64.tar.gz
   cd Saltwake-0.6.0-Linux-x86_64
   ./Play.sh
   ```

3. **Requirements:** Linux x86_64 and a Vulkan-capable graphics driver. `Play.sh` requests the NVIDIA GPU through PRIME/offload for this application only; it does not change system graphics settings. Keep `Saltwake.x86_64` and `Saltwake.pck` together. If the executable bit was lost while unpacking, run `chmod +x Play.sh Saltwake.x86_64`.

The game opens in a 1280×720 window. **F11** toggles fullscreen and **F3** shows the GPU and frame rate. Check the adapter name at the bottom of the title screen. For an audio-device problem, try `./Play.sh --audio-driver Dummy`. The release archive's SHA-256 is `306dc3fe8aeeb3fcc72d2e450381c4378ebc1f34fe09af832a4b78f1ecb0dc38`.

### Option 2 — Run from source

You need **Godot 4.7.2 stable** (Forward+ / Vulkan; Jolt Physics is built in). The project, textures, 4K atlases, baked volumes and audio are all in `game/`.

```sh
godot --path game --rendering-method forward_plus --rendering-driver vulkan
```

Or open `game/project.godot` in the editor and press **F5**. The first launch imports the assets and takes a little longer.

To build a fresh export (Godot 4.7.2 with Linux export templates on `PATH`):

```sh
./build.sh        # exports to dist/
./dist/Play.sh
./package.sh      # optional: recreates packages/
```

`dist/`, `packages/`, `art/source/`, `recordings/` and QA captures are intentionally not committed.

## How to play

1. Choose **Begin approach**. Follow the orange stakes to **Split** and press **E** within 3.5 m to start the clock. You can take as long as you like before pressing it.
2. Hold **right mouse** to shoulder the rifle. **F** turns toward the objective, **1 / 2 / 3** switch scan/track/inspect, and the wheel or **1–3** changes zoom. Place the reticle on a component — the readout beside it names what you are aiming at (for example `R1 PANEL`).
3. Pick the two live relays out of the convoy. The **single steady bar** marks the decoy; the relays pulse in pairs. Each relay can be disabled in one of two ways:
   - **Quiet disable** — hit the glowing **square** once while the HUD says **OPEN** (it is open for 3 seconds every 8 seconds, and the two relays alternate).
   - **Overload / explosion** — hit the same **orange side panel** twice, about a second apart. The HUD confirms `Panel fractured / hit again`, then `R1 offline / overload` as the truck is thrown off course and catches fire. The orange panel works whenever the relay is deployed and live; a relay already disabled quietly cannot be overloaded afterwards.
4. **R1** is active from the start. The convoy stops in the west from **0:22 to 1:02** elapsed. **R2** unfolds at **1:02** — leave the scope and sprint east to **Veil** for a clear view past the rock. The east stop lasts from **1:46 to 2:26**. Crouch (**C**) or break line of sight when the warning appears.
5. Disable both relays before **3:06** elapsed. Then follow the **MAST** marker to the striped radio, stand within 2 m and hold **E** for two uninterrupted seconds before **3:30** to hear “Rescue confirmed”.
6. You carry 3 rounds loaded and 15 in reserve. **R** reloads (and lowers the scope). Hold **E** for three seconds at Split or Veil to refill the reserve. **Restart** swaps the convoy order.

### Controls

| Action | Key | Action | Key |
|---|---|---|---|
| Move | **W A S D** | Look | Mouse |
| Sprint | **Shift** | Toggle crouch | **C** |
| Go prone / stand | **Z** | Get up from prone | Move |
| Hold scope | **RMB** | Fire once settled | **LMB** |
| Scan / track / inspect | **1 / 2 / 3** | Change zoom | Wheel |
| Locate objective | **F** | Reload / cancel | **R** |
| Start / refill / send | **E** | Pause / back | **Esc** |
| Field notes | **F1** | FPS and GPU stats | **F3** |
| Toggle fullscreen | **F11** | Menu select / confirm | Arrows, Enter |

**Options** (Settings): sensitivity, remapping, inverted Y, toggle scope, steady scope, **Full-screen scope** (off gives the classic circular sight), **Reduce motion & flash**, stronger reticle, captions and sound levels. Focus loss pauses play; resume explicitly with **Esc**. Settings and your best time are saved to `${XDG_DATA_HOME:-~/.local/share}/godot/app_userdata/Saltwake/settings.cfg`.

The full field manual is in [PLAY.txt](PLAY.txt).

## Crosswind · 0.6.0

- **Explosion and smoke.** A two-hit overload fires seven baked stages of 3D thermal density, light and heat, with thirteen independently expanding billows, turbulent fire, strong initial light, an expanding 3D ground-dust ring and thirteen kinds of debris. The flash now peaks at ignition (+0 s) and the fire spreads about 4.1 apparent vehicle lengths at +0.4 s, against 2.0 in 0.5.0. A second smoke column follows the wreck.
- **Character and camera.** Damped shoulder and weapon inertia, weight transfer through the stride, a supported prone transition and lower prone eye height. The follow camera settled 505 mm above the sampled patch. A short movement-dependent shutter and subtle exposure adaptation sit behind the HUD; the scope housing expands past the screen edges in full-screen mode. The scout carries 1,605 fine fibres and wider camouflage strips that move with wind and inertia.
- **Environment, vehicles and crew.** Layered warm windborne haze, drifting sand and denser geology: 73 collision-backed rock shelves, 1,259 fragments, 245 shrubs and 2,050 grass clumps with lee variation. Trucks have swept flared guards, formed bonnet creases, lamp rings, trim, handles, seals and pressed-steel wear. Crew members scan, glance, crouch, carry and flinch on their own timing.
- **Kept intact.** Original mission, tuning seed, both convoy orders, quiet and overload methods, deadlines, ammunition, existing controls plus **Z** prone and the full-screen scope option, saves, retry, ragdolls, CC BY models, 4K character atlases, 48-bone rig, captured gait and credits.

## Performance and verification

Measured on the release build at 1920×1080 on an NVIDIA GeForce GTX 1650 (Vulkan Forward+), 90-second fresh-cache gameplay trace:

| Metric | Result |
|---|---:|
| Median frame rate | **60.2 fps** (mean 58.7) |
| 95th-percentile frame time | **23.878 ms** — above the 20 ms target |
| Peak draw calls | 1,083 |
| Peak engine video memory | 735.6 MiB |
| Worst frame | 96.122 ms, first scope raise on a cold shader cache |
| Automated checks | 138/138 passed in the editor, export and clean extracted build |
| Continuous rescue playthrough | Passed — “Rescue confirmed” at tick 7,499 |

The 20 ms p95 target was **not** met and the final cold run still had a cold-cache scope-raising hitch; quality and resolution were kept rather than cutting effects. Slower stages are the east stop (~55 fps median) and the return (~53 fps median). There is no claim of sustained 60 fps on all hardware.

## Project layout

| Path | Contents |
|---|---|
| `game/` | Godot 4.7.2 project: gameplay scripts, scenes, shaders, models, 4K atlases, world data, audio, tests |
| `art/` | Asset-generation scripts (`crosswind.py`, `daylight.py`, `basin.py`, `supplies.py`, `forge.py`, `plume.py`), Blender masters in `field_kit/`, motion data and `Vesper.blend` |
| `bench/` | Asset/plan/thermal checks, native trace and input tools, recording/editing scripts |
| `dist/` | Local export output (not committed): `Saltwake.x86_64`, `Saltwake.pck`, `Play.sh`, licences |
| `README.md`, `PLAY.txt`, `PRODUCTION.md`, `BUILD_PROMPT.md` | Player guide, implementation record, research/build brief |
| `index.html`, `Saltwake.pdf`, `mission.json`, `assets.csv` | Original illustrated design brief, planning document, tuning seed and candidate asset register |

## Build notes, limits and credits

- **Limits:** all eleven characters share one rigged body and equipment set with different poses, timing and tint; crouch, turn and prone transitions are procedural and there is no cloth or facial simulation. Vehicle collision uses simplified shapes and timed convoy routes. Smoke is a real-time sampled 3D volume with baked directional light: it can show dithering or soft edges at high zoom and approximate transparency ordering; ambient dust, boot/tyre particles and small impacts remain particles. The optical model, shutter blur and exposure adaptation are stylised approximations. Only the stated Linux configuration and scripted checks have been exercised. See [PRODUCTION.md](PRODUCTION.md) for full implementation notes and limits.
- **Credits and licences:** original terrain, vehicles, gameplay, effects and sound. Locomotion adapted from Louis Riglet et al. (2024), CC0. Soldier Full Tactical Gear by DanlyVostok and FN Ballista Sniper Rifle by Yevhen Avramenko, both adapted under CC BY 4.0. Poly Haven geology, sky and surface textures under CC0. Barlow Condensed and IBM Plex Sans under SIL OFL 1.1; Godot Engine under MIT. Full attributions are in [game/credits.txt](game/credits.txt) and [art/README.md](art/README.md).
- **Planning references:** the illustrated [interactive design brief](index.html), [14-page PDF](Saltwake.pdf), [build specification](BUILD_PROMPT.md), [mission data](mission.json) and [candidate assets](assets.csv) document the original planning snapshot; their status descriptions predate the finished build. `python3 bench/check-plan.py` checks the proposed schedule, inventory and ideal geometry. Camera study inspired by [Leo’s demonstration](https://x.com/Leo_Elory/status/2136931844734251487) via [@threejs](https://x.com/threejs/status/2136982001748193474); the reference footage stays outside the game.