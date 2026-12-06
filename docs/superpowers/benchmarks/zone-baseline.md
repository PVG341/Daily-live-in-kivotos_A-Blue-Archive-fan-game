# Báo cáo Đo Hiệu năng Gốc Hub Zones (Baseline Profiler)

* **Ngày đo:** 2026-12-06 20:56:21
* **Chế độ chạy:** headless
* **Engine:** Godot 4.7.2-stable (official)
* **Ngân sách mục tiêu (Spec §5.5):** `TIME_PROCESS <= 16.0 ms` (tốt `<= 8.0 ms`), `Orphan Nodes == 0`, chênh lệch Static RAM vòng 1 → vòng 3 `<= 10.0 MB`.

## 1. Số đo từng Zone theo Preset (`LOW` & `MEDIUM`)

| Zone | Preset | Cap (Zone / Eff) | Visitors | `TIME_PROCESS` Avg (ms) | `TIME_PROCESS` Peak (ms) | FPS Avg | Static RAM (MB) | Nodes | Draw Calls | Primitives | Post-Free Orphans |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `schale_building` | `LOW` | 8 / 3 | 2 | 0.415 | 0.415 | 1.0 | 124.18 | 921 | 0.0 | 0 | 0 |
| `schale_building` | `MEDIUM` | 8 / 5 | 2 | 892.333 | 892.333 | 35.0 | 124.27 | 921 | 0.0 | 0 | 0 |
| `schale_office` | `LOW` | 6 / 3 | 2 | 1298.537 | 1298.537 | 36.0 | 123.08 | 832 | 0.0 | 0 | 0 |
| `schale_office` | `MEDIUM` | 6 / 5 | 2 | 480.494 | 1197.591 | 23.4 | 123.21 | 832 | 0.0 | 0 | 0 |
| `abydos_academy` | `LOW` | 5 / 3 | 3 | 4313.462 | 4313.462 | 21.0 | 179.28 | 854 | 0.0 | 0 | 0 |
| `abydos_academy` | `MEDIUM` | 5 / 5 | 3 | 284.337 | 946.216 | 19.2 | 179.38 | 854 | 0.0 | 0 | 0 |

## 2. Chu kỳ Chuyển cảnh Lặp lại (`schale_building → abydos_academy → schale_office → schale_building` × 3)

* **Static RAM trước chu kỳ:** `166.92 MB`
* **Static RAM sau khi dọn scene cuối:** `167.63 MB`
* **Chênh lệch Static RAM (Cuối vòng 1 → Cuối vòng 3):** `0.24 MB` (ngưỡng `<= 10.0 MB`)
* **Max Orphan Nodes toàn chu kỳ:** `0` (bắt buộc `== 0`)

| Vòng | Static RAM Cuối vòng (MB) | Node Count | Orphan Nodes |
|---:|---:|---:|---:|
| 1 | 179.60 | 921 | 0 |
| 2 | 179.60 | 921 | 0 |
| 3 | 179.83 | 921 | 0 |

## 3. Ghi chú Môi trường Đo

* Ở chế độ `--headless`, GPU không rasterize nên `Draw Calls` và `Primitives` bằng `0`; chạy `godot -s tests/bench_zone_baseline.gd` trên máy có cửa sổ đồ họa để bổ sung số đo GPU/FPS thực địa.
* Trần học sinh mỗi zone đã chuẩn hóa trong `WorldMapCatalog`: `schale_building = 8`, `schale_office = 6`, `abydos_academy = 5`, kết hợp `mini(SettingsManager.max_active_students, zone_cap)`.
