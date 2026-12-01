---
name: blender-to-godot-pipeline
description: >-
  Blender to Godot 4.7 3D asset optimization and export pipeline: unit scale (1m = 1 unit),
  applying transforms, Blender Z-up/-Y-forward to Godot +Y-up/-Z-forward orientation,
  polygon reduction (Decimate, Merge by Distance, interior face culling, LOD/collision proxies),
  and PBR/Cel-Shader material handoff via glTF 2.0 (.glb). Use when modeling, optimizing,
  or importing 3D buildings, furniture, props, or character meshes from Blender into this
  Godot 4.7 project (e.g., Schale Building, furniture, students).
---

# Blender to Godot 4.7 Pipeline

Ensure every `.glb` / `.gltf` exported from Blender imports into Godot 4.7 at the exact world scale, upright orientation, clean collision bounds, tight polygon budget, and compatible cel-shaded / PBR materials.

> **Pair with:** Read `create-game-assets` (`references/three-d-pipeline.md`), `godot-3d-essentials`, `performance-optimization`, and `godot-shaders` when tuning materials or draw calls in-engine.

---

## 1. Unit Scale & Transforms (Before Modeling or Exporting)

- **Scene Units:** Blender **Metric**, `Unit Scale = 1.0` (`1 Blender meter = 1 Godot unit`).
  - Sensei Hub eye height ~ `1.6m` (`1.6 units`); standard doorway width `1.2m–1.6m`, ceiling height `3.2m–4.0m`; RTS Chibi characters ~ `1.0–1.2` units tall.
- **Origin & Pivot (`Object Mode`):**
  - Characters, furniture, doors, props on floors: place origin at **bottom-center (`Z = 0`)** so placing at `y = 0` in Godot never sinks or floats.
  - Hinged doors/gates: place origin cleanly on the **hinge vertical edge**.
- **Mandatory Transform Freeze:**
  - Before exporting, select all export meshes -> `Ctrl + A` -> **Rotation & Scale** (verify Scale = `(1.0, 1.0, 1.0)`, Rotation = `(0°, 0°, 0°)` in the `N` side panel). Unapplied negative scale flips face normals inside-out in Godot.

---

## 2. Coordinate System & Axis Conversion

- **Blender:** `+Z` Up, `-Y` Forward, `+X` Right.
- **Godot 4:** `+Y` Up, `-Z` Forward, `+X` Right.
- **Facing Convention in Blender:** Build characters, doors, cameras, and building facades facing **`-Y`** in Blender.
- **glTF 2.0 Export Setting (`File -> Export -> glTF 2.0 (.glb)`):**
  - Keep **Format:** `glTF Binary (.glb)`.
  - Under **Transform**, ensure **`+Y Up`** is **checked** (default). Blender automatically maps `-Y forward / +Z up` cleanly to Godot `-Z forward / +Y up` without needing manual 90° hacks inside `.tscn` files.

---

## 3. Polygon Optimization & Clean Topology

Keep geometry budgets tuned for our target low-end compatibility scaler (`SettingsManager`):

| Asset Category | Target Triangle Budget | Key Optimization |
|---|---|---|
| **Small Hub Prop / Pickable** | 150 – 800 tris | Remove unseen underside faces, bevel via normal smoothing instead of high segments |
| **Furniture / Desk / Console** | 800 – 3,500 tris | Keep sharp edges via Auto Smooth (`Shade Smooth by Angle`), merge planar faces |
| **Chibi Combat Character** | 2,500 – 6,000 tris | 2–3 edge loops per joint; no high-subdiv cloth sims baked as raw geometry |
| **1:1 Student Model (Intimacy)** | 12,000 – 25,000 tris | Clean quad deformation loops around face/shoulders/elbows |
| **Schale Building / Architecture** | 15,000 – 45,000 tris (modular chunks) | Split outer facade / floors (`FloorVisibilityZone`), delete hidden interior faces, instance shared pillars |

### Blender Cleanup Checklist
1. **Disable/Lower Subdivision Surface:** Never leave render-level `Subsurf >= 2` active on export unless intentionally baked.
2. **Edit Mode -> `A` -> `M` -> Merge by Distance** (`0.0005m`) to weld duplicate vertices.
3. **Remove Hidden Interior Geometry:** Delete faces buried inside walls, floor bottoms, or furniture backs that the camera can never see.
4. **Controlled Reduction (`Decimate` Modifier):** Prefer **`Planar`** (`Max Angle 3°–5°`) for architectural blocks/Schale walls first, and **`Collapse`** carefully on organic rocks/props while inspecting silhouette & UVs.
5. **Normals Check:** Turn on **Viewport Overlays -> Face Orientation**; every visible face must be **Blue**. Select any **Red** faces -> `Edit Mode` -> `Shift + N` (Recalculate Outside).

---

## 4. Godot Auto-Collision & Floor Visibility Naming Suffixes

Export lightweight collision hulls directly inside `.glb` using Godot 4's importer naming suffixes (never use high-poly render meshes as Trimesh collision for movable bodies or complex architecture):

| Suffix in Blender Object Name | Godot Import Result | Use For |
|---|---|---|
| `<name>-colonly` | `StaticBody3D` + trimesh `CollisionShape3D` (hidden visually) | Invisible simplified wall/floor/stairway blockers for `SenseiController` |
| `<name>-convcolonly` | `StaticBody3D` + fast convex hull collider (hidden) | Simplified convex blockers for pillars, desks, bunkers |
| `<name>-col` | Visual mesh + `StaticBody3D` collider | Simple architectural slabs / boxy walls that double cleanly as collision |
| `<name>-noimp` | Excluded from `.glb` runtime import | Blender reference images, Boolean cutter objects, light helpers |

---

## 5. Materials, Textures & Cel-Shading Handoff

- **Shared Materials -> Fewer Draw Calls:** Give objects sharing one look the exact same Blender material datablock so Godot batches surfaces.
- **glTF-Compatible Nodes Only:** Drive `Base Color`, `Roughness`, `Metallic`, `Normal Map` directly into **Principled BSDF**. Avoid Blender procedural noise shaders (`Noise Texture -> ColorRamp -> Mix`) without baking them to textures — glTF only exports `Image Texture`s and scalar PBR values.
- **Channel Packing & Texture Sizes:**
  - Small props / furniture: `512×512` or `1024×1024` `.png` / `.webp`.
  - Schale Building architectural trim sheets / atlases: `1024×1024` or `2048×2048` shared across floors.
- **Integrating Project Toon Shaders (`shaders/cel_toon_shader.gdshader` & `outline_shader.gdshader`):**
  1. Export clean `Base Color` textures and sharp `Roughness` values (`>= 0.7` matte Anime look) inside the `.glb`.
  2. In Godot, either double-click the `.glb` -> **Actions -> Extract Materials** (or assign an **External Material** override in the Advanced Import Settings) so surfaces use `ShaderMaterial` backed by `res://shaders/cel_toon_shader.gdshader` with `next_pass = res://shaders/outline_shader.gdshader`.

---

## 6. Export Settings & Godot Verification Checklist

### Blender glTF 2.0 (`.glb`) Recommended Flags
- **Include:** `Selected Objects` (or visible collection), keep `Custom Properties` off unless needed.
- **Transform:** `+Y Up` **ON**.
- **Data -> Mesh:** `Apply Modifiers` **ON**, `UVs` **ON**, `Normals` **ON** (turn `Vertex Colors` OFF unless used by shader to save VRAM).
- **Data -> Material:** `Export`.
- **Animation:** Only enable when exporting rigged characters / animated doors; enable `Bake Animation` + `Optimize Animation Size`.

### In-Godot Validation (After Dropping `.glb` in `res://assets/`)
1. Instantiate in a test scene alongside `player_sensei.tscn` or check via headless `godot-3d-essentials` scene checker.
2. Confirm `Scale = (1, 1, 1)`, doorway clearance >= `1.4 units` wide and `2.5 units` tall, floor collider aligned at `y = 0`.
3. Inspect with `SettingsManager` quality presets (`LOW` / `MEDIUM` / `HIGH`) to confirm outlines, shadows, and FPS remain stable.
