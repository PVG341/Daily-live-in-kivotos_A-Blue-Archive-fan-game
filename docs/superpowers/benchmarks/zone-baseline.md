# Báo cáo Đo Hiệu năng Gốc Hub Zones (Baseline Profiler)

* **Ngày đo:** 2026-12-09 02:14:08
* **Chế độ chạy:** headless
* **Engine:** Godot 4.7.2-stable (official)
* **Ngân sách mục tiêu (Spec §5.5):** `TIME_PROCESS <= 16.0 ms` (tốt `<= 8.0 ms`), `Orphan Nodes == 0`, chênh lệch Static RAM vòng 1 → vòng 3 `<= 15.0 MB`.

## 1. Số đo từng Zone theo Preset (`LOW` & `MEDIUM`)

| Zone | Preset | Cap (Zone / Eff) | Visitors | `TIME_PROCESS` Avg (ms) | `TIME_PROCESS` Peak (ms) | FPS Avg | Static RAM (MB) | Nodes | Draw Calls | Primitives | Post-Free Orphans |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `schale_building` | `LOW` | 8 / 3 | 2 | 6.891 | 7.277 | 2.0 | 119.59 | 930 | 0.0 | 0 | 0 |
| `schale_building` | `MEDIUM` | 8 / 5 | 2 | 6.900 | 7.592 | 73.0 | 119.66 | 930 | 0.0 | 0 | 0 |
| `schale_office` | `LOW` | 6 / 3 | 2 | 6.895 | 7.600 | 85.0 | 118.34 | 841 | 0.0 | 0 | 0 |
| `schale_office` | `MEDIUM` | 6 / 5 | 2 | 6.900 | 7.694 | 100.4 | 118.45 | 841 | 0.0 | 0 | 0 |
| `abydos_academy` | `LOW` | 5 / 3 | 3 | 6.896 | 7.473 | 77.9 | 163.83 | 959 | 0.0 | 0 | 0 |
| `abydos_academy` | `MEDIUM` | 5 / 5 | 5 | 6.891 | 7.566 | 62.0 | 190.15 | 1051 | 0.0 | 0 | 0 |
| `millennium_tower` | `LOW` | 5 / 3 | 1 | 6.897 | 7.290 | 83.9 | 198.31 | 777 | 0.0 | 0 | 0 |
| `millennium_tower` | `MEDIUM` | 5 / 5 | 1 | 6.900 | 7.621 | 103.0 | 198.45 | 777 | 0.0 | 0 | 0 |
| `trinity_campus` | `LOW` | 5 / 3 | 1 | 6.895 | 7.250 | 112.0 | 214.49 | 804 | 0.0 | 0 | 0 |
| `trinity_campus` | `MEDIUM` | 5 / 5 | 1 | 6.895 | 7.457 | 77.0 | 214.52 | 804 | 0.0 | 0 | 0 |
| `gehenna_district` | `LOW` | 5 / 3 | 2 | 6.900 | 7.397 | 77.0 | 235.93 | 837 | 0.0 | 0 | 0 |
| `gehenna_district` | `MEDIUM` | 5 / 5 | 2 | 6.895 | 7.299 | 77.0 | 235.98 | 837 | 0.0 | 0 | 0 |

## 2. Chu kỳ Chuyển cảnh Lặp lại (`schale_building -> abydos_academy -> millennium_tower -> trinity_campus -> gehenna_district -> schale_building` × 3)

* **Static RAM trước chu kỳ:** `223.56 MB`
* **Static RAM sau khi dọn scene cuối:** `237.10 MB`
* **Chênh lệch Static RAM (Cuối vòng 1 → Cuối vòng 3):** `0.47 MB` (ngưỡng `<= 15.0 MB`)
* **Max Orphan Nodes toàn chu kỳ:** `0` (bắt buộc `== 0`)

| Vòng | Static RAM Cuối vòng (MB) | Node Count | Orphan Nodes |
|---:|---:|---:|---:|
| 1 | 250.61 | 976 | 0 |
| 2 | 250.61 | 976 | 0 |
| 3 | 251.08 | 976 | 0 |

## 3. Ghi chú Môi trường Đo

* Ở chế độ `--headless`, GPU không rasterize nên `Draw Calls` và `Primitives` bằng `0`; chạy `godot -s tests/bench_zone_baseline.gd` trên máy có cửa sổ đồ họa để bổ sung số đo GPU/FPS thực địa.
* Trần học sinh mỗi zone đã chuẩn hóa trong `WorldMapCatalog`: `schale_building = 8`, `schale_office = 6`, `abydos_academy = 5`, `millennium_tower = 5`, `trinity_campus = 5`, `gehenna_district = 5`, kết hợp `mini(SettingsManager.max_active_students, zone_cap)`.
