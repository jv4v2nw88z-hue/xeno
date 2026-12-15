# scripts/player/

Player movement, aim, camera and input.
- `camera_zones.gd` (`CameraZones`), `camera_zone.gd` (`CameraZone`): rooms and hand-placed boxes that take over the adaptive camera framing (`view.json camera_zones`; `test_camera_zones`).
- `death_cam.gd` (`DeathCam`): slow-motion death camera under `TopDownCamera` (`view.json death_cam`; `test_camera_death`).
