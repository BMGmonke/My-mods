# PortalGunAR Android

Native ARCore application using OpenGL ES 2.0.

## Current prototype implementation

- Live camera passthrough.
- ARCore horizontal and vertical plane detection for portal placement and plane collision.
- ARCore 16-bit depth image sampling. Valid depth pixels are transformed into world-space points and accumulated as a room point-cloud scan (up to 45,000 points).
- The accumulated point cloud is rendered in the camera view and re-rendered from the paired portal's transformed viewpoint inside a stencil-masked circular aperture.
- Cube launch uses camera-relative initial velocity. A frame-time physics step applies 9.81 m/s² gravity.
- Cube collision uses the finite extents of tracked ARCore planes, with a simple bounce/friction response.
- Crossing a portal plane inside the aperture maps both cube position and velocity through the paired portal transforms.

## Controls

1. Grant camera permission and install/update Google Play Services for AR if prompted.
2. Move the phone slowly around the room. Depth-capable devices will accumulate a cyan point-cloud scan; ARCore plane detection is used for placement and collisions.
3. Tap a detected surface twice to place the two portal apertures.
4. Press **THROW CUBE** to launch a cube. It falls under gravity, collides with detected planes, and can pass through the paired portals.

## Important limitations

This is a depth point-cloud reconstruction, not a watertight textured room mesh. Scan coverage depends on device depth support, lighting, motion, and surface properties; ARCore may not provide depth on every device. The portal view currently shows accumulated depth points from the transformed viewpoint, not a fully reconstructed photorealistic live room. Portal aperture masking depends on the device's EGL stencil-buffer support. Physics uses tracked plane extents rather than a complete mesh collider; arbitrary furniture and curved geometry are not yet collision surfaces. Physical-device testing is required.

## Build

Open **Actions → PortalGunAR Android APK**, select the latest successful run, and download **PortalGunAR-debug-apk**.
