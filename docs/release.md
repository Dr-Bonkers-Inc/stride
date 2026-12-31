# Stride 2.0.0 · Build 10

The [Universal app](https://github.com/Dr-Bonkers-Inc/stride/releases/download/v2.0.0/Stride-2.0.0-macOS.zip) targets macOS 14 or later. Both Apple silicon and Intel code are included. The build was compiled on Apple silicon. The automated tests use simulated movement and do not measure physical mouse latency. Intel execution is unverified.

## Changes

- The menu bar shows a pointer with motion lines while routing is active, and a plain pointer while paused.
- A resizable SwiftUI editor, a new app icon, original landscape artwork, light and dark appearances, and a separate layout sidebar.
- Explicit route editing with range handles, numeric point entry, reversal, collision detection and undo.
- Route preview with a position slider. The preview calculates landing coordinates without sending input.
- Automatic edge division across multiple neighbours.
- A separate preferences file and one-time upgrade from Stride 1.x. Existing version 1 settings remain available.
- Quiet launch at login and a lightweight menu-bar mode. Opening the editor creates its views on demand. Closing it releases the window and detaches the live preview.
- Retains the local movement engine’s slow-motion, corner, diagonal, delayed-input and reversal protections.

## Verification

The release was checked with these deterministic tests. Counts are test inputs, not real-world reliability estimates.

| Suite | Outcome |
| --- | --- |
| Normal routing and adversarial replay | 2,688 standard and 1,056 adversarial cases passed |
| Checker sensitivity | 864 injected errors detected |
| Corner and direction controls | 13,824 passed |
| Extra layouts and safety cases | 7,512 passed |
| Full-edge positions and split endpoints | 952,640 and 19,166 passed |
| Screen changes and settings round trips | 175 passed |
| Shared edge with two neighbours | 1,440 rows passed |
| Preview coordinates | 202 positions checked |

Storage, error handling, duplicate prevention, route undo/redo, layout priority and login-event classification were also checked. Offscreen images use an example layout. No reader should infer hardware-level latency or a performance comparison from the simulator.

## Before installing

Keep a copy of the previous app. Quit it before replacing it in Applications. Do not run two builds at once. macOS may ask you to approve the updated executable in Privacy & Security. Recheck your display map, then try slow and fast transitions, dragging, reversals and reconnecting a display. To roll back, quit version 2 and restore the previous binary. Changes saved in version 2 do not flow back to version 1.

## Distribution

The ZIP contains an ad hoc signed app. It has not been notarized by Apple, and macOS may block it. See the [source build instructions](../README.md#build-and-test) for a local build.
