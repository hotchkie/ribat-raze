# Ribat Raze — 3D Asset & Art Manifest

All assets under `/workspace/ribat-raze/assets/` were built with **Blender 4.2.5 LTS** (`glTF 2.0 binary / .glb`, Y-up `export_yup=True`, embedded PBR materials & textures) and Python (`Pillow` + `numpy`) for direct drop-in import into **Godot 4**.

## Global Coordinate & Scale Conventions (Godot 4)
- **Unit scale:** `1.0 = 1 meter`
- **Up axis:** `+Y` (glTF Y-up)
- **Side-view gameplay plane:** Cannon fires along `+X` toward the fortress on the right; camera looks from `+Z` toward `-Z`.

---

## 1. Cannon Models (`assets/models/`)
| File | Dimensions (W×H×D m) | Origin Point | Forward Axis | Notes |
|---|---|---|---|---|
| `cannon_base.glb` | `1.44 × 0.99 × 1.44` | Bottom center `(0, 0, 0)` | `+X` (gold diamond front) | Trunnion pivot centers sit at **`(0, 0.85, 0)`**. Mount `cannon_barrel.glb` as a child node at `Vector3(0, 0.85, 0)`. |
| `cannon_barrel.glb` | `1.62 × 0.72 × 0.69` | **Trunnion pivot `(0, 0, 0)`** | `+X` (pitch `0°` = horizontal) | Rotate around local `Z` (`rotation.z = deg_to_rad(pitch_deg)`, positive = aim up). Muzzle tip is at `+1.12m` along barrel `+X`. |

---

## 2. Weapon Shells (`assets/models/`)
All 10 shells share identical conventions for clean projectile swapping:
- **Dimensions:** `~0.68m` long × `0.24m` diameter (`shell_bunker_buster` is `0.28m` dia; `shell_ap` is slender `0.19m` dia).
- **Origin:** Center of mass `(0, 0, 0)`.
- **Forward Axis:** `+X` (nose points `+X`, fins at `-X`). Align to velocity in Godot via `rotation.z = atan2(vel.y, vel.x)`.

Files:
1. `shell_standard.glb` — Olive-green body, brass bands & nose, 4 tail fins
2. `shell_he.glb` — Brass-olive body, glowing orange-amber explosive rings & tail core
3. `shell_ap.glb` — Slender dark-steel penetrator, silver needle nose, glowing purple sabot bands
4. `shell_incendiary.glb` — Crimson nose, polished brass casing, glowing fire-orange thermal rings
5. `shell_bunker_buster.glb` — Heavy stepped drill-nose bunker buster with 4 reinforced fins
6. `shell_smoke.glb` — Rounded slate-blue/silver finless smoke canister
7. `shell_emp.glb` — Electric-blue body with 3 glowing cyan electromagnetic coils
8. `shell_cluster.glb` — Segmented olive-gold canister with 3 brass sub-munition bands
9. `shell_thermite.glb` — Dark bronze/copper casing with glowing molten-orange thermite bands
10. `shell_flash.glb` — Compact gunmetal-silver finless canister with bright white-gold flash rings

---

## 3. Fortress Blocks & Props (`assets/models/`)
All structural rigid-body blocks have **centered origins `(0, 0, 0)`** to match Godot `BoxShape3D` / `CylinderShape3D` colliders directly without offset.

| File | Dimensions (X×Y×Z m) | Origin Point | Collider Hint |
|---|---|---|---|
| `block_mudbrick.glb` | `1.0 × 1.0 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(1, 1, 1)` |
| `block_adobe.glb` | `1.0 × 1.0 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(1, 1, 1)` |
| `block_stone.glb` | `1.0 × 1.0 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(1, 1, 1)` |
| `block_armor.glb` | `1.0 × 1.0 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(1, 1, 1)` |
| `block_bunker.glb` | `1.0 × 1.0 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(1, 1, 1)` |
| `beam_wood.glb` | `3.0 × 0.25 × 1.0` | Center `(0, 0, 0)` | `BoxShape3D(3.0, 0.25, 1.0)` |
| `pillar_wood.glb` | `0.30 × 2.0 × 0.30` | Center `(0, 0, 0)` | `BoxShape3D(0.3, 2.0, 0.3)` |
| `crate_wood.glb` | `0.75 × 0.75 × 0.75` | Center `(0, 0, 0)` | `BoxShape3D(0.75, 0.75, 0.75)` |
| `barrel_wood.glb` | `0.65 × 0.85 × 0.65` | Center `(0, 0, 0)` | `CylinderShape3D(r=0.32, h=0.85)` |
| `ladder_wood.glb` | `0.56 × 2.20 × 0.12` | **Bottom center `(0, 0, 0)`** | Decorative / light prop |
| `sandbag_wall.glb` | `1.20 × 0.68 × 0.42` | **Bottom center `(0, 0, 0)`** | `BoxShape3D(1.2, 0.68, 0.42)` at `y=0.34` |
| `banner_skull.glb` | `0.86 × 1.12 × 0.10` | **Top crossbar `(0, 0, 0)`** | Hangs downward to `y = -1.12` |

---

## 4. Rigged & Animated Fighters + Ghost (`assets/models/`)
- **Origin:** **Feet flush at `y = 0`** (`(0, 0, 0)`) so characters stand directly on fortress beams/floors.
- **Height:** `~1.82m` (including wrapped turban).
- **Forward Axis:** `+Z` (facing the side-view camera by default; rotate `rotation.y = deg_to_rad(-65)` to face toward the cannon on `-X`).
- **Armature Bones:** `Root`, `Hips`, `Chest`, `Head`, `Arm_L`, `Forearm_L`, `Arm_R`, `Forearm_R`, `Thigh_L`, `Shin_L`, `Thigh_R`, `Shin_R`.

| File | Variant | Embedded Animation Clips |
|---|---|---|
| `fighter_green.glb` | Forest-green turban & scarf, olive vest | `idle` (2.0s loop), `fall` (0.83s loop), `death` (1.0s once) |
| `fighter_purple.glb` | Royal-purple turban & scarf, dark vest | `idle`, `fall`, `death` |
| `fighter_tan.glb` | Desert-tan turban & scarf, khaki vest | `idle`, `fall`, `death` |
| `fighter_black.glb` | Charcoal-black turban & tactical gear | `idle`, `fall`, `death` |
| `ghost.glb` | Translucent glowing cyan-white rising ghost (`0.88m` tall, origin at bottom hem `y=0`) | `float` (1.0s loop) |

---

## 5. Seamless PBR Texture Sets (`assets/textures/`, 512×512 PNG)
Each set includes `<name>_albedo.png`, `<name>_normal.png`, and `<name>_roughness.png`:
- `mudbrick`, `adobe`, `wood`, `stone`, `armor_metal`, `bunker_concrete`, `desert_sand`, `banner_skull`

*(All textures are also packed directly inside the `.glb` files so Godot imports materials automatically, while standalone PNGs remain available for terrain, decals, or custom Godot `StandardMaterial3D` shaders.)*

---

## 6. UI Icons & Weapon Thumbnails (`assets/ui/`, 256×256 transparent PNG)
- **HUD Icons:** `coin_dinar.png`, `gem_aqeeq.png`, `rank_shield.png`, `skull_icon.png`, `armor_shield.png`, `heart_life.png`
- **3D-Rendered Weapon Thumbnails:** `weapon_standard.png`, `weapon_he.png`, `weapon_ap.png`, `weapon_incendiary.png`, `weapon_bunker_buster.png`, `weapon_smoke.png`, `weapon_emp.png`, `weapon_cluster.png`, `weapon_thermite.png`, `weapon_flash.png`

---

## 7. Cycles Rendered Previews (`assets/previews/`)
- `cannon_preview.png`
- `shells_preview.png`
- `fortress_props_preview.png`
- `fighters_preview.png`
