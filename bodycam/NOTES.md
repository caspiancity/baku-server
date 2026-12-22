# Developer notes

- Engine: Godot 4.3, GDScript, Android export preset `Android`.
- Renderer: GL Compatibility for broad Android support.
- Scene composition and core gameplay remain in `main.gd`; `main.tscn` launches it.
- `tools/make_fallback_textures.py` creates deterministic diffuse/normal/roughness maps. Generated maps are committed so offline builds are not textureless.
- `make_sounds.py` creates original layered 48 kHz / 16-bit PCM sounds. These are synthesized, not 8-bit tones or field recordings.
- `tools/fetch_assets.py` downloads optional PBR maps and pinned GLB models. If a download fails, the game uses the procedural local fallback.
- The rigged Vinish people assets carry Idle/Walk/Run clips inside each GLB. `animate()` switches between those clips and moves NPCs in world space.
- Tevy patrol-car and pistol assets are reduced LOD variants to fit a mobile triangle budget.
- `.github/workflows/build.yml` imports resources, attempts the optional downloads and exports a debug arm64 APK.

## Known limitations

- The tactical officer GLB is a generic woodland-camouflage soldier, not a police-specific uniform.
- The sound effects are procedural, not true-world recordings.
- The Android workflow has not been executed from this workspace; inspect Actions logs for engine/import/export errors before distributing an APK.
- FPS and thermals must be profiled on a physical device. The code caps to the reported refresh rate (maximum 90 FPS) but cannot guarantee it.
