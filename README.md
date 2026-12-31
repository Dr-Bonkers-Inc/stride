<p align="center"><img src="docs/stride.png" width="88" alt=""></p>

<h1 align="center">Stride</h1>

<p align="center"><strong>Cross between Mac displays at the same relative height.</strong></p>

<p align="center">
  <a href="https://github.com/Dr-Bonkers-Inc/stride/releases/download/v2.0.0/Stride-2.0.0-macOS.zip"><strong>Download Stride 2.0 for macOS</strong></a>
  &nbsp; · &nbsp; <a href="#getting-started">Setup</a>
  &nbsp; · &nbsp; <a href="#build-and-test">Build from source</a>
  &nbsp; · &nbsp; <a href="https://github.com/Dr-Bonkers-Inc/stride/releases/tag/v2.0.0">Release notes</a>
</p>

<p align="center">macOS 14+ &nbsp; · &nbsp; Apple silicon and Intel &nbsp; · &nbsp; MIT</p>

Move the pointer across the top of a tall monitor towards a shorter one. Where the displays don’t overlap, macOS can stop you at the edge. You have to move down before you can cross.

Stride connects the full edges. **Leave one screen 15% of the way down and land 15% of the way down the other.** It works in both directions, including when you drag a window.

![Two pairs of uneven displays. The unlinked edge blocks the pointer. A full-height route carries it across at the same relative height.](docs/crossings.svg)

## Getting started

> [!IMPORTANT]
> The Universal app is signed locally with an ad hoc signature and has **not been notarized by Apple**. macOS may block the download. You can also [build from source](#build-and-test).

1. Unzip the [macOS download](https://github.com/Dr-Bonkers-Inc/stride/releases/download/v2.0.0/Stride-2.0.0-macOS.zip) and move **Stride.app** to Applications.
2. Open Stride and choose **Set up access → Open Accessibility**. Enable Stride in System Settings, then return to the app. Stride needs this permission to move the pointer across linked edges.
3. Click **Identify** to match the numbers on the map to your physical displays. Neighbouring screens connect automatically. If the map is empty, click **Add route**.
4. Select **Preview** beside any route and move the slider. The two markers show the source and landing positions without moving the real pointer.
5. Close the window to keep routing in the menu bar. Look for the pointer with motion lines when routing is active, or a plain pointer when paused. Select **Start at login** in Settings for a quiet launch next time.

Run one pointer-routing utility at a time. Quit Stride from the menu bar to return to ordinary macOS behaviour.

## Map your desk

Each numbered display represents one of your screens. Follow a coloured line to see which edges form a route. Click a route to edit it, or choose **Preview** to explore the landing position without moving your pointer.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/display-map-dark.png">
  <img src="docs/display-map.png" alt="Stride’s display map with three illustrated screens, a layout sidebar, two routes and preview controls." width="1080">
</picture>

### Make a route

- **Connect two edges.** Choose **Add route**, or drag between two free edges in the map. Select a row to change the endpoints or route colour.
- **Split a side.** Drag the two range handles or enter exact point values. The unused section is available for another route. If two neighbouring displays share the same edge, Stride divides it automatically when creating a layout.
- **Reverse a crossing.** Reverse the landing position to pair one end of a range with the far end of the other. Opposite edges on one screen can also form a wraparound route.
- **Change the drawing.** Drag a screen, pan the background, pinch to zoom, or click **Fit**. Only System Settings → Displays changes your real desktop arrangement.

<details>
<summary>See the route preview</summary>

![A 15 percent route preview between a side display and the main screen, with coordinates for both landing points.](docs/preview.png)

</details>

### Tune the movement

| Setting | When to use it |
| --- | --- |
| Smooth fast crossings | Transfer up to one movement early, capped at 32 points, within overlapping edges. Turn this off if you often stop beside the boundary. |
| Minimum movement | Leave at zero for slow movement. Increase to filter small outward pushes. macOS can still cross a native boundary. |
| Drag across displays | Keep a window or file attached as it crosses. Drags wait for the edge. |
| Live pointer on map | Follow the pointer while editing. The preview detaches when you close or hide the map. |
| App rules | Choose apps where routing should pause. Switch away to resume. |
| Layouts | Store separate desk arrangements. The highest priority matching layout wins on reconnect. |

**Shortcuts** work while Stride is in front. Use ⌘N for a new layout, ⌘I to identify displays, ⌘E to pause or resume, ⌘0 to fit the map, ⌘Z and ⇧⌘Z to undo and redo route edits, ⌘, for Settings, and ⌘Q to quit.

## How it works

Stride computes an edge-to-edge transformation for each direction when a layout changes. Normal movement inside a screen takes a short path through the router. The event thread sleeps between input events. It handles pointer movement and dragging without a keyboard hook.

At a boundary, the router uses the position along the selected range to compute a corresponding landing point. It tracks fractional motion, checks whether the reported vertical change agrees with the direction of travel, and rejects brief bursts of stale positions that would move the pointer back across the same corner. The checks expire without sleeping the input thread.

## Data and upgrades

Stride runs locally on one Mac. It has no account system, network service, analytics or clipboard integration. Stride stores layout geometry, route ranges, preferences and excluded app identifiers in `~/Library/Application Support/Stride/Workspace.json`. App rules check which app is in front. The pointer preview is local and the app does not save a history of pointer positions.

On first launch, version 2 can read Stride’s own earlier `Setups.json` if present. It carries forward saved routes, offsets, layout priorities and movement preferences with a new colour palette. Empty divisions without routes are omitted. The original file stays intact for rollback. Subsequent edits use the new file only. A damaged file is left untouched and the app warns before operating with temporary settings.

## Build and test

Use macOS 14 or later and recent Xcode Command Line Tools with Swift 6. The build script uses Swift 5 language mode. You’ll also need Python 3 for the test suite. Stride uses only system frameworks at runtime.

```sh
git clone https://github.com/Dr-Bonkers-Inc/stride.git
cd stride
./test.sh
ARCHS=universal ./build.sh
```

The result is `build/Stride.app`. Move it to Applications before granting access. Omit `ARCHS=universal` for a native-only build. The build script signs locally. See [release notes and verification](docs/release.md) for limitations.

- `./test-mapping.sh` runs in-memory movement, geometry and adversarial tests.
- `./test-ui.sh` checks the workspace and editor, then produces offscreen previews in `build/previews`. It uses a synthetic desk, never the system pointer.
- `Sources/Engine.swift` contains the movement loop. `Workspace.swift` defines layout discovery, range validation and persistence. `Studio.swift` coordinates edits. `Atlas.swift` and `Landscape.swift` draw the map.

## License

Stride is available under the [MIT license](LICENSE).
