# LiveContainer + SideStore — Enhanced Edition

An enhanced build of the official open-source [LiveContainer](https://github.com/LiveContainer/LiveContainer) with its integrated [SideStore](https://github.com/LiveContainer/SideStore/tree/LiveContainerSupport). It keeps everything upstream does and adds:

- **App folders**: iOS-style folders in the app list, with drag and drop, rename and delete. Folders are only labels: apps, bundles and data containers never move.
- **Seamless app switching**: get back to LiveContainer from a running app with a three-finger gesture or a floating Home button, then switch back without restarting the app.
- **Running-app switcher**: see the running apps and their data containers, and switch to or close any of them.
- **Fullscreen multitasking**: multitasking apps can open fullscreen with no window bar, so they look like normal standalone apps.
- **Standard-mode fallback**: for apps that can't multitask, the gesture or button restarts LiveContainer into the app list for you. You never have to force-close it.

> **Status:** the source is complete and the CI workflow is ready. Nothing has been compiled or tested on a device yet. See [TESTING-REPORT.md](TESTING-REPORT.md).

---

## Upstream base

| Component | Repository | Commit |
|---|---|---|
| LiveContainer | LiveContainer/LiveContainer `main` (tag `nightly`, version after 3.8.0) | `5e25b29094b47cce3112de078d5cf63ac363bb8d` (2026‑12‑05) |
| Integrated SideStore | LiveContainer/SideStore `LiveContainerSupport` (release `nightly`) | `044bd72ad4eb270c3900bd04dc6f508d0ac474db` |
| Reference only (not merged) | huzaifahshahid71-ops/Strata | `3221d76e332ceb1330882b4d55fdb6a1bf565cb0` |

The packaging uses upstream's `build_github.sh` unchanged, apart from an optional SideStore.ipa URL/SHA-256 pin. That script downloads the prebuilt SideStore `nightly` IPA and converts it into `SideStoreApp.framework`, exactly as official releases do. SideStore isn't compiled from source here, because upstream doesn't do that either. Every CI run writes the SideStore IPA's SHA-256 to `build-info.txt`. To pin the build, pass `sidestore_ipa_url` and `sidestore_ipa_sha256` when you run the workflow manually.

Swift package versions are resolved by Xcode from the project's `Package.resolved`. CI copies the resolved file into the build artifacts.

Strata uses the same window-level three-finger gesture idea, which supports this approach. No Strata code was copied, and none of its redesigns (home screens, JIT setup and so on) are included.

---

## Installing

**SideStore / AltStore source:** `https://raw.githubusercontent.com/SnoopyTools/LiveContainer/main/apps_enhanced.json`
Every release build adds itself to this source automatically. Builds are versioned `<upstream version>.<run number>` (for example `3.8.15.12`), so SideStore can tell when a newer build exists. The built-in SideStore also uses this source to check for LiveContainer updates.

1. Download **`LiveContainer-Enhanced+SideStore.ipa`** from this repository's **Releases** page, or from the **Actions** run artifacts.
2. Sign and install it the way you normally install LiveContainer: with SideStore, AltStore, or a sideloading tool you already use.
3. **Updating an existing LiveContainer:** install over it with the **same bundle ID and signing identity**, and choose **Keep App Extensions**. Your guest apps, containers, tweaks and settings stay in the app group and aren't touched. Back up important guest data first, as you would for any update.
4. Open **Settings → Application Switching** to configure the new features.

No Apple ID or certificate is stored in this repository or used by CI.

## Building (Windows-friendly, no Mac needed)

1. On GitHub, **fork `LiveContainer/LiveContainer`**. A fork keeps the `fishhook` / `litehook` submodule links, which a zip upload would lose.
2. Copy the files from this Enhanced Edition over your fork. You can upload them in the GitHub web UI or push a zip with any Git client. The changed files are listed in `CHANGELOG-ENHANCED.md`. You can also apply `enhanced.patch` with `git apply enhanced.patch`.
3. In your fork, go to **Actions → Build Enhanced IPA → Run workflow**. The workflow also runs on every push to `main`.
4. The run uses GitHub's hosted `xcode-27` runner (Xcode 27.2). It initialises submodules, archives the project (LiveContainer, LiveContainerSwiftUI, TweakLoader, LiveProcess, LaunchAppExtension and ShareExtension), packages both IPAs and **checks their structure** (`.github/verify_ipa.sh`). It then uploads the IPAs as artifacts and publishes them to a **GitHub Release**. Version tags `v*` get a normal release; pushes to `main` get an `enhanced-<run>` pre-release.

Building on a Mac works the same way: open `LiveContainer.xcodeproj`, choose the `LiveContainer` scheme and run **Archive**, then run `sh .github/build_github.sh`.

---

## Architecture

### Where the new code lives

| Path | Purpose |
|---|---|
| `LiveContainerSwiftUI/Folders/LCFolderStore.swift` | Folder metadata: model, persistence, migration, privacy purge, stale-ID pruning |
| `LiveContainerSwiftUI/Folders/LCFolderViews.swift` | Folder icon, app and folder tiles, list-mode folder row, folder overlay, drag-and-drop grid, Edit Layout sheet |
| `LiveContainerSwiftUI/Folders/LCAppLauncher.swift` | Shared launch path for tiles (same logic as the upstream banner's Run button) |
| `LiveContainerSwiftUI/AppSwitching/LCAppSwitchSettings.swift` | Setting keys and accessors (app-group defaults) |
| `LiveContainerSwiftUI/AppSwitching/LCAppSwitchManager.swift` | Return-to-launcher, switching, closing, gesture, floating button |
| `LiveContainerSwiftUI/AppSwitching/LCAppSwitcherView.swift` | Running-app switcher sheet |
| `LiveContainerSwiftUI/AppSwitching/LCAppSwitchingSettingsView.swift` | **Settings → Application Switching**, plus per-app overrides |
| `TweakLoader/LCGuestReturn.m` | The gesture/button inside guest processes (standard-mode relaunch; LiveProcess → launcher notification) |

All new folders sit inside Xcode 16+ *synchronised* groups (`PBXFileSystemSynchronizedRootGroup`), so they compile into the existing targets without any `project.pbxproj` edits.

### Upstream files changed (small, marked `Enhanced Edition`)

- `Views/AppList/LCAppListView.swift`: renders folders in List layout, adds the Icons layout, the folder overlay, the Edit Layout sheet, the toolbar switcher button, and Layout, Edit Layout and New Folder in the sort menu.
- `Views/AppList/LCAppBanner/LCAppBannerViewController.swift`: adds **Move to Folder** and **Remove from Folder** to the long-press menu.
- `Views/Settings/LCSettingsView.swift`: adds the **Application Switching** link.
- `MultitaskSupport/DecoratedAppSceneViewController.{h,m}`: exposes `closeWindow`/`maximizeWindow`, starts maximised when Fullscreen is on, hides the window bar when maximised and Fullscreen is on, and calls `LCAppSwitchManager.windowDidLaunch`.
- `MultitaskSupport/MultitaskDockView.swift`: the dock now removes only its own edge-swipe recognisers (it used to remove *every* tap recogniser on the window).
- `.github/build_github.sh`: optional SideStore.ipa URL and SHA-256 pin; writes `build-info.txt`.
- `.github/workflows/build.yml`: replaced with the Enhanced workflow. `update_source.yml` only runs in the official repository.

### Folders

- **Identifier:** `"<bundleIdentifier>:<relativeBundlePath>"`. This is the same stable ID upstream already uses for *Custom* sort order. Every installed copy has its own `relativeBundlePath`, so duplicates and side-by-side versions are told apart. Updating an app in place keeps its folder.
- **Storage:** JSON (`{"schema":1,"folders":[{id,name,appIds,createdAt}]}`) under the app-group defaults key `LCAppFolderLayout`.
- **Migration:** if the key is missing, the layout starts empty. Nothing else changes: sort order, settings and apps are untouched. Corrupt data is saved to `LCAppFolderLayout.corrupt` instead of being overwritten. A layout written by a newer schema is left alone and isn't shown, so it can't be corrupted.
- **Main-screen order:** folders come first, in your order. Then come the apps outside folders, in the selected sort order. Reordering apps by dragging writes upstream's `LCCustomSortOrder` and switches sorting to *Custom*, so the order survives restarts and works with the existing Custom Sort editor.
- **Privacy:** folder contents are only ever matched against the *visible* app list.
  - When an app is hidden, the store immediately removes its ID from every folder, so the ID isn't kept in folder metadata.
  - Hidden apps never appear in folder previews, folder tiles, search results or the Move to Folder menu.
  - The per-app overrides list only shows hidden apps while they're unlocked.
- **Pruning:** IDs of uninstalled apps are removed, but only by the *primary* LiveContainer. LC2 only sees shared apps, so it never prunes.
- **Deleting a folder** only removes the label. Its apps go back to the main list.

### App switching

Upstream's multitasking runs each guest app in its own **LiveProcess** extension process, shown as a `DecoratedAppSceneViewController` "virtual window" inside the launcher's window. The Enhanced Edition builds on that rather than replacing it:

- **Return to launcher** minimises the guest windows (`MultitaskDockManager.minimizeAllWindows`). The processes keep running.
- **Switch back** uses `bringMultitaskViewToFront`, the same path as tapping an app's banner or dock icon.
- **Fullscreen** reuses upstream's maximised mode, hides the window bar and tucks the dock to the edge. Swipe in from the edge to bring the dock back.
- **Keep previous apps running: off** closes the other guest windows when a new app opens.
- **Gesture:** a 3-finger swipe up, swipe down or tap is added to the launcher window. It never cancels or delays touches, it recognises alongside other gestures, and it pauses while VoiceOver or Switch Control is on.
  - The same recogniser is also added *inside* each LiveProcess guest by TweakLoader. That copy posts a Darwin notification that the foreground launcher handles, so the gesture still works if touches over a hosted scene don't reach the launcher. A 1-second de-bounce stops the two copies firing twice.
- **Floating button:** a host-process view above the guest windows. Tap it to go to the launcher, touch and hold for the switcher, or drag it to move it. It snaps to the nearest edge, its position is saved, and it can fade when idle. It's hidden in the launcher, where the toolbar has a switcher button.
- **Switcher:** lists `MultitaskDockManager.apps` with each app's icon, name, data container and status. Status comes from `AppSceneViewController.isAppRunning`, so an app whose process has ended shows as **Not running** rather than running. From the switcher you can switch to an app, close it (by swiping or with the × button), close all apps, or open another app.
- **Per-app launch mode** reuses upstream's `MultitaskSpecified` setting (Automatic, Standard or Multitasking). A new per-app option, **Disable Gesture & Home Button**, is stored in that app's `LCAppInfo.plist` under `LCSwitchDisableOverlay`.

### Standard-mode fallback

An app launched in Standard mode replaces the LiveContainer process; that's how upstream works. Unloading and reloading UIKit or Swift runtimes in the same process isn't attempted. Instead, `TweakLoader/LCGuestReturn.m` adds the gesture or button to the guest. When triggered, and after an optional confirmation, it uses upstream's own relaunch path: `selected = "ui"`, then `+[LCSharedUtils launchToGuestAppWithClassicMode:0]`. That is the mechanism behind `livecontainer-launch?bundle-name=ui`. LiveContainer restarts straight into the app list, and the guest's unsaved state is lost; the confirmation alert says so.

This doesn't run in the built-in SideStore, in apps whose TweakLoader injection is disabled (**Don't inject TweakLoader**), or in apps with the overlay disabled.

### Settings (all saved in app-group defaults, prefix `LCSwitch`)

Enable seamless switching · Default launch mode (upstream `LCLaunchInMultitaskMode`) · Launch apps fullscreen · Keep previous apps running · Show running-app switcher · Three-finger gesture on/off and type · Floating button on/off, size, opacity, fade when idle · Standard-mode fallback on/off and confirmation · App list layout (List or Icons) · Per-app overrides.

---

## Known limitations

- **Not yet compiled or tested on a device.** The first CI run is the compile check.
- **Gestures over hosted guest scenes** depend on how iOS routes touches into the scene. That's why the guest-side copy of the gesture exists. Apps that turn off TweakLoader injection rely on the launcher-side recogniser and the floating button.
- **Three-finger tap** clashes with the system Undo/Redo bar in text fields; the default is three-finger swipe up. Games and emulators that use three fingers should get **Disable Gesture & Home Button** in their per-app settings.
- **Native Window mode** (iPad, iPadOS-managed windows): the gesture, button and fullscreen options don't apply. The switcher can bring native windows forward but can't close them.
- **Standard mode can't keep an app running** while you switch. iOS allows only one guest per LiveContainer process; use Multitasking mode, or a second LiveContainer (LC2) as upstream already supports.
- **App previews** aren't shown in the switcher. Snapshots of remote hosted scenes can't be taken reliably or safely, so icons are used instead.
- **iOS ends background processes** under memory pressure. The switcher then shows those apps as *Not running*, and with upstream's *Skip terminated screen* they're removed.
- **Uninstall** stays in the List layout's long-press menu. Icon tiles offer Run, Multitask, Folder actions, Edit Layout and Settings.
- **Upstream security boundaries are unchanged.** Guest apps share LiveContainer's app group and keychain access groups (see upstream docs). Nothing new reads, stores or sends credentials. There's no telemetry and no new network access.

## Licence

LiveContainer is licensed **AGPL-3.0** (see `LICENSE`), and so are these changes. If you distribute the IPA, you must also offer the matching source; the release notes link the exact commit. Upstream copyright and attribution are kept, and SideStore keeps its own licence.
