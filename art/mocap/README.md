# Optical motion for the scout and convoy crew

Saltwake 0.3.0 uses walking and running trajectories from **Louis Riglet, Corentin Delphin, Lauranne Claquesin, Baptiste Orliac, Paul Ornetti, Davy Laroche and Mathieu Gueugnon (2024)**, *3D motion analysis dataset of healthy young adult volunteers walking and running on overground and treadmill*, [Figshare v1](https://doi.org/10.6084/m9.figshare.25592865.v1). The [versioned metadata](https://api.figshare.com/v2/articles/25592865/versions/1) identifies the dataset as [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The [methods paper](https://doi.org/10.1038/s41597-024-03420-y) describes the 18-camera Vicon system, 63 reflective markers and 100 Hz recordings. The game credits the data authors separately from the original character and equipment.

## Which samples went into the game?

All four postprocessed trials come from AJ026, session 1, on the treadmill. [sources.json](sources.json) records the ZIP member names and byte offsets, file sizes, licence, date, CSV digests and SHA-256 of the **decompressed** JSON excerpts. Each local excerpt spans 55.00–68.00 s inclusive: 1,301 samples of time plus 22 three-dimensional tracks, with strike and foot-off events from 56 s up to 67 s. The extra samples support filtering and blending across the loop. The times below are the five left-foot strikes delimiting four consecutive strides. Speed is the game's blend point.

| Excerpt | Source trial | Left strikes (s) | Game speed (m/s) |
| --- | --- | --- | ---: |
| [walk](walk.json.gz) | Comfortable walk | 58.74, 60.00, 61.24, 62.50, 63.75 | 1.14 |
| [brisk](brisk.json.gz) | Fast walk | 58.44, 59.44, 60.44, 61.43, 62.44 | 2.10 |
| [jog](jog.json.gz) | Comfortable run | 58.46, 59.24, 60.01, 60.77, 61.52 | 3.62 |
| [run](run.json.gz) | Fast run | 58.46, 59.20, 59.94, 60.66, 61.38 | 6.20 |

## How the motion reaches the character

1. [acquire.py](acquire.py) selects bilateral hip, knee, ankle, shoulder and elbow centres, heel, toe, two wrist points and two head points per side. It keeps the numerical tracks and foot events. The source archive, full CSVs and videos stay out of the game and source distribution.
2. [bake.py](bake.py) converts millimetres to metres in the model frame (+X right, +Y up, −Z forward), scales to a 0.83 m leg, and removes slow treadmill drift. It aligns the two measured half-steps, maps each boot's support and swing time separately, and fits the reach to the character. A short crossfade at the wrap and a periodic smoothing pass blend the last stride back into the first. Each leg keeps its own measured path.
3. [locomotion.dat](../../game/models/locomotion.dat) stores little-endian float32 values. Four header values encode format 3, 96 samples/stride, four strides/clip and 32 channels/sample. The four clips follow in table order. Channels 0–10 describe root translation and pelvis, chest and head rotation; 11–15 describe elbow, wrist and torso movement. Channels 16–23 and 24–31 hold left and right ankle paths, boot angles, knee offsets and toe lift. The file is 196,624 bytes.
4. [locomotion.gd](../../game/models/locomotion.gd) shares that data among characters, advances each actor by distance travelled and interpolates between adjacent speeds. [person.gd](../../game/models/person.gd) adapts the limbs to the terrain, locks the planted foot in mid-stance and adjusts the elbows and rifle carry with measured motion. The controller sets position and timing. No network or Python is required at runtime.

The recordings cover ordinary forward strides from one participant. Crouching, strafing, backing up and carrying equipment adapt those strides. Grip, aim, reload, idle, turning in place and sitting use the game's pose solver. Falling uses Jolt. See the [in-engine tests and captures](../../qa/mocap/README.md).

## Reproduce the bake offline

Run from the project root with NumPy and SciPy. The release used Python 3.13.12, NumPy 2.3.5 and SciPy 1.16.3. The temporary output below leaves the game data intact.

```sh
set -e
work=$(mktemp -d)
python3 art/mocap/bake.py "$work/locomotion.dat"
cmp "$work/locomotion.dat" game/models/locomotion.dat
python3 bench/check-assets.py
```

Expected SHA-256: `f679a25adb568f0ee01b9bcc2bf9173cc2c580fb61f386d2faecb1dbc7e46560`. Running the baker without an output path replaces the game's file. Review any changes before updating [the runtime checksums](../runtime.sha256).

## Optional source refresh

Use Python 3.11+ and `requests` with an empty scratch directory or an existing CSV cache. This step is independent of the offline bake. The downloader requires exact HTTP 206 byte ranges and checks each ZIP header and the decompressed CSV digest. It requests about 60 MiB of compressed members from the 30,376,071,035-byte archive. Allow about 270 MiB for the extracted CSVs. If the server changes the archive, stop and review the version and hashes.

```sh
set -e
scratch=$(mktemp -d)
python3 art/mocap/acquire.py "$scratch"
for clip in walk brisk jog run; do
    gzip -dc "$scratch/$clip.json.gz" > "$scratch/$clip.json"
    gzip -dc "art/mocap/$clip.json.gz" | cmp - "$scratch/$clip.json"
done
```
