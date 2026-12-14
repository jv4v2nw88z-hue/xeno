# Stress test result

- **Verdict:** PASS (target: 60 fps average at 1080p with 200,000 live points, quad phases)
- **Date:** 2026-12-14T03:43:59
- **Godot:** 4.8-stable (official)
- **GPU:** NVIDIA GeForce RTX 3070 Ti (NVIDIA)
- **Renderer:** forward_plus
- **Viewport:** 1920 x 1080, vsync off
- **Window:** warm-up 2 s, measured 6 s per phase

| Phase | Live points | Avg fps | 1% low fps | Worst frame ms | GPU ms | Render CPU ms | Script ms | Rays/frame |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| static_quad | 200,000 | 245 | 243 | 4.2 | 0.58 | 0.09 | 0.00 | 0 |
| static_points | 200,000 | 245 | 243 | 4.2 | 0.38 | 0.09 | 0.00 | 0 |
| writes_quad | 200,000 | 245 | 243 | 4.2 | 0.58 | 0.11 | 0.78 | 0 |
| pulses_quad | 200,000 | 245 | 242 | 4.2 | 0.50 | 0.09 | 0.26 | 153 |
