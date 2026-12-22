# BODYCAM 10-31 — Realism pass

Godot 4.3, Android-first, landscape body-camera FPS prototype. The project keeps the original mission flow and touch controls while replacing the placeholder-heavy presentation with PBR surfaces, detailed props, a proper low-LOD patrol vehicle and service pistol, rigged animated characters, layered sound effects and a lighter mobile render setup.

## What changed

- **Real 3D assets at build time:** the asset bootstrap downloads a CC0 patrol sedan (5,517 triangles, LOD2) and a CC0 service pistol (3,580 triangles, LOD1), plus rigged characters that include Idle/Walk/Run animation clips.
- **Animated people:** the officer asset is a tactical soldier model; suspects use casual and business clothing variants. These assets use skinned meshes and embedded animation clips rather than static mannequins.
- **Surface detail:** six hand-authored, deterministic PBR fallback materials ship in the project (diffuse, normal and roughness maps). Optional Poly Haven CC0 textures can replace them during the build.
- **Audio:** original layered 48 kHz / 16-bit PCM effects replace the old simple beeps. They are synthesized in code, not 8-bit chiptune sounds or AI-generated audio. They are not field recordings.
- **Mobile rendering:** GL Compatibility, 2× MSAA, a 60–90 FPS refresh-aware cap, 60 Hz physics, restrained shadows and no costly glow pass. Actual FPS depends on the phone, temperature, Android power mode and driver.
- **Gameplay polish:** improved weapon slide/recoil, muzzle flash, shell casing, temporary impact marks, body-camera timestamp, better approach/porch/road dressing and distance-aware emergency lights.

The external models are downloaded by `tools/fetch_assets.py` when the build runner has internet access. The game retains procedural fallbacks if a download is unavailable.

## Run in Godot

1. Install Godot **4.3**.
2. Open `project.godot` from the extracted folder.
3. Run the project in landscape mode. On Android, use the touch controls: left side to move, right side to look, and the on-screen buttons for fire, reload, crouch, aim and door interaction.

## Generate local fallback assets

The checked-in texture maps and WAV files are already ready to use. To regenerate them:

```bash
python3 -m pip install numpy scipy pillow
python3 tools/make_fallback_textures.py
python3 make_sounds.py
```

To try optional downloaded assets:

```bash
python3 tools/fetch_assets.py
```

## Android APK build

A GitHub Actions workflow is included at `.github/workflows/build.yml`. After the project is pushed to a GitHub repository, open **Actions → Android APK** and run the workflow (or push a commit). The resulting debug APK is uploaded as `bodycam-10-31-android-arm64`.

For a new public repository from Termux, install Git and GitHub CLI, extract this ZIP to a folder (for example `~/bodycam`), then run:

```bash
pkg install git gh
cd ~/bodycam
bash publish_to_github.sh bodycam-10-31-realism
```

The script authenticates with GitHub CLI, creates the new public repository and pushes the project. Then open the repository's **Actions** tab to build the APK. The APK workflow is configured but has **not been executed in this workspace**; a successful build is not claimed until GitHub Actions finishes.

## Notes

- This is a realism and performance pass, not a promise of locked 90 FPS. The Redmi 13C's 90 Hz display does not guarantee that the GPU can render every frame at 90 FPS; the engine follows the refresh rate up to 90 and should be profiled on the device.
- The tactical officer model is a soldier asset, not a region-specific police uniform. Model variations and a proper police-specific animated rig remain future art tasks.
- For accurate recorded weapon Foley, ambience and footsteps, replace the procedural WAVs with separately licensed field recordings. The current pack intentionally avoids retro 8-bit effects.
- Read `THIRD_PARTY_NOTICES.md` before redistributing the project.
