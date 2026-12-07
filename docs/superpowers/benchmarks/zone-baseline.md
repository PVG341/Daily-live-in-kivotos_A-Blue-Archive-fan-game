# Báo cáo Đo Hiệu năng Gốc Hub Zones (Baseline Profiler)

* **Ngày đo:** 2026-12-08 04:03:01
* **Chế độ chạy:** headless
* **Engine:** Godot 4.7.2-stable (official)
* **Ngân sách mục tiêu (Spec §5.5):** `TIME_PROCESS <= 16.0 ms` (tốt `<= 8.0 ms`), `Orphan Nodes == 0`, chênh lệch Static RAM vòng 1 → vòng 3 `<= 15.0 MB`.

## 1. Số đo từng Zone theo Preset (`LOW` & `MEDIUM`)

| Zone | Preset | Cap (Zone / Eff) | Visitors | `TIME_PROCESS` Avg (ms) | `TIME_PROCESS` Peak (ms) | FPS Avg | Static RAM (MB) | Nodes | Draw Calls | Primitives | Post-Free Orphans |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `schale_building` | `LOW` | 8 / 3 | 2 | 7.951 | 27.037 | 22.2 | 121.22 | 948 | 0.0 | 0 | 0 |
| `schale_building` | `MEDIUM` | 8 / 5 | 2 | 8.183 | 22.890 | 37.4 | 121.31 | 948 | 0.0 | 0 | 0 |
| `schale_office` | `LOW` | 6 / 3 | 2 | 8.193 | 25.916 | 27.2 | 120.13 | 859 | 0.0 | 0 | 0 |
| `schale_office` | `MEDIUM` | 6 / 5 | 2 | 7.948 | 23.989 | 52.4 | 120.25 | 859 | 0.0 | 0 | 0 |
| `abydos_academy` | `LOW` | 5 / 3 | 3 | 7.834 | 23.547 | 23.4 | 180.63 | 952 | 0.0 | 0 | 0 |
| `abydos_academy` | `MEDIUM` | 5 / 5 | 4 | 7.575 | 22.890 | 17.6 | 186.71 | 992 | 0.0 | 0 | 0 |
| `millennium_tower` | `LOW` | 5 / 3 | 1 | 8.317 | 21.792 | 51.2 | 195.77 | 777 | 0.0 | 0 | 0 |
| `millennium_tower` | `MEDIUM` | 5 / 5 | 1 | 8.839 | 54.417 | 34.0 | 195.92 | 777 | 0.0 | 0 | 0 |
| `trinity_campus` | `LOW` | 5 / 3 | 2 | 8.462 | 52.797 | 2.0 | 214.96 | 845 | 0.0 | 0 | 0 |
| `trinity_campus` | `MEDIUM` | 5 / 5 | 2 | 8.026 | 36.515 | 2.0 | 215.03 | 845 | 0.0 | 0 | 0 |
| `gehenna_district` | `LOW` | 5 / 3 | 2 | 7.680 | 20.703 | 14.8 | 235.55 | 837 | 0.0 | 0 | 0 |
| `gehenna_district` | `MEDIUM` | 5 / 5 | 2 | 7.937 | 21.010 | 54.5 | 235.62 | 837 | 0.0 | 0 | 0 |

## 2. Chu kỳ Chuyển cảnh Lặp lại (`schale_building -> abydos_academy -> millennium_tower -> trinity_campus -> gehenna_district -> schale_building` × 3)

* **Static RAM trước chu kỳ:** `223.34 MB`
* **Static RAM sau khi dọn scene cuối:** `236.82 MB`
* **Chênh lệch Static RAM (Cuối vòng 1 → Cuối vòng 3):** `0.47 MB` (ngưỡng `<= 15.0 MB`)
* **Max Orphan Nodes toàn chu kỳ:** `0` (bắt buộc `== 0`)

| Vòng | Static RAM Cuối vòng (MB) | Node Count | Orphan Nodes |
|---:|---:|---:|---:|
| 1 | 250.09 | 994 | 0 |
| 2 | 250.09 | 994 | 0 |
| 3 | 250.56 | 994 | 0 |

## 3. Ghi chú Môi trường Đo

* Ở chế độ `--headless`, GPU không rasterize nên `Draw Calls` và `Primitives` bằng `0`; chạy `godot -s tests/bench_zone_baseline.gd` trên máy có cửa sổ đồ họa để bổ sung số đo GPU/FPS thực địa.
* Trần học sinh mỗi zone đã chuẩn hóa trong `WorldMapCatalog`: `schale_building = 8`, `schale_office = 6`, `abydos_academy = 5`, `millennium_tower = 5`, `trinity_campus = 5`, `gehenna_district = 5`, kết hợp `mini(SettingsManager.max_active_students, zone_cap)`.
