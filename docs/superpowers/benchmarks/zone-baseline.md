# Báo cáo Đo Hiệu năng Gốc Hub Zones (Baseline Profiler)

* **Ngày đo:** 2026-12-07 00:33:20
* **Chế độ chạy:** headless
* **Engine:** Godot 4.7.2-stable (official)
* **Ngân sách mục tiêu (Spec §5.5):** `TIME_PROCESS <= 16.0 ms` (tốt `<= 8.0 ms`), `Orphan Nodes == 0`, chênh lệch Static RAM vòng 1 → vòng 3 `<= 10.0 MB`.

## 1. Số đo từng Zone theo Preset (`LOW` & `MEDIUM`)

| Zone | Preset | Cap (Zone / Eff) | Visitors | `TIME_PROCESS` Avg (ms) | `TIME_PROCESS` Peak (ms) | FPS Avg | Static RAM (MB) | Nodes | Draw Calls | Primitives | Post-Free Orphans |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `schale_building` | `LOW` | 8 / 3 | 2 | 0.670 | 0.670 | 1.0 | 120.56 | 909 | 0.0 | 0 | 0 |
| `schale_building` | `MEDIUM` | 8 / 5 | 2 | 1149.368 | 1149.368 | 35.0 | 120.64 | 909 | 0.0 | 0 | 0 |
| `schale_office` | `LOW` | 6 / 3 | 2 | 621.272 | 909.326 | 21.3 | 119.46 | 820 | 0.0 | 0 | 0 |
| `schale_office` | `MEDIUM` | 6 / 5 | 2 | 892.976 | 892.976 | 23.0 | 119.58 | 820 | 0.0 | 0 | 0 |
| `abydos_academy` | `LOW` | 5 / 3 | 3 | 3132.717 | 3132.717 | 36.0 | 177.93 | 917 | 0.0 | 0 | 0 |
| `abydos_academy` | `MEDIUM` | 5 / 5 | 4 | 1384.775 | 1384.775 | 36.0 | 184.01 | 957 | 0.0 | 0 | 0 |

## 2. Chu kỳ Chuyển cảnh Lặp lại (`schale_building → abydos_academy → schale_office → schale_building` × 3)

* **Static RAM trước chu kỳ:** `170.29 MB`
* **Static RAM sau khi dọn scene cuối:** `170.93 MB`
* **Chênh lệch Static RAM (Cuối vòng 1 → Cuối vòng 3):** `0.23 MB` (ngưỡng `<= 10.0 MB`)
* **Max Orphan Nodes toàn chu kỳ:** `0` (bắt buộc `== 0`)

| Vòng | Static RAM Cuối vòng (MB) | Node Count | Orphan Nodes |
|---:|---:|---:|---:|
| 1 | 183.15 | 909 | 0 |
| 2 | 183.15 | 909 | 0 |
| 3 | 183.38 | 909 | 0 |

## 3. Ghi chú Môi trường Đo

* Ở chế độ `--headless`, GPU không rasterize nên `Draw Calls` và `Primitives` bằng `0`; chạy `godot -s tests/bench_zone_baseline.gd` trên máy có cửa sổ đồ họa để bổ sung số đo GPU/FPS thực địa.
* Trần học sinh mỗi zone đã chuẩn hóa trong `WorldMapCatalog`: `schale_building = 8`, `schale_office = 6`, `abydos_academy = 5`, kết hợp `mini(SettingsManager.max_active_students, zone_cap)`.
