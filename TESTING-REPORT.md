# Testing report — Enhanced Edition

The three levels are kept separate, as requested. **Nothing is reported as working unless it was actually checked.**

| Level | Status |
|---|---|
| Automated tests | None run. This session had no macOS/Xcode toolchain, and upstream has no unit-test target for the UI layer. |
| Successful compilation | **Not yet verified.** The first GitHub Actions run (`Build Enhanced IPA`) is the compile check. |
| Verified on a physical iOS device | **None.** You have to install and test it. |

## What was checked in development (static only)

- Upstream architecture was read before any change. Files inspected:
  - `LCAppListView`, `LCAppBannerViewController`, `LCAppSortManager`, `LCAppModel.runApp`
  - `MultitaskManager`, `MultitaskDockView`, `DecoratedAppSceneViewController`, `AppSceneViewController`, `VirtualWindowsHostView`
  - `LCUtils.launchMultitaskGuestApp`, `LCSharedUtils.launchToGuestApp*`, `LCBootstrap` (`selected == "ui"`)
  - `TweakLoader/UIKit+GuestHooks.m`, `.github/build_github.sh`, `build.yml`, `project.pbxproj` (synchronised groups)
- Every API the new code calls was checked against the upstream source: method names, selectors, Swift/ObjC bridging, enum case names, availability.
- Brace, parenthesis and bracket balance was checked on every changed file. The workflow YAML parses.
- New Swift files follow upstream's internal `@objc` pattern (for example `MultitaskRelaunchManager`), so they're visible from ObjC in the framework.

## Device test checklist (please run and report back)

Mark each line **Pass**, **Fail** or **N/A**, and note your device and iOS version.

### Folders
1. Create a folder (sort menu → New Folder; or a banner's long-press → Move to Folder → New Folder…).
2. Rename it (long-press the folder, or tap the title in the open folder).
3. Delete a folder: its apps reappear in the list and **nothing is uninstalled**.
4. Move an app into a folder, out of a folder, and between two folders.
5. Edit Layout: drop an app on an app to make a folder, onto a folder to add it, and between icons to reorder.
6. Reorder apps inside an open folder (Edit), and drag an app out of the folder.
7. Reorder folders by dragging.
8. Force-quit and reopen LiveContainer, then refresh with SideStore: the layout is kept.
9. Existing install (update over 3.8.x): no folders, and the app list, sort order and settings are unchanged.
10. Hide an app that's in a folder: it disappears from the folder and the preview, and doesn't come back after you unlock or restart. Search never shows it while it's locked.
11. Two copies of the same app (and two versions): each can be put in folders separately.
12. Launch from inside a folder: in Standard mode, in Multitasking mode, and a locked app (asks for Face ID).
13. Light and dark mode, portrait and landscape, iPhone and iPad.

### Switching (Multitasking mode, Virtual Window)
14. Launch app A → three-finger swipe up → the app list appears, and A still shows in the switcher as *Running in background*.
15. Open app B from the list or a folder → swipe → switcher → choose A → **A resumes without restarting**.
16. Floating button: tap (launcher), touch and hold (switcher), drag (snaps; position kept), size and opacity sliders, fade when idle.
17. Fullscreen: there's no window bar, the dock is tucked to the edge, and an edge swipe shows the dock.
18. Keep Previous Apps Running **off**: opening B closes A.
19. Close one app, and Close All, from the switcher.
20. Memory pressure: open several heavy apps. Any app iOS kills shows as *Not running* (or is removed if Skip Terminated Screen is on).
21. A game or emulator that uses three fingers with **Disable Gesture & Home Button** turned on: no interference.
22. With VoiceOver or Switch Control on, the gesture is paused; the button still works.

### Standard mode fallback
23. App in Standard mode → gesture or button → confirmation → LiveContainer restarts into the app list. No manual force-close needed.

### SideStore and regressions
24. The SideStore button opens the integrated SideStore. Apple ID sign-in, certificate import and refresh work, and so do the widget and the Refresh All shortcut.
25. Install an IPA; JIT launch (if you use it); tweaks load; containers; the share extension; URL schemes; storage management.
26. The CI step *Verify IPA structure* passes for both IPAs.
