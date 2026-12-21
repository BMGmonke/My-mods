# PortalGunAR Android

Native Android ARCore project. GitHub Actions builds a debug APK on pushes affecting this directory and on manual workflow dispatch.

## Build artifact

Open the repository's **Actions → PortalGunAR Android APK** workflow, select a successful run, and download **PortalGunAR-debug-apk**.

## Current milestone

This initial APK validates ARCore availability, requests camera permission, creates an ARCore session, enables horizontal/vertical plane detection, and enables automatic depth mode when the device supports it.

It is a buildable native runtime foundation, **not yet the complete portal experience**. Camera background rendering, room-mesh visualization, portal placement/rendering, cube physics, and portal traversal remain to be implemented and tested on the Pixel 10a.
