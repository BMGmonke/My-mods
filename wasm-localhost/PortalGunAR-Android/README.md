# PortalGunAR Android

Native Android AR prototype using ARCore and OpenGL ES 2.0.

## Current implementation

- Live ARCore camera passthrough rendered as an external OpenGL texture.
- ARCore horizontal and vertical plane detection, with tap hit-testing.
- Tap once on a tracked surface to place the blue portal ring; tap a second surface to place the orange ring.
- Tap again to replace both portals.
- **THROW CUBE** animates a 3D cube from the first portal to the second.
- Automatic depth mode is enabled when the device supports it.

## Controls

1. Grant camera permission and install/update Google Play Services for AR if prompted.
2. Move the phone slowly so ARCore can detect surfaces.
3. Tap two detected surfaces to place the linked portal markers.
4. Press **THROW CUBE**.

## Build APK

Open **Actions → PortalGunAR Android APK**, select a successful run, and download **PortalGunAR-debug-apk**.

## Not implemented yet

This is now a working-code prototype rather than the earlier ARCore status screen, but it is not a full Portal recreation yet. The portal markers are rendered rings, not live views into the other portal. The cube currently animates between the two portal positions; it does not yet use rigid-body physics, collision, or a true coordinate-space teleport. A reconstructed room mesh and portal-window rendering are also future work. Physical-device testing is still required.
