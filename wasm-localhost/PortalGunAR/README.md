# Portal Gun AR

A static WebXR room-mapping and linked-portal experiment. It runs from HTTPS hosting or localhost; there is no backend or build step.

## Run
Open this directory on an HTTPS origin (for example, GitHub Pages) or serve it from localhost. Use a WebXR-capable Android browser/device and press **Enter AR**. Grant camera/AR permission. Move slowly around the room to let the depth sensor build a surface mesh.

Choose **Blue portal** or **Orange portal**, aim at a hit-tested surface, and press **Shoot**. Place the second portal on another visible surface. Press **Spawn cube**; use the AR screen-select/trigger input to grab it and release to throw it. The cube is affected by the accumulated room surface triangles and is transferred through a portal pair when it crosses an aperture.

## Implemented in this iteration
- WebXR immersive AR session with hit-test placement.
- Optional depth-sensing room reconstruction into accumulated triangle surface chunks.
- Spatial buckets over scan triangles and closest-point triangle collision for the test cube.
- Paired portal transforms and offscreen portal-camera rendering of the reconstructed room and virtual objects.
- Cube grab/release through WebXR select input, with a controller-ray proximity check so unrelated taps do not grab it.
- Frame-time-based cube motion with adaptive substeps to reduce tunneling through thin scanned surfaces.
- Clear scan / pause scan controls and a desktop preview scene.

## Important limitations (not hidden)
This is still an experimental browser prototype, not a production Portal recreation:
- WebXR depth sensing and plane detection are optional and not consistently exposed by all browsers/devices. If depth sensing is unavailable, there is no complete room reconstruction and scan-based collision cannot work.
- The room is a partial surface mesh accumulated from depth frames, not a watertight scan. Occluded areas, reflective/transparent surfaces, thin objects and areas never scanned remain missing.
- The cube uses approximate triangle-surface collision with adaptive movement substeps to reduce tunneling. It is not a full rigid-body solver; edge contacts, corners and mesh holes can still cause imperfect response.
- Portal views render the scanned mesh and virtual objects from a transformed camera. WebXR does not expose the live passthrough camera feed as a normal texture, so the portal cannot show a perfect live optical view of unscanned real-world areas. It shows the mapped scene.
- Portal placement currently uses hit-test orientation and a fixed aperture size. It does not yet enforce every game's portalable-surface rules or clip the real-world camera image at the aperture.

## Technical notes
The page uses Three.js from jsDelivr and native WebXR APIs. The `wasm/` folder is reserved for an optional compiled geometry accelerator; this build performs meshing and collision in JavaScript and does not pretend a missing WASM binary exists.
