# BODYCAM — Baku Realism

Android-first first-person 3D prototype built with Godot 4.3.

## Current build
- First-person movement, mouse look, sprint and jump.
- Procedural urban street blockout with buildings, windows, road markings and filmic sky/fog.
- First-person sidearm blockout, recoil and raycast firing.
- On-screen bodycam-style recording/time/FPS overlay.
- Godot Compatibility renderer selected for wider Android GPU support.

## Run
Open this repository in Godot 4.3 and run `main.tscn`.

## Android
The included GitHub Actions workflow attempts an ARM64 Android debug export. It is not considered verified until the workflow succeeds and the APK is tested on a device.

## Performance
No fixed FPS is guaranteed. Frame rate depends on the phone, thermal state, graphics driver and scene complexity. This is currently a procedural prototype, not a finished photorealistic game. Rigged character animations, production weapon/vehicle models, texture packs and recorded audio are still required for the next art pass.
