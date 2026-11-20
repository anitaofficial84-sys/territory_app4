# Territory — Kingdom Prototype

This is an isolated Unity prototype for the Kingdom experience. It does not replace the Flutter app and does not modify the Home, Record, or existing Territory screens.

## Engine

- Unity **6000.3 LTS** (Unity 6.3 LTS)
- Android target: ARM64, Vulkan or OpenGL ES 3
- No third-party packages in this first prototype

Unity 6.3 LTS is selected as the current LTS baseline. See the official [Unity release support page](https://unity.com/releases/unity-6/support).

## Prototype scope (Phase 1)

- Runtime-generated kingdom terrain and a small original royal capital
- Castle keep, towers, perimeter walls, gate, roads, houses and farm plots
- Aerial orbit camera with touch/mouse rotation and pinch/scroll zoom
- Toggle between kingdom overview and a low ground-level camera
- Select a structure type and tap/click an empty land cell to place it
- Simple on-screen building count and placement feedback

This is a **gameplay prototype**, not final art. All structures are assembled from original Unity primitives and procedural meshes; no third-party game assets or copied game layouts are used.

## Open and run

1. Install Unity Hub and Unity **6000.3 LTS** with the Android Build Support module.
2. Open this folder as a Unity project.
3. In Unity, choose **Territory → Build Kingdom Prototype Scene**.
4. Open `Assets/Scenes/KingdomPrototype.unity` if it is not already open.
5. Press Play to test in the Editor.

For an Android build, switch the platform to Android and select ARM64. The current Flutter APK workflow does not build this Unity project; Unity integration is deliberately postponed until the standalone prototype is validated.

## Important architecture boundary

The current Flutter app remains the owner of GPS recording and captured-cell data. This Unity prototype uses a temporary 9×9 test land grid. A later phase will define a versioned data contract and send only confirmed captured-cell records into Unity. Do not duplicate GPS capture logic inside Unity.

## Not included yet

- Real GPS or live territory sync
- Persistent building saves
- Final custom 3D art, animations, economy or population simulation
- Online accounts, multiplayer or combat systems
- Embedding Unity inside Flutter

Those features are intentionally deferred until the mobile prototype's frame rate, memory use, camera controls and integration path are verified.
