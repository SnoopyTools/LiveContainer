# Changelog — Enhanced Edition

## Unreleased: Search pill text size

### Changed
- The Search pill text is now 13 pt with a 12 pt magnifier, slightly see-through white, measured from an iOS 18 screenshot. It was 15 pt and 14 pt.

## Search pill at iOS size

### Changed
- The Search pill now matches iOS 18 exactly: 148 × 57 px with a 28.5 px corner radius on a 709 px-wide screenshot (about 90 × 34.6 pt on an iPhone 15 Pro Max), scaled to the screen width. It only grows wider if there are too many pages for the dots to fit.

## Search pill visible

### Fixed
- The Search pill (and the page dots it turns into) was hidden behind the dock. It's now anchored under the last row of icons, at the same distance as on iOS 18, so it sits in the gap above the dock.

## Fixes for search icon size and wiggle

### Fixed
- Opening search no longer shrinks the icons. The keyboard was making the Home Screen shorter, so the 6-row layout scaled every icon down. The Home Screen now ignores the keyboard, and Suggestions and results use full Home Screen icon size.
- Icons stop wiggling when editing ends. The wiggle is now driven by the display clock instead of a repeat-forever animation, which didn't always stop. Leaving the Apps tab also ends editing.

## iOS-style search pill, Spotlight search and jiggle editing

### Added
- **Search pill** between the icons and the dock, like iOS 18. It turns into page dots while you swipe between pages, then back to Search.
- **Spotlight-style search.** Pull down anywhere on the Home Screen, or tap the pill, to open it. The wallpaper frosts over, Suggestions shows your 4 most recently opened apps, and the large search field sits at the bottom above the keyboard. Results show as app icons, Return opens the first one, and tapping empty space closes it. The dock hides while it's open.
- **Jiggle editing on the Home Screen itself** (long-press an icon → Edit Home Screen, or Settings → Home Screen → Edit Home Screen). Icons wiggle and drag straight away, and the other icons move out of the way as you go. Hold an app over another app to make a folder, or over a folder to add it. Hold at the left or right edge to move to another page. Tap Done or empty space to finish. Apps, folders, SideStore and Add App can go anywhere, and the order is saved.

### Changed
- Pulling down no longer pushes or shrinks the icons. The page frosts over instead.
- The dock no longer shows a dot under the current tab.
- Choosing a sort order in Settings → Home Screen rearranges the Home Screen by that order.

## iOS 18 Home Screen spacing and a real dock

### Changed
- Home Screen spacing now matches iOS 18, measured on an iPhone 15 Pro Max. Icons are 15.9% of the screen width, the gaps between them 7.3%, and the side margins equal the gaps. Each row is 25.4% of the screen width tall. Labels are 12 pt like iOS. Smaller iPhones scale everything down together so 6 rows still fit.
- The tab bar is replaced by an iOS-style dock: Sources, Apps, Tweaks and Settings at full Home Screen size, lined up with the grid columns, on a frosted platter, with no labels. A small dot marks the current tab.

## Full long-press menu on Home Screen icons

### Changed
- Long-pressing an app on the Home Screen or inside a folder now shows the same menu as the list layout, in the same order: Containers (when there's more than one), Open Data Folder, Multitask / Run, Add to Home Screen (Copy Launch URL, Save App Icon, Create App Clip), Move to Folder, Settings and Uninstall. Edit Home Screen sits at the bottom.

## Home Screen fixes and iOS-style tab icons

### Fixed
- Pulling down on the Home Screen now brings in the search bar. The old pull-down depended on a scroll bounce that didn't happen.

### Changed
- Home Screen pages no longer scroll up and down. They only swipe sideways, with their own pager and page dots.
- The Sources, Apps, Tweaks and Settings tab icons are now drawn like iOS app icons: coloured rounded squares with white symbols.

## Paged Home Screen

### Changed
- The Apps tab is now a real Home Screen: no title or top bar, pages of **4 × 6** icons (6 × 5 on iPad), swipe left and right for more pages, with page dots.
- **SideStore** and **Add App** are normal-sized icons at the start of the first page. Add App offers install from IPA, install from URL and Open Link. While an app installs, the Add App icon shows a spinner.
- **Search** is hidden until you pull down on a page, like Spotlight. Cancel closes it.
- The **Running Apps** button is gone from the top bar. The switcher still works from the three-finger gesture and the floating Home button.
- The top-right **Sort by** menu has moved to **Settings → Home Screen**: layout (Home Screen or List), sort order, custom order, Edit Layout, New Folder and wallpaper.
- Hidden apps and the app counter (triple-tap to unlock) are on an extra last page when you use hidden apps.

## Home Screen layout, delete in folders, wallpaper

### Added
- **Delete apps from folders and the icon grid.** Long-press an app tile and choose **Uninstall**, or tap **Edit** in a folder (or open **Edit Layout**) and tap the ⊖ badge on a wiggling icon. It uses the same confirmations as the main list, including the "also delete data?" prompt. Apps still running in a window can't be deleted until they're closed.
- **Wallpaper.** Sort menu → **Wallpaper** → Choose / Change / Remove, plus an optional dim. The photo is resized and stored in Application Support (`LCEnhanced/Wallpaper.jpg`). Icon labels turn white with a shadow over the wallpaper, like iOS.

### Changed
- The **Icons** (Home Screen) layout is now the default: tap an icon to open the app. Existing installs switch to it once; **List** is still available in the sort menu.
- The icon grid uses fixed columns like the iOS Home Screen: 4 on iPhone, 6 on iPad.

## 1.0.0-enhanced (unreleased, first build): based on LiveContainer `5e25b29` and SideStore `044bd72`

### Added
- Logical app folders: create, rename, delete (apps return to the list) and move apps in, out and between folders.
- Folder icons show miniature app icons, with the name below.
- Folders open as a blurred overlay; tap outside to close.
- Drag-and-drop in the Icons layout and in **Edit Layout**:
  - drop an app on an app to make a folder
  - drop an app on a folder to add it
  - drop between icons to reorder
  - reorder folders by dragging
  - reorder or remove apps inside an open folder
- **Icons** layout (home-screen style grid) alongside the upstream **List** layout. The setting is kept across restarts.
- Long-press menus: Open Folder, Rename Folder, Move to Folder, Remove from Folder, Delete Folder, Edit Layout, Run / Multitask, Settings.
- Folder persistence in app-group defaults (`LCAppFolderLayout`, schema 1), with automatic migration, corrupt-data backup, privacy purge for hidden apps, and stale-ID pruning in the primary LC only.
- Settings → **Application Switching**:
  - master switch
  - default launch mode
  - fullscreen
  - keep previous apps running
  - switcher button
  - three-finger gesture (swipe up, swipe down or tap)
  - floating Home button (size, opacity, fade when idle, draggable)
  - standard-mode fallback with confirmation
  - layout
  - per-app overrides (launch mode, and disable gesture/button)
- Running-app switcher: icon, name, data container, Active badge and real process status; switch to, close, close all, or open another app.
- Return to the launcher from multitasking guests by gesture or button, without stopping them.
- Gesture forwarding from LiveProcess guests to the launcher (Darwin notification).
- Standard-mode fallback: the gesture or button restarts LiveContainer into the app list through upstream's relaunch path, so no manual force-close is needed.
- CI: `xcode-27` hosted runner, IPA structure verification, SHA-256 sums, `build-info.txt` (Xcode/SDK, base commits, submodules, SideStore IPA checksum), and GitHub Release publishing.

### Changed
- `DecoratedAppSceneViewController`: when Fullscreen is on, windows start maximised with the window bar hidden. `closeWindow` and `maximizeWindow` are now public.
- `MultitaskDockView`: the dock edge-gesture cleanup only removes the dock's own recognisers.
- `build_github.sh`: the SideStore IPA URL and checksum can be pinned.
- `update_source.yml`: only runs in `LiveContainer/LiveContainer`.

### Unchanged
- Integrated SideStore, Apple ID sign-in, certificates, signing and refresh, shortcuts and widgets, IPA install, JIT and JIT-less, LiveProcess, shared and private apps, containers, tweaks, hidden and locked apps, URL schemes, storage and backup, and every existing setting.

### Files
New:
- `ENHANCED.md`, `CHANGELOG-ENHANCED.md`, `TESTING-REPORT.md`
- `.github/verify_ipa.sh`
- `LiveContainerSwiftUI/Folders/LCFolderStore.swift`, `LCFolderViews.swift`, `LCAppLauncher.swift`
- `LiveContainerSwiftUI/AppSwitching/LCAppSwitchSettings.swift`, `LCAppSwitchManager.swift`, `LCAppSwitcherView.swift`, `LCAppSwitchingSettingsView.swift`
- `TweakLoader/LCGuestReturn.m`

Modified:
- `.github/build_github.sh`
- `.github/workflows/build.yml`, `.github/workflows/update_source.yml`
- `LiveContainerSwiftUI/Views/AppList/LCAppListView.swift`
- `LiveContainerSwiftUI/Views/AppList/LCAppBanner/LCAppBannerViewController.swift`
- `LiveContainerSwiftUI/Views/Settings/LCSettingsView.swift`
- `LiveContainerSwiftUI/MultitaskSupport/DecoratedAppSceneViewController.h`, `DecoratedAppSceneViewController.m`
- `LiveContainerSwiftUI/MultitaskSupport/MultitaskDockView.swift`
