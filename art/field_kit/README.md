# Saltwake · soldier and rifle assets

These are adaptations for the playable 0.4.0 release. Both artists released their models under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). The [source register](sources.json) records the original pages, model IDs and changes. [Credits](../../game/credits.txt) also ship with the game. Keep the artist, source, licence and modification notices with the models and derivative work. The artists have not endorsed this project.

| Original model | Artist | Adapted file | Triangles | Dimensions in game |
| --- | --- | --- | ---: | --- |
| [Soldier Full Tactical Gear (LowPolyGameReady)](https://sketchfab.com/3d-models/soldier-full-tactical-gear-lowpolygameready-850593a8c7114c188395ba1849a66eb9) | DanlyVostok | [Operator.blend](Operator.blend) | 84,154 | 1.827 m sole to helmet, bind pose |
| [FN Ballista Sniper Rifle](https://sketchfab.com/3d-models/fn-ballista-sniper-rifle-49aa8bfa6efb4f0798708540cd4c9f4a) | Yevhen Avramenko | [Ballista.blend](Ballista.blend) | 72,413 | 1.381 m along local +X |

## Editing

Open the masters in Blender 5.3.1. Keep `art/field_kit/` and `game/models/kit/` in their original relative positions. Each master references three atlases via `//../../game/models/kit/`. The GLBs carry geometry, tangent data, UVs and material slots. The operator also carries the skin and bind pose. In Godot, [field_rig.gd](../../game/models/kit/field_rig.gd) supplies the textures and [surface.gdshader](../../game/models/kit/surface.gdshader) adds uniform tint and lens response. A bare GLB viewer will show placeholder shading. Use [the release captures](../../qa/kit/README.md) to judge in-game colour.

- **Operator:** removed the importer helper and source animation. Consolidated the outfit, helmet, utility pouches, gloves, boots and eyewear. Remapped weights to a ground root and 47 deform bones including both hands and 30 finger joints. The script limits influences to four per vertex and normalises them. It preserves split edges for UVs and shading. Desert fabric variation, a replacement insignia and a perforated mask are baked into the colour map.
- **Ballista:** levelled the tilted assembly, combined the pieces and set a new pivot. In Godot the rear lens is at (−0.160, 0.102, 0) m, with +X forward. The eye marker is 74 mm behind it. The game uses the existing abstract interaction rules. The visual prop has a separate transform so it can be raised, stowed or released.
- **Maps:** 4096 × 4096 per atlas with padded tiles. Base colour uses sRGB. Normal and material maps are linear. In the material map, red is constant, green is roughness and blue is metallic. Original map sizes vary by part. Four thousand pixels span the entire atlas, including the smaller accessory tiles.

## Reproduction

The baked files, masters, motion excerpts and Godot project are included. Building and playing the release require no Sketchfab connection or Blender tools. `python3 bench/check-assets.py` validates GLB dimensions and attributes, the exported skin weights, names, mesh counts, credits, recorded reviews and checksums.

To repeat the Blender audit in a working copy on the authoring workstation, use the locally installed `blender-asset-qa`, `blender-game-optimization` and `blender-character-rigging` script directories under `~/.config/opencode/skills/`. Those tools are external dependencies for `audit.py`. Add `export` after `qa` to rewrite the runtime GLBs, or `shots` for the review sheets. Reimport, examine the results and update the asset manifest deliberately after any changes.

```sh
for model in Operator Ballista; do
  blender --background --factory-startup -t 3 --disable-autoexec "art/field_kit/$model.blend" \
    --python-exit-code 1 -P art/field_kit/audit.py -- qa
done
```

Recreating the adaptation from the original downloads is optional. The 66 raw packed maps are omitted from the packages. The scripts expect the original Blender Sketchfab imports, preserving object, material and packed image names. With each imported scene saved separately as `soldier.blend` and `rifle.blend` in a temporary folder, `extract.py` writes the rest geometry and maps; `atlas.py` creates the two mapped layouts using Pillow and NumPy; `fit.py` rebuilds the masters. These commands overwrite the derived files in a working copy:

```sh
src=/absolute/path/to/original/imports
for role in soldier rifle; do
  blender -b --factory-startup -t 3 --disable-autoexec "$src/$role.blend" --python-exit-code 1 \
    -P art/field_kit/extract.py -- "$src" "$role"
done
python3 art/field_kit/atlas.py "$src"
for role in soldier rifle; do
  blender -b --factory-startup -t 3 --disable-autoexec "$src/$role-geometry.blend" --python-exit-code 1 \
    -P art/field_kit/fit.py
done
```

Different Sketchfab revisions or importer naming can require changes to the slot and bone maps. The accepted source mesh warnings and the rifle’s triangle budget are detailed in the [release review](../../qa/kit/README.md).
