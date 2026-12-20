# Portal Gun AR

A static WebXR AR experiment for Android browsers. No build step or backend is required.

## Run

Open `index.html` from a secure origin:
- GitHub Pages / HTTPS hosting, or
- `http://localhost` from a local static-file server.

On a compatible Android device, tap **Enter AR**, allow camera/motion access, then slowly scan the room by moving the phone around. Use **Blue portal** / **Orange portal** to choose a portal, then **Shoot** and aim at a detected surface. Place both portals on visible surfaces. **Spawn cube** adds a test object; drag it to grab and release it to throw.

## What works in this prototype

- WebXR immersive AR with hit-test placement.
- Optional WebXR depth sensing. Depth samples are accumulated in world space as a point-cloud room scan.
- Portal surfaces display a live render of the scanned point cloud and virtual cube from a camera transformed through the portal pair.
- Approximate cube collision against accumulated scan points.
- Cube portal crossing and velocity transfer between paired portals.
- Desktop preview mode for checking the interface without an AR headset.

## Important browser/device limits

This is a browser prototype, not a full Portal game engine. WebXR does not provide a universal, guaranteed complete room-mesh API. Depth sensing is optional and depends on the browser, device, AR service, and permissions. When depth sensing is unavailable, hit testing still works but the room scan and scan-based collision remain unavailable. The point cloud is an approximate surface map, not a watertight physics mesh; thin objects, occluded surfaces, and unseen parts of the room cannot be reconstructed reliably.

The portal view is rendered from the accumulated scan. Standard WebXR does not expose the live passthrough camera feed as a texture, so a portal cannot show a perfectly live camera view of the hidden side of the room. Scan more of the room for a denser portal view.

## Controls

- **Enter AR**: start an immersive AR session.
- **Blue portal / Orange portal**: select which portal the next shot places.
- **Shoot**: place the selected portal at the current hit-test reticle.
- **Spawn cube**: add a throwable cube.
- **Scan room**: enable/disable depth-point accumulation.
- **Clear scan**: erase accumulated scan points.
- **Preview**: desktop fallback scene.

## Technical

Plain HTML/CSS/JavaScript with Three.js loaded as an ES module from jsDelivr. It is static-host friendly and has no server-side code. The directory is intentionally self-contained as a subproject. The `wasm/` directory is reserved for future optional WebAssembly geometry/meshing modules; the current implementation uses browser WebXR APIs directly.
